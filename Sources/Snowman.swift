import AppKit
import QuartzCore

/// A snowman beside the Dock, built a piece at a time from the snow that
/// gets cleared: base, middle, head, then a face, then hat, scarf and stick
/// arms. Once he's finished he waves (at Santa, too). Drawn in a 30-unit-tall
/// design space with his feet at the origin; progress survives a restart.
final class Snowman {
    static let finished = 5
    let layer = CALayer()
    let height: CGFloat
    private(set) var stage: Int
    private var pieces: [CALayer] = []          // pieces[0] is stage 1
    private let wavingArm = Draw.group(at: CGPoint(x: 4.3, y: 16.4))
    private let unit: CGFloat
    private let cs: CGFloat

    static var savedStage: Int {
        get { min(finished, max(1, UserDefaults.standard.object(forKey: "snowmanStage") as? Int ?? 1)) }
        set { UserDefaults.standard.set(newValue, forKey: "snowmanStage") }
    }

    init(height: CGFloat, contentsScale: CGFloat) {
        self.height = height
        unit = height / 30
        cs = contentsScale * max(1, unit)
        stage = Self.savedStage
        layer.bounds = .zero
        layer.setAffineTransform(CGAffineTransform(scaleX: unit, y: unit))

        let coal = CGColor(gray: 0.13, alpha: 1)
        let brown = RGB(0.40, 0.25, 0.13).cg()

        // 1-3: three balls, each popping up from where it sits.
        for (cy, r) in [(6.2, 6.4), (15.6, 4.7), (23.1, 3.6)] as [(CGFloat, CGFloat)] {
            let ball = piece(pivot: CGPoint(x: 0, y: cy - r))
            ball.addSublayer(snowball(center: CGPoint(x: 0, y: cy), radius: r))
            pieces.append(ball)
        }

        // 4: face and buttons.
        let face = piece(pivot: CGPoint(x: 0, y: 21))
        for ex in [-1.3, 1.3] as [CGFloat] { add(face, Draw.ellipse(ex - 0.5, 23.6, 1.0, 1.0), coal) }
        let nose = CGMutablePath()
        nose.addLines(between: [CGPoint(x: 0.2, y: 23.0), CGPoint(x: 4.6, y: 22.4), CGPoint(x: 0.2, y: 22.1)])
        nose.closeSubpath()
        add(face, nose, RGB(0.98, 0.50, 0.10).cg())
        for (i, mx) in ([-1.6, -0.8, 0, 0.8, 1.6] as [CGFloat]).enumerated() {
            let my: CGFloat = 21.0 - (i == 0 || i == 4 ? 0 : i == 2 ? 0.55 : 0.4)
            add(face, Draw.ellipse(mx - 0.3, my, 0.6, 0.6), coal)
        }
        for by in [17.6, 15.4, 13.2] as [CGFloat] { add(face, Draw.ellipse(-0.55, by, 1.1, 1.1), coal) }
        pieces.append(face)

        // 5: scarf, stick arms and a top hat with holly.
        let dressed = piece(pivot: CGPoint(x: 0, y: 19))
        add(dressed, Draw.line([CGPoint(x: -4.3, y: 16.4), CGPoint(x: -9.8, y: 20.6)]), nil, stroke: brown, width: 0.7)
        add(dressed, Draw.line([CGPoint(x: -8.3, y: 19.5), CGPoint(x: -8.6, y: 21.8)]), nil, stroke: brown, width: 0.5)
        add(wavingArm, Draw.line([.zero, CGPoint(x: 5.4, y: 4.2)]), nil, stroke: brown, width: 0.7)
        add(wavingArm, Draw.line([CGPoint(x: 4.0, y: 3.1), CGPoint(x: 6.2, y: 2.8)]), nil, stroke: brown, width: 0.5)
        dressed.addSublayer(wavingArm)
        let red = RGB(0.86, 0.14, 0.16), green = RGB(0.10, 0.52, 0.28)
        add(dressed, Draw.round(-3.9, 19.0, 7.8, 1.9, 0.9), red.cg())
        let tail = CGMutablePath()
        tail.addLines(between: [CGPoint(x: 1.6, y: 19.4), CGPoint(x: 3.4, y: 19.4), CGPoint(x: 3.9, y: 14.8), CGPoint(x: 2.3, y: 15.0)])
        tail.closeSubpath()
        add(dressed, tail, red.darker(0.85).cg())
        for sy in [16.2, 17.6] as [CGFloat] {
            add(dressed, Draw.line([CGPoint(x: 2.2, y: sy), CGPoint(x: 3.7, y: sy)]), nil, stroke: green.cg(), width: 0.5)
        }
        // Charcoal with a light rim and a sheen, so it shows on a dark desktop too.
        let hat = RGB(0.22, 0.22, 0.27).cg(), rim = CGColor(gray: 0.78, alpha: 0.7)
        add(dressed, Draw.round(-2.5, 26.4, 5.0, 4.6, 0.4), hat, stroke: rim, width: 0.35)
        add(dressed, Draw.round(-3.8, 25.9, 7.6, 0.9, 0.4), hat, stroke: rim, width: 0.35)
        add(dressed, Draw.line([CGPoint(x: -1.7, y: 28.0), CGPoint(x: -1.7, y: 30.4)]), nil,
            stroke: CGColor(gray: 1, alpha: 0.35), width: 0.5)
        add(dressed, Draw.line([CGPoint(x: -2.5, y: 27.3), CGPoint(x: 2.5, y: 27.3)]), nil, stroke: red.cg(), width: 0.8)
        add(dressed, Draw.ellipse(1.0, 27.4, 1.6, 0.9), green.cg())
        add(dressed, Draw.ellipse(2.0, 27.9, 1.6, 0.9), green.cg())
        add(dressed, Draw.ellipse(1.6, 27.3, 0.8, 0.8), red.cg())
        pieces.append(dressed)

        for (i, p) in pieces.enumerated() {
            p.isHidden = i >= stage
            layer.addSublayer(p)
        }
    }

    var complete: Bool { stage >= Self.finished }

    /// Add the next piece, with a pop and a puff of snow. A finished snowman waves instead.
    func grow() {
        guard !complete else { return wave() }
        stage += 1
        Self.savedStage = stage
        let p = pieces[stage - 1]
        Shoveler.quietly { p.isHidden = false }
        let pop = CAKeyframeAnimation(keyPath: "transform.scale")
        pop.values = [0.15, 1.18, 0.94, 1]
        pop.keyTimes = [0, 0.45, 0.75, 1]
        pop.duration = 0.55
        pop.timingFunction = CAMediaTimingFunction(name: .easeOut)
        p.add(pop, forKey: "pop")
        puff(around: p.position)
        if complete {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.wave() }
        }
    }

    /// Wave if he has arms; otherwise a happy little hop.
    func wave() {
        guard complete else { return hop() }
        let w = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        w.values = [0, 0.85, 0.2, 0.85, 0.2, 0.85, 0]
        w.duration = 2.0
        w.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        wavingArm.add(w, forKey: "wave")
    }

    func hop() {
        let h = CAKeyframeAnimation(keyPath: "position.y")
        h.values = [0, 4 * unit, 0, 1.5 * unit, 0]
        h.keyTimes = [0, 0.3, 0.6, 0.8, 1]
        h.duration = 0.7
        h.isAdditive = true
        h.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn),
                             CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        layer.add(h, forKey: "hop")
    }

    /// Sink into a puddle and fade.
    func melt(duration: Double) {
        Shoveler.animate(layer, "transform.scale.y", from: unit, to: unit * 0.06, duration: duration, timing: .easeIn)
        Shoveler.animate(layer, "transform.scale.x", from: unit, to: unit * 1.3, duration: duration, timing: .easeIn)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.6, 1]
        fade.duration = duration
        Shoveler.quietly { layer.opacity = 0 }
        layer.add(fade, forKey: "melt")
    }

    /// Fade in after a moment.
    func appear(after delay: Double) {
        let total = delay + 0.8
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0, 1]
        fade.keyTimes = [0, NSNumber(value: delay / total), 1]
        fade.duration = total
        layer.add(fade, forKey: "appear")
    }

    // MARK: Drawing

    private func piece(pivot: CGPoint) -> CALayer {
        let p = Draw.group(at: pivot)
        p.sublayerTransform = CATransform3DMakeTranslation(-pivot.x, -pivot.y, 0)
        return p
    }

    private func add(_ to: CALayer, _ path: CGPath, _ fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) {
        to.addSublayer(Draw.shape(path, fill, stroke: stroke, width: width, scale: cs))
    }

    /// A white ball with a cool shadow on its lower right and a faint outline,
    /// so it still reads against a pale desktop.
    private func snowball(center c: CGPoint, radius r: CGFloat) -> CALayer {
        let ball = CALayer()
        let circle = CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
        let lit = CGPath(ellipseIn: CGRect(x: c.x - r * 1.12, y: c.y - r * 0.86, width: 2 * r, height: 2 * r), transform: nil)
        ball.addSublayer(Draw.shape(circle, CGColor(srgbRed: 0.97, green: 0.98, blue: 1, alpha: 1),
                                    stroke: CGColor(srgbRed: 0.45, green: 0.55, blue: 0.70, alpha: 0.35), width: 0.35, scale: cs))
        ball.addSublayer(Draw.shape(circle.subtracting(lit), CGColor(srgbRed: 0.70, green: 0.78, blue: 0.90, alpha: 0.7), scale: cs))
        return ball
    }

    private func puff(around point: CGPoint) {
        for _ in 0..<7 {
            let r = CGFloat.random(in: 0.6...1.3)
            let dot = Draw.shape(Draw.ellipse(-r, -r, 2 * r, 2 * r), CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), scale: cs)
            Shoveler.quietly {
                dot.position = point
                dot.opacity = 0
            }
            layer.addSublayer(dot)
            let angle = CGFloat.random(in: 0.2...(.pi - 0.2))
            let dist = CGFloat.random(in: 4...8)
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(point: point)
            move.toValue = NSValue(point: CGPoint(x: point.x + cos(angle) * dist, y: point.y + sin(angle) * dist))
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            let group = CAAnimationGroup()
            group.animations = [move, fade]
            group.duration = 0.6
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            dot.add(group, forKey: "puff")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { dot.removeFromSuperlayer() }
        }
    }
}
