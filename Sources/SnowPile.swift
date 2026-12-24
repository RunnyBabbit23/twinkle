import AppKit
import QuartzCore

/// Snow that slowly settles on the Dock. The pile is a height map that grows
/// once per tick (every few seconds); each step is a path animation, so it
/// grows smoothly while the app sleeps between ticks. When it gets high,
/// someone comes to clear it: a tiny person with a shovel, a snowplow, or a
/// snowmobiler who can't resist a jump (see Plow.swift and Snowmobile.swift).
final class SnowPile {
    /// The flat surface snow settles on, in window coordinates (y up).
    struct Surface: Equatable {
        var y: CGFloat
        var minX: CGFloat
        var maxX: CGFloat
        var entryFromLeft: Bool?
        var thickness: CGFloat
        var autoHidden: Bool
        /// The ground beside the Dock (the bottom of the screen), for anything
        /// that drops off the end.
        var floorY: CGFloat

        var width: CGFloat { maxX - minX }
        /// "High" for this Dock: about a third of its thickness.
        var highWater: CGFloat { autoHidden ? 12 : min(18, max(10, thickness * 0.3)) }
        var figureHeight: CGFloat { min(32, max(18, thickness * 0.45)) }
    }

    let layer = CALayer()
    private let shade = CAShapeLayer()       // pale blue rim where snow meets the Dock
    private let body = CAGradientLayer()     // the snow itself, white on top, shadowed below
    private let bodyMask = CAShapeLayer()
    let scale: CGFloat

    private(set) var surface: Surface?
    private var pendingSurface: Surface??
    var heights: [CGFloat] = []
    private(set) var shoveling = false
    private(set) var paused = false
    private var pendingStep: (() -> Void)?
    /// How hard it's snowing: 0 stops the pile growing, 1 is the normal rate.
    var growth: Double = 1
    /// Who comes to clear it.
    var clearer: Clearer = .surprise
    /// Something standing on the Dock that a vehicle has to get past (the tree).
    struct Obstacle: Equatable {
        var span: ClosedRange<CGFloat>
        var height: CGFloat
    }
    var obstacle: Obstacle?
    /// The snowman, if he stands on the Dock: the plow brings him its snow.
    var snowman: Obstacle?
    /// Called each time the Dock has been cleared.
    var onCleared: (() -> Void)?
    /// Off: the pile melts away and nothing settles.
    var enabled = true {
        didSet {
            guard enabled != oldValue, !enabled, !shoveling, !heights.isEmpty else { return }
            heights = heights.map { _ in 0 }
            show(heights, duration: 1.5, timing: .easeInEaseOut)
        }
    }

    /// Minutes for a fresh pile to reach "high". Override for testing with
    /// `defaults write com.chuck.twinkle PileMinutes 1`.
    private var pileMinutes: Double {
        let v = UserDefaults.standard.double(forKey: "PileMinutes")
        return v > 0 ? v : 8
    }

    init(size: CGSize, scale: CGFloat) {
        self.scale = scale
        layer.frame = CGRect(origin: .zero, size: size)
        layer.contentsScale = scale

        shade.fillColor = CGColor(srgbRed: 0.62, green: 0.72, blue: 0.88, alpha: 0.85)
        shade.contentsScale = scale
        shade.setAffineTransform(CGAffineTransform(translationX: 0, y: -1.2))

        body.colors = [CGColor(srgbRed: 0.80, green: 0.86, blue: 0.95, alpha: 1),
                       CGColor(srgbRed: 0.96, green: 0.97, blue: 1.00, alpha: 1),
                       CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)]
        body.locations = [0, 0.35, 1]
        body.startPoint = CGPoint(x: 0.5, y: 0)
        body.endPoint = CGPoint(x: 0.5, y: 1)
        body.contentsScale = scale
        bodyMask.contentsScale = scale
        body.mask = bodyMask

        layer.addSublayer(shade)
        layer.addSublayer(body)
    }

    // MARK: Driving

    func setPaused(_ pause: Bool) {
        paused = pause
        if !pause, let step = pendingStep {
            pendingStep = nil
            step()
        }
    }

    /// Point the pile at a new surface (nil: no Dock on this screen).
    func update(surface new: Surface?) {
        if shoveling { pendingSurface = .some(new); return }
        guard new != surface else { return }
        let old = surface
        surface = new
        guard let s = new else {
            heights = []
            Shoveler.quietly { shade.path = nil; bodyMask.path = nil }
            return
        }

        let count = min(200, max(8, Int(s.width / 5)))
        if let old, old.thickness == s.thickness, !heights.isEmpty {
            heights = Self.resample(heights, to: count)   // Dock grew or shrank: stretch the pile
        } else {
            heights = Array(repeating: s.highWater * 0.04, count: count)   // a light dusting
        }
        Shoveler.quietly {
            body.frame = CGRect(x: s.minX - 2, y: s.y - 2, width: s.width + 4, height: s.highWater * 2 + 8)
            bodyMask.frame = body.bounds
        }
        show(heights, duration: 0)
    }

    /// Called every few seconds: let a little more snow settle.
    func tick(dt: Double) {
        guard enabled, !paused, !shoveling, let s = surface, dt > 0, growth > 0 else { return }
        grow(dt: dt * growth, on: s)
        show(heights, duration: dt)
        if level(on: s) >= s.highWater {
            after(dt) { [weak self] in self?.startShoveling() }
            shoveling = true
        }
    }

    // MARK: Growth

    private func grow(dt: Double, on s: Surface) {
        let n = heights.count
        let perTick = s.highWater / CGFloat(pileMinutes * 60) * CGFloat(dt)

        for i in 0..<n { heights[i] += perTick * .random(in: 0.3...1.7) }
        if Bool.random() {                                  // a little drift somewhere
            let c = Int.random(in: 0..<n), r = max(2, n / 12)
            for i in max(0, c - r)...min(n - 1, c + r) {
                let d = CGFloat(i - c) / CGFloat(r)
                heights[i] += perTick * 1.5 * (1 - d * d)
            }
        }

        // Settle: soften, then respect the angle of repose.
        var soft = heights
        for i in 1..<(n - 1) { soft[i] = 0.2 * heights[i - 1] + 0.6 * heights[i] + 0.2 * heights[i + 1] }
        heights = soft
        let maxStep = s.width / CGFloat(n - 1) * 0.7
        for _ in 0..<2 {
            for i in 0..<(n - 1) {
                let d = heights[i] - heights[i + 1]
                if abs(d) > maxStep {
                    let move = (abs(d) - maxStep) / 2 * (d > 0 ? 1 : -1)
                    heights[i] -= move
                    heights[i + 1] += move
                }
            }
        }
        let cap = s.highWater * 1.8
        heights = heights.map { min($0, cap) }
    }

    /// Typical depth across the middle of the pile.
    private func level(on s: Surface) -> CGFloat {
        let n = heights.count
        let middle = (n / 5)..<(n - n / 5)
        guard !middle.isEmpty else { return 0 }
        return middle.map { heights[$0] * taper(CGFloat($0) / CGFloat(n - 1), s) }.reduce(0, +) / CGFloat(middle.count)
    }

    // MARK: Clearing

    /// Send someone out now, however much snow there is.
    func clearNow(using choice: Clearer? = nil) {
        guard enabled, !shoveling, !paused, surface != nil else { return }
        shoveling = true
        startShoveling(using: choice)
    }

    /// Testing: a full, drifted pile, just under the point where someone comes out.
    func fillUp() {
        guard enabled, !shoveling, let s = surface, !heights.isEmpty else { return }
        var h = heights.indices.map { _ in s.highWater * .random(in: 0.8...1.1) }
        for _ in 0..<3 where h.count > 2 {
            h = h.indices.map { i in (h[max(0, i - 1)] + 2 * h[i] + h[min(h.count - 1, i + 1)]) / 4 }
        }
        heights = h
        show(heights, duration: 1.0, timing: .easeInEaseOut)
    }

    private func startShoveling(using choice: Clearer? = nil) {
        guard let s = surface else { shoveling = false; return }
        shoveling = true
        switch (choice ?? clearer).resolved {
        case .plow: runPlow(on: s)
        case .snowmobile: runSnowmobile(on: s)
        default: runShoveller(on: s)
        }
    }

    /// The routine is over: reset the pile and pick up any Dock change we held back.
    func finishClearing(notify: Bool = true) {
        heights = heights.map { _ in 0 }
        show(heights, duration: 0.2)
        shoveling = false
        if notify { onCleared?() }
        if let pending = pendingSurface {
            pendingSurface = nil
            update(surface: pending)
        }
    }

    private func runShoveller(on s: Surface) {

        let fig = Shoveler(height: s.figureHeight, contentsScale: scale)
        layer.addSublayer(fig.layer)

        let fromLeft = s.entryFromLeft ?? Bool.random()
        let dir: CGFloat = fromLeft ? 1 : -1
        let start = fromLeft ? s.minX : s.maxX
        let end = fromLeft ? s.maxX : s.minX
        let chunk = max(14, fig.height * 1.5)
        let speed = max(22, fig.height * 1.6)
        let offstage = start - dir * (fig.reach + 12)

        // Walk out to the near end of the pile.
        fig.place(x: offstage, y: s.y, facing: dir)
        Shoveler.quietly { fig.layer.opacity = 0 }
        fig.fade(to: 1, duration: 0.6)
        let firstStand = start - dir * fig.reach
        let walkIn = Double(abs(firstStand - offstage) / speed)
        fig.walk(to: firstStand, duration: walkIn)

        func shovel(clearedTo edge: CGFloat) {
            guard dir > 0 ? edge < end : edge > end else { return finish() }
            let next = dir > 0 ? min(edge + chunk, end) : max(edge - chunk, end)
            let stand = next - dir * fig.reach            // blade lands on the next edge
            let walk = Double(abs(stand - fig.x) / speed)
            fig.walk(to: stand, duration: walk)
            after(walk) { [weak self] in
                guard let self else { return }
                fig.stopLegs()
                fig.scoop(duration: 0.22)
                self.after(0.22) { [weak self] in
                    guard let self else { return }
                    fig.lift(duration: 0.4)
                    self.clear(from: start, to: next, on: s)
                    self.after(0.3) { [weak self] in self?.toss(from: fig.throwPoint, away: -dir, size: fig.height) }
                    self.after(0.4) { [weak self] in
                        fig.rest(duration: 0.25)
                        self?.after(0.3) { shovel(clearedTo: next) }
                    }
                }
            }
        }

        func finish() {
            // Turn around and head home, fading out at the edge.
            fig.face(-dir)
            let home = Double(abs(offstage - fig.x) / (speed * 1.4))
            fig.walk(to: offstage, duration: home)
            after(max(0, home - 0.6)) { fig.fade(to: 0, duration: 0.6) }
            after(home) { [weak self] in
                fig.stopLegs()
                fig.layer.removeFromSuperlayer()
                self?.finishClearing()
            }
        }

        after(walkIn) { shovel(clearedTo: start) }
    }

    func clear(from start: CGFloat, to edge: CGFloat, on s: Surface, duration: Double = 0.3) {
        let lo = min(start, edge), hi = max(start, edge)
        let n = heights.count
        for i in 0..<n {
            let x = s.minX + s.width * CGFloat(i) / CGFloat(n - 1)
            if x >= lo - 0.5 && x <= hi + 0.5 { heights[i] = 0 }
        }
        show(heights, duration: duration, timing: .easeOut)
    }

    /// x of column `i`.
    func columnX(_ i: Int, on s: Surface) -> CGFloat {
        s.minX + s.width * CGFloat(i) / CGFloat(max(1, heights.count - 1))
    }

    /// Visible depth of `h` at `x` (tapered at the ends like the drawing).
    func depth(of h: [CGFloat], at x: CGFloat, on s: Surface) -> CGFloat {
        guard h.count >= 2, x >= s.minX, x <= s.maxX else { return 0 }
        let t = (x - s.minX) / s.width
        let f = t * CGFloat(h.count - 1)
        let j = min(Int(f), h.count - 2)
        let u = f - CGFloat(j)
        return (h[j] * (1 - u) + h[j + 1] * u) * taper(t, s)
    }

    /// A shovelful flung over the shoulder, breaking into flurries mid-air.
    func toss(from point: CGPoint, away dir: CGFloat, size: CGFloat) {
        let u = size / 16
        for k in 0..<5 {
            let r = (k == 0 ? 2.0 : .random(in: 0.7...1.3)) * u
            let dot = CAShapeLayer()
            dot.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
            dot.fillColor = CGColor(srgbRed: 0.98, green: 0.99, blue: 1, alpha: 1)
            dot.contentsScale = scale
            Shoveler.quietly {
                dot.position = point
                dot.opacity = 0
            }
            layer.addSublayer(dot)

            let land = CGPoint(x: point.x + dir * .random(in: 10...24) * u, y: point.y - .random(in: 4...12) * u)
            let control = CGPoint(x: point.x + dir * .random(in: 3...8) * u, y: point.y + .random(in: 6...12) * u)
            let arc = CGMutablePath()
            arc.move(to: point)
            arc.addQuadCurve(to: land, control: control)

            let fly = CAKeyframeAnimation(keyPath: "position")
            fly.path = arc
            let fadeOut = CAKeyframeAnimation(keyPath: "opacity")
            fadeOut.values = [1, 0.9, 0]
            fadeOut.keyTimes = [0, 0.5, 1]
            let puff = CABasicAnimation(keyPath: "transform.scale")
            puff.fromValue = 1
            puff.toValue = 1.7

            let group = CAAnimationGroup()
            group.animations = [fly, fadeOut, puff]
            group.duration = .random(in: 0.7...0.95)
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            dot.add(group, forKey: "toss")
            after(group.duration + 0.05) { dot.removeFromSuperlayer() }
        }
    }

    // MARK: Drawing

    func show(_ h: [CGFloat], duration: Double, timing: CAMediaTimingFunctionName = .linear) {
        guard let s = surface, h.count >= 2 else { return }
        let outline = path(for: h, on: s)
        var toBody = CGAffineTransform(translationX: -body.frame.minX, y: -body.frame.minY)
        let masked = outline.copy(using: &toBody)

        for (target, newPath) in [(shade as CAShapeLayer, outline as CGPath?), (bodyMask, masked)] {
            let from = target.presentation()?.path ?? target.path
            Shoveler.quietly { target.path = newPath }
            guard duration > 0, let from else { continue }
            let a = CABasicAnimation(keyPath: "path")
            a.fromValue = from
            a.toValue = newPath
            a.duration = duration
            a.timingFunction = CAMediaTimingFunction(name: timing)
            target.add(a, forKey: "path")
        }
    }

    func taper(_ t: CGFloat, _ s: Surface) -> CGFloat {
        let edge = min(0.3, 12 / max(s.width, 1))
        let e = min(t, 1 - t) / edge
        return e >= 1 ? 1 : e * e * (3 - 2 * e)
    }

    /// Smooth Catmull-Rom outline over the columns, tapering to nothing at
    /// both ends. Always the same number of elements, so it animates cleanly.
    private func path(for h: [CGFloat], on s: Surface) -> CGPath {
        let n = h.count
        let points = (0..<n).map { i -> CGPoint in
            let t = CGFloat(i) / CGFloat(n - 1)
            return CGPoint(x: s.minX + s.width * t, y: s.y + h[i] * taper(t, s))
        }
        let p = CGMutablePath()
        p.move(to: CGPoint(x: s.minX, y: s.y))
        p.addLine(to: points[0])
        for i in 0..<(n - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, n - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: max(s.y, p1.y + (p2.y - p0.y) / 6))
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: max(s.y, p2.y - (p3.y - p1.y) / 6))
            p.addCurve(to: p2, control1: c1, control2: c2)
        }
        p.addLine(to: CGPoint(x: s.maxX, y: s.y))
        p.closeSubpath()
        return p
    }

    private static func resample(_ h: [CGFloat], to count: Int) -> [CGFloat] {
        guard h.count >= 2, count >= 2 else { return Array(repeating: h.first ?? 0, count: count) }
        return (0..<count).map { i in
            let f = CGFloat(i) / CGFloat(count - 1) * CGFloat(h.count - 1)
            let j = min(Int(f), h.count - 2)
            let t = f - CGFloat(j)
            return h[j] * (1 - t) + h[j + 1] * t
        }
    }

    // MARK: Timing

    /// Run `block` after `seconds`; if the display went to sleep in the
    /// meantime, hold it until we're resumed so the routine picks up cleanly.
    func after(_ seconds: Double, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            if self.paused {
                let earlier = self.pendingStep
                self.pendingStep = { earlier?(); block() }
            } else {
                block()
            }
        }
    }
}
