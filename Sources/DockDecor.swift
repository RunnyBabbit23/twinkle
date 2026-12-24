import AppKit
import QuartzCore

/// Decorations on the Dock's screen: a garland of lights draped across the
/// front of the Dock, a small lit tree on its right end, the gifts Santa
/// leaves under it, and a snowman beside the Dock.
final class DockDecor {
    /// The Dock, in window coordinates.
    struct Local: Equatable {
        var edge: DockPlacement.Edge
        var autoHidden: Bool
        var thickness: CGFloat
        var surfaceY: CGFloat
        var minX: CGFloat
        var maxX: CGFloat
        var garland: ClosedRange<CGFloat>?
    }

    /// Behind the snow pile (the garland hangs on the Dock's face).
    let back = CALayer()
    /// In front of the snow pile (the tree and gifts stand in the snow).
    let front = CALayer()

    /// Santa's latest gifts, laid out for where the tree stood when he took off.
    private var giftHost = CALayer()
    private var giftOrigin: (base: CGPoint, height: CGFloat)?
    private var garland: CALayer?
    private var tree: CALayer?
    private var snowman: Snowman?
    private(set) var showGarland = true
    private(set) var showTree = true
    private(set) var showSnowman = true
    private(set) var dock: Local?
    private var config: LightConfig
    private let scale: CGFloat
    private let clock: SceneClock

    init(size: CGSize, scale: CGFloat, config: LightConfig, clock: SceneClock) {
        self.scale = scale
        self.clock = clock
        self.config = config
        for l in [back, front] {
            l.frame = CGRect(origin: .zero, size: size)
            l.contentsScale = scale
        }
        front.addSublayer(giftHost)
    }

    func update(dock new: Local?) {
        guard new != dock else { return }
        dock = new
        rebuild()
        moveGiftsWithTree()
    }

    func apply(config new: LightConfig) {
        guard new != config else { return }
        config = new
        rebuild()
    }

    func show(garland: Bool, tree: Bool, snowman: Bool) {
        guard garland != showGarland || tree != showTree || snowman != showSnowman else { return }
        if !tree, showTree { clearGifts(duration: 0.6) }
        showGarland = garland
        showTree = tree
        showSnowman = snowman
        rebuild()
    }

    // MARK: Tree geometry (window coordinates)

    var treeHeight: CGFloat {
        guard let d = dock else { return 0 }
        return min(90, max(48, d.thickness * 1.15))
    }

    var treeBase: CGPoint? {
        guard let d = dock, showTree else { return nil }
        let halfWidth = treeHeight * 0.33
        // Right end of a bottom Dock; the middle of a side Dock's top end.
        let x = d.edge == .bottom ? d.maxX - halfWidth - 6 : (d.minX + d.maxX) / 2
        return CGPoint(x: x, y: d.surfaceY)
    }

    /// The tree as something vehicles have to jump over.
    var treeObstacle: SnowPile.Obstacle? {
        guard let base = treeBase else { return nil }
        let half = treeHeight * 0.36
        return SnowPile.Obstacle(span: (base.x - half)...(base.x + half), height: treeHeight * 1.1)
    }

    // MARK: Snowman

    private var snowmanHeight: CGFloat {
        guard let d = dock else { return 0 }
        return min(64, max(40, d.thickness * 0.92))
    }

    /// He stands on the left end of a bottom Dock, across from the tree;
    /// beside a side Dock, on the ground.
    private var snowmanSpot: CGPoint? {
        guard let d = dock else { return nil }
        let half = snowmanHeight * 0.36
        switch d.edge {
        case .bottom:
            return CGPoint(x: d.minX + half + 6, y: d.surfaceY)
        case .left:
            return CGPoint(x: d.thickness + half + 16, y: 0)
        case .right:
            return CGPoint(x: front.bounds.width - d.thickness - half - 16, y: 0)
        }
    }

    var snowmanX: CGFloat? { snowman?.layer.position.x }

    /// The snowman, if he's standing on the Dock where the snow is.
    var snowmanObstacle: SnowPile.Obstacle? {
        guard let man = snowman, let d = dock, d.edge == .bottom else { return nil }
        let x = man.layer.position.x, half = snowmanHeight * 0.36
        return SnowPile.Obstacle(span: (x - half)...(x + half), height: snowmanHeight)
    }

    /// More snow cleared: the snowman gets his next piece.
    func snowmanGrow() { snowman?.grow() }

    var snowmanFinished: Bool { snowman?.complete ?? false }

    /// The finished snowman melts away and the base of a new one appears.
    func startNewSnowman() {
        guard let old = snowman, old.complete else { return }
        Snowman.savedStage = 1
        let man = Snowman(height: old.height, contentsScale: scale)
        Shoveler.quietly {
            man.layer.position = old.layer.position
            front.insertSublayer(man.layer, below: old.layer)
        }
        snowman = man
        man.appear(after: 1.3)
        old.melt(duration: 1.8)
        clock.after(1.9) { old.layer.removeFromSuperlayer() }
    }

    /// He waves (or hops) a moment from now.
    func snowmanCheer(after delay: Double) {
        clock.after(delay) { [weak self] in self?.snowman?.wave() }
    }

    // MARK: Gifts

    /// A fresh place for the next flight's gifts; the last lot fades away.
    func startGifts() -> CALayer {
        clearGifts(duration: 1.2)
        giftOrigin = treeBase.map { ($0, treeHeight) }
        return giftHost
    }

    /// The Dock changed size: the gifts (even ones still falling) go where the tree goes.
    private func moveGiftsWithTree() {
        guard let origin = giftOrigin else { return }
        guard let base = treeBase else { return clearGifts(duration: 0.4) }
        let k = treeHeight / origin.height
        Shoveler.quietly {
            giftHost.setAffineTransform(CGAffineTransform(translationX: base.x, y: base.y)
                .scaledBy(x: k, y: k)
                .translatedBy(x: -origin.base.x, y: -origin.base.y))
        }
    }

    /// Three spots around the foot of the tree.
    func giftTargets() -> [CGPoint] {
        guard let base = treeBase else { return [] }
        let w = treeHeight * 0.66
        return [-0.42, 0.04, 0.40].map { CGPoint(x: base.x + w * $0 + .random(in: -2...2), y: base.y) }
    }

    func makeGift() -> CALayer {
        Self.gift(size: treeHeight * 0.21, scale: scale)
    }

    /// Fade out the gifts already under the tree.
    func clearGifts(duration: Double) {
        let old = giftHost
        giftOrigin = nil
        Shoveler.quietly {
            giftHost = CALayer()
            front.insertSublayer(giftHost, above: old)
        }
        Shoveler.animate(old, "opacity", from: Float(1), to: Float(0), duration: duration, timing: .easeInEaseOut)
        clock.after(duration + 0.1) { old.removeFromSuperlayer() }
    }

    // MARK: Building

    private func rebuild() {
        Shoveler.quietly {
            garland?.removeFromSuperlayer()
            tree?.removeFromSuperlayer()
            snowman?.layer.removeFromSuperlayer()
            garland = nil
            tree = nil
            snowman = nil
            guard let d = dock else { return }

            if showSnowman, let spot = snowmanSpot {
                let man = Snowman(height: snowmanHeight, contentsScale: scale)
                man.layer.position = spot
                front.insertSublayer(man.layer, at: 0)
                snowman = man
            }
            if showGarland, let span = d.garland, d.edge == .bottom, !d.autoHidden, span.upperBound - span.lowerBound > 40 {
                let g = makeGarland(span: span, dock: d)
                back.addSublayer(g)
                garland = g
            }
            if let base = treeBase {
                let t = makeTree(base: base, height: treeHeight)
                front.insertSublayer(t, below: giftHost)
                tree = t
            }
        }
    }

    /// Loose swags hooked just under the top edge of the Dock, from the
    /// first icon to the last.
    private func makeGarland(span: ClosedRange<CGFloat>, dock d: Local) -> CALayer {
        let width = span.upperBound - span.lowerBound
        let swags = max(2, Int((width / 95).rounded()))
        let y = d.surfaceY - 2.5
        let hooks = (0...swags).map { CGPoint(x: span.lowerBound + width * CGFloat($0) / CGFloat(swags), y: y) }
        let k = d.thickness / 59
        let fairy = config.style == .fairy
        let spec = LightStrand.Spec(hooks: hooks, sag: d.thickness * 0.32,
                                    bulbsPerSwag: fairy ? 8 : 3,
                                    bulbSize: (fairy ? 0.9 : 0.45) * k,
                                    wireWidth: 1.6 * k, clips: true, colorOffset: 2, sway: 0.1)
        return LightStrand(spec: spec, config: config, contentsScale: scale).layer
    }

    private func makeTree(base: CGPoint, height h: CGFloat) -> CALayer {
        let tree = CALayer()
        tree.bounds = .zero
        tree.position = base
        let w = h * 0.66

        // Trunk.
        tree.addSublayer(shape(CGPath(rect: CGRect(x: -0.07 * h, y: -0.02 * h, width: 0.14 * h, height: 0.16 * h),
                                      transform: nil), fill: RGB(0.36, 0.22, 0.12).cg()))

        // Three tiers of branches, each with a little snow along its hem.
        let tiers: [(bottom: CGFloat, halfWidth: CGFloat, top: CGFloat)] = [
            (0.12 * h, 0.50 * w, 0.58 * h),
            (0.36 * h, 0.39 * w, 0.80 * h),
            (0.58 * h, 0.27 * w, 0.97 * h),
        ]
        for (i, t) in tiers.enumerated() {
            let green = RGB(0.06 + 0.02 * CGFloat(i), 0.34 + 0.04 * CGFloat(i), 0.16 + 0.02 * CGFloat(i))
            tree.addSublayer(shape(tierPath(t.bottom, t.halfWidth, t.top, h), fill: green.cg()))

            let shade = CGMutablePath()                       // right side in shadow
            shade.move(to: CGPoint(x: 0, y: t.top))
            shade.addLine(to: CGPoint(x: 0, y: t.bottom - 0.05 * h))
            shade.addQuadCurve(to: CGPoint(x: t.halfWidth, y: t.bottom), control: CGPoint(x: t.halfWidth * 0.5, y: t.bottom - 0.05 * h))
            shade.addQuadCurve(to: CGPoint(x: 0, y: t.top), control: CGPoint(x: t.halfWidth * 0.52, y: (t.top + t.bottom) / 2))
            tree.addSublayer(shape(shade, fill: CGColor(gray: 0, alpha: 0.18)))

            let hem = CGMutablePath()
            hem.move(to: CGPoint(x: -t.halfWidth, y: t.bottom))
            hem.addQuadCurve(to: CGPoint(x: t.halfWidth, y: t.bottom), control: CGPoint(x: 0, y: t.bottom - 0.06 * h))
            let snow = shape(hem, fill: nil)
            snow.strokeColor = CGColor(srgbRed: 0.96, green: 0.98, blue: 1, alpha: 0.9)
            snow.lineWidth = 0.035 * h
            snow.lineCap = .round
            snow.strokeStart = 0.04
            snow.strokeEnd = 0.62
            tree.addSublayer(snow)
        }

        // Lights wrapped round the tree: diagonal bands, higher on the left.
        let fairy = config.style == .fairy
        let k = h / 68
        let bands: [(tier: Int, at: CGFloat)] = [(0, 0.22), (0, 0.62), (1, 0.42), (2, 0.35)]
        for (n, band) in bands.enumerated() {
            let t = tiers[band.tier]
            let rise = 0.045 * h
            func halfWidth(at y: CGFloat) -> CGFloat { t.halfWidth * max(0, 1 - (y - t.bottom) / (t.top - t.bottom)) * 0.92 }
            let yMid = t.bottom + (t.top - t.bottom) * band.at
            let left = CGPoint(x: -halfWidth(at: yMid + rise), y: yMid + rise)
            let right = CGPoint(x: halfWidth(at: yMid - rise), y: yMid - rise)
            let length = right.x - left.x
            let gap = (fairy ? 0.07 : 0.15) * h
            let size: CGFloat = config.style == .vintage ? 0.21 * k : config.style == .globe ? 0.26 * k : 0.6 * k
            let spec = LightStrand.Spec(hooks: [left, right], sag: 0.035 * h,
                                        bulbsPerSwag: max(2, Int(length / gap)), bulbSize: size,
                                        wireWidth: 0.9 * k, clips: false, colorOffset: n * 2, sway: 0.2)
            tree.addSublayer(LightStrand(spec: spec, config: config, contentsScale: scale).layer)
        }

        tree.addSublayer(makeStar(center: CGPoint(x: 0, y: 0.97 * h + 0.05 * h), radius: 0.085 * h))
        return tree
    }

    private func tierPath(_ bottom: CGFloat, _ halfWidth: CGFloat, _ top: CGFloat, _ h: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let mid = (top + bottom) / 2
        p.move(to: CGPoint(x: 0, y: top))
        p.addQuadCurve(to: CGPoint(x: -halfWidth, y: bottom), control: CGPoint(x: -halfWidth * 0.52, y: mid))
        p.addQuadCurve(to: CGPoint(x: halfWidth, y: bottom), control: CGPoint(x: 0, y: bottom - 0.06 * h))
        p.addQuadCurve(to: CGPoint(x: 0, y: top), control: CGPoint(x: halfWidth * 0.52, y: mid))
        p.closeSubpath()
        return p
    }

    /// A five-point gold star with a soft glow that breathes slowly.
    private func makeStar(center: CGPoint, radius r: CGFloat) -> CALayer {
        let star = CALayer()
        star.bounds = .zero
        star.position = center

        let b = config.brightness
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.frame = CGRect(x: -3.2 * r, y: -3.2 * r, width: 6.4 * r, height: 6.4 * r)
        let gold = RGB(1, 0.82, 0.30)
        glow.colors = [gold.cg(0.75 * b), gold.cg(0.32 * b), gold.cg(0.08 * b), gold.cg(0)]
        glow.locations = [0, 0.25, 0.6, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.contentsScale = scale
        star.addSublayer(glow)

        let p = CGMutablePath()
        for i in 0..<10 {
            let radius = i % 2 == 0 ? r : r * 0.42
            let angle = CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let pt = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        let body = shape(p, fill: RGB(1, 0.86, 0.34).cg())
        body.strokeColor = RGB(0.90, 0.62, 0.12).cg()
        body.lineWidth = 0.6
        body.lineJoin = .round
        star.addSublayer(body)
        star.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -0.22 * r, y: -0.1 * r, width: 0.44 * r, height: 0.44 * r),
                                      transform: nil), fill: CGColor(srgbRed: 1, green: 1, blue: 0.9, alpha: 0.85)))

        if config.effect != .steady {
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1
            pulse.toValue = 0.6
            pulse.duration = 2.8
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 30)
            glow.add(pulse, forKey: "pulse")
        }
        return star
    }

    /// A wrapped present: box, lid, ribbon and bow. Anchored at the bottom centre.
    private static func gift(size s: CGFloat, scale: CGFloat) -> CALayer {
        let papers = [RGB(0.85, 0.12, 0.15), RGB(0.14, 0.45, 0.86), RGB(0.10, 0.58, 0.30),
                      RGB(0.95, 0.74, 0.20), RGB(0.58, 0.26, 0.74), RGB(0.97, 0.97, 0.97)]
        let paper = papers.randomElement()!
        let ribbon = paper == RGB(0.97, 0.97, 0.97) || paper == RGB(0.95, 0.74, 0.20)
            ? RGB(0.86, 0.12, 0.16) : [RGB(1, 0.84, 0.30), RGB(0.98, 0.98, 0.98)].randomElement()!
        let w = s * .random(in: 0.9...1.25), h = s * .random(in: 0.75...1.05)

        let g = CALayer()
        g.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        g.anchorPoint = CGPoint(x: 0.5, y: 0)
        g.contentsScale = scale

        func add(_ path: CGPath, _ color: CGColor) {
            let l = CAShapeLayer()
            l.path = path
            l.fillColor = color
            l.contentsScale = scale
            g.addSublayer(l)
        }
        add(CGPath(rect: CGRect(x: 0, y: 0, width: w, height: h * 0.8), transform: nil), paper.cg())
        add(CGPath(rect: CGRect(x: w * 0.7, y: 0, width: w * 0.3, height: h * 0.8), transform: nil), CGColor(gray: 0, alpha: 0.13))
        add(CGPath(roundedRect: CGRect(x: -0.06 * w, y: h * 0.76, width: w * 1.12, height: h * 0.24),
                   cornerWidth: 0.6, cornerHeight: 0.6, transform: nil), paper.darker(0.9).cg())
        add(CGPath(rect: CGRect(x: w * 0.42, y: 0, width: w * 0.16, height: h), transform: nil), ribbon.cg())
        add(CGPath(rect: CGRect(x: -0.06 * w, y: h * 0.82, width: w * 1.12, height: h * 0.1), transform: nil), ribbon.darker(0.92).cg())
        add(CGPath(ellipseIn: CGRect(x: w * 0.5 - w * 0.34, y: h * 0.96, width: w * 0.32, height: h * 0.26), transform: nil), ribbon.cg())
        add(CGPath(ellipseIn: CGRect(x: w * 0.5 + w * 0.02, y: h * 0.96, width: w * 0.32, height: h * 0.26), transform: nil), ribbon.cg())
        add(CGPath(ellipseIn: CGRect(x: w * 0.5 - w * 0.08, y: h * 0.95, width: w * 0.16, height: h * 0.16), transform: nil), ribbon.darker(0.8).cg())
        return g
    }

    private func shape(_ path: CGPath, fill: CGColor?) -> CAShapeLayer {
        let s = CAShapeLayer()
        s.path = path
        s.fillColor = fill
        s.contentsScale = scale * 1.5
        return s
    }
}
