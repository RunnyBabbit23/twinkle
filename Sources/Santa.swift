import AppKit
import QuartzCore

/// Santa's sleigh and four reindeer flying across the screen, trailing
/// sparkles, dropping gifts that arc down and land under the tree.
final class SantaFlight {
    let layer = CALayer()
    private(set) var flying = false
    private let scale: CGFloat
    private var paused = false
    private var pendingSteps: [() -> Void] = []

    init(size: CGSize, scale: CGFloat) {
        self.scale = scale
        layer.frame = CGRect(origin: .zero, size: size)
        layer.contentsScale = scale
    }

    func setPaused(_ pause: Bool) {
        paused = pause
        if !pause {
            let steps = pendingSteps
            pendingSteps = []
            steps.forEach { $0() }
        }
    }

    /// Seconds after take-off that the sleigh passes over `x`.
    func timeToReach(_ x: CGFloat) -> Double {
        let sc = min(1.25, max(0.8, layer.bounds.width / 1700))
        return Double((x + 175 * sc) / (125 * sc))
    }

    /// One pass left to right. `drops` are landing spots for the gifts;
    /// `makeGift` builds each one and `landed` hands it over once it's down.
    func fly(drops: [CGPoint], into giftHost: CALayer, makeGift: @escaping () -> CALayer,
             landed: @escaping (CALayer) -> Void) {
        guard !flying else { return }
        flying = true

        let size = layer.bounds.size
        let sc = min(1.25, max(0.8, size.width / 1700))
        let speed = 125 * sc
        let x0 = -175 * sc, x1 = size.width + 60 * sc
        let duration = Double((x1 - x0) / speed)
        let baseY = size.height * 0.68
        let amp = 18 * sc, period = 3.2

        func position(at t: Double) -> CGPoint {
            CGPoint(x: x0 + speed * CGFloat(t), y: baseY + amp * CGFloat(sin(2 * .pi * t / period)))
        }

        let team = makeTeam(scale: sc)
        Shoveler.quietly {
            team.position = position(at: 0)
            layer.addSublayer(team)
        }

        // Fly along a gentle sine, tilting with the climb and dip.
        let samples = Int(duration / 0.1) + 1
        let times = (0...samples).map { Double($0) / Double(samples) * duration }
        let path = CAKeyframeAnimation(keyPath: "position")
        path.values = times.map { NSValue(point: position(at: $0)) }
        path.duration = duration
        path.calculationMode = .linear
        let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilt.values = times.map { t -> CGFloat in
            let climb = amp * CGFloat(2 * .pi / period * cos(2 * .pi * t / period))
            return atan(climb / speed) * 0.8
        }
        tilt.duration = duration
        let flight = CAAnimationGroup()
        flight.animations = [path, tilt]
        flight.duration = duration
        Shoveler.quietly { team.position = position(at: duration) }
        team.add(flight, forKey: "flight")

        // Sparkles shed from the back of the sleigh, left hanging in the air.
        let trail = makeTrail()
        Shoveler.quietly { layer.insertSublayer(trail, below: team) }
        let rear = CGPoint(x: -30 * sc, y: 6 * sc)
        let trailPath = CAKeyframeAnimation(keyPath: "emitterPosition")
        trailPath.values = times.map { t -> NSValue in
            let p = position(at: t)
            return NSValue(point: CGPoint(x: p.x + rear.x, y: p.y + rear.y))
        }
        trailPath.duration = duration
        Shoveler.quietly { trail.emitterPosition = (trailPath.values?.last as? NSValue)?.pointValue ?? .zero }
        trail.add(trailPath, forKey: "follow")

        // Gifts: thrown from the sack with some of the sleigh's speed, falling
        // under gravity. Solve for when to let go so each lands on its spot.
        let gravity = 520 * sc
        let carry = speed * 0.5
        let sack = CGPoint(x: -24 * sc, y: 24 * sc)
        for target in drops {
            var release = 0.0
            for _ in 0..<3 {
                let drop = position(at: release)
                let fall = sqrt(max(0, Double(2 * (drop.y + sack.y - target.y) / gravity)))
                release = Double((target.x - carry * CGFloat(fall) - sack.x - x0) / speed)
            }
            guard release > 0, release < duration else { continue }
            after(release) { [weak self] in
                guard let self else { return }
                let p = position(at: release)
                self.drop(makeGift(), from: CGPoint(x: p.x + sack.x, y: p.y + sack.y), to: target,
                          carry: carry, gravity: gravity, into: giftHost, landed: landed)
            }
        }

        after(duration) { [weak self] in
            Shoveler.quietly { trail.birthRate = 0 }
            team.removeFromSuperlayer()
            self?.after(2) { trail.removeFromSuperlayer() }
            self?.flying = false
        }
    }

    private func drop(_ gift: CALayer, from start: CGPoint, to target: CGPoint, carry: CGFloat, gravity: CGFloat,
                      into host: CALayer, landed: @escaping (CALayer) -> Void) {
        let fall = Double(sqrt(max(1, 2 * (start.y - target.y) / gravity)))
        Shoveler.quietly {
            gift.position = target
            host.addSublayer(gift)
        }

        // x moves steadily; y follows t² (a cubic Bézier with these control
        // points is exactly a parabola), so the arc is a true throw.
        let x = CABasicAnimation(keyPath: "position.x")
        x.fromValue = start.x
        x.toValue = target.x
        x.duration = fall
        let y = CABasicAnimation(keyPath: "position.y")
        y.fromValue = start.y
        y.toValue = target.y
        y.duration = fall
        y.timingFunction = CAMediaTimingFunction(controlPoints: 1.0 / 3, 0, 2.0 / 3, 1.0 / 3)
        let tumble = CABasicAnimation(keyPath: "transform.rotation.z")
        tumble.fromValue = CGFloat.random(in: -1.2...1.2)
        tumble.toValue = 0
        tumble.duration = fall
        tumble.timingFunction = CAMediaTimingFunction(name: .easeOut)
        // A little squash as it lands in the snow.
        let squashX = CAKeyframeAnimation(keyPath: "transform.scale.x")
        squashX.values = [1, 1.14, 0.97, 1]
        let squashY = CAKeyframeAnimation(keyPath: "transform.scale.y")
        squashY.values = [1, 0.82, 1.05, 1]
        for s in [squashX, squashY] {
            s.beginTime = fall
            s.duration = 0.35
        }

        let group = CAAnimationGroup()
        group.animations = [x, y, tumble, squashX, squashY]
        group.duration = fall + 0.35
        gift.add(group, forKey: "drop")
        landed(gift)
    }

    // MARK: Drawing

    /// Sleigh at the origin (runners on y = 0), reindeer ahead of it, facing right.
    private func makeTeam(scale sc: CGFloat) -> CALayer {
        let team = CALayer()
        team.bounds = .zero
        team.sublayerTransform = CATransform3DMakeScale(sc, sc, 1)
        let cs = scale * sc * 1.5

        func shape(_ path: CGPath, _ fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) -> CAShapeLayer {
            let s = CAShapeLayer()
            s.path = path
            s.fillColor = fill
            s.strokeColor = stroke
            s.lineWidth = width
            s.lineCap = .round
            s.lineJoin = .round
            s.contentsScale = cs
            return s
        }
        func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: x, y: y, width: w, height: h), transform: nil)
        }

        let gold = RGB(0.88, 0.70, 0.26).cg()
        let red = RGB(0.80, 0.08, 0.11).cg()
        let white = RGB(0.98, 0.98, 0.98).cg()
        let skin = RGB(0.99, 0.82, 0.68).cg()

        // Reindeer, back to front so the leader overlaps.
        let deerSpots = [CGPoint(x: 54, y: 22), CGPoint(x: 82, y: 25), CGPoint(x: 110, y: 22), CGPoint(x: 138, y: 25)]

        // Reins from Santa's hands through each harness.
        let reins = CGMutablePath()
        reins.move(to: CGPoint(x: 6, y: 21))
        for spot in deerSpots { reins.addLine(to: CGPoint(x: spot.x + 4, y: spot.y + 1)) }
        team.addSublayer(shape(reins, nil, stroke: RGB(0.35, 0.18, 0.08).cg(), width: 0.8))

        for (i, spot) in deerSpots.enumerated() {
            team.addSublayer(makeReindeer(at: spot, phase: Double(i) * 0.11, cs: cs))
        }

        // Sack behind Santa.
        team.addSublayer(shape(ellipse(-31, 16, 17, 17), RGB(0.55, 0.36, 0.20).cg()))
        team.addSublayer(shape(ellipse(-26, 30, 7, 4), RGB(0.42, 0.26, 0.14).cg()))

        // Santa.
        team.addSublayer(shape(ellipse(-15, 12, 18, 18), red))                         // body
        team.addSublayer(shape(CGPath(rect: CGRect(x: -15, y: 17, width: 18, height: 2.4), transform: nil), RGB(0.1, 0.08, 0.08).cg()))
        let arm = CGMutablePath()
        arm.move(to: CGPoint(x: -4, y: 24))
        arm.addLine(to: CGPoint(x: 5, y: 21))
        team.addSublayer(shape(arm, nil, stroke: red, width: 4))
        team.addSublayer(shape(ellipse(3.5, 19, 4, 4), RGB(0.12, 0.10, 0.10).cg()))  // mitten
        team.addSublayer(shape(ellipse(-9, 27, 9.5, 9.5), skin))                       // face
        team.addSublayer(shape(ellipse(-11, 21, 11, 10), white))                       // beard
        team.addSublayer(shape(ellipse(-5, 28.6, 7, 2.6), white))                      // moustache
        team.addSublayer(shape(ellipse(-0.6, 30, 2.6, 2.4), RGB(0.95, 0.55, 0.50).cg()))  // nose
        team.addSublayer(shape(ellipse(-2.6, 32.3, 1.2, 1.2), RGB(0.1, 0.1, 0.1).cg()))   // eye
        let hat = CGMutablePath()
        hat.move(to: CGPoint(x: -9.5, y: 35))
        hat.addLine(to: CGPoint(x: 0.5, y: 35))
        hat.addQuadCurve(to: CGPoint(x: -14, y: 42), control: CGPoint(x: -2, y: 45))
        hat.closeSubpath()
        team.addSublayer(shape(hat, red))
        team.addSublayer(shape(CGPath(roundedRect: CGRect(x: -10.5, y: 33.6, width: 12, height: 3), cornerWidth: 1.4,
                                      cornerHeight: 1.4, transform: nil), white))
        team.addSublayer(shape(ellipse(-16.5, 39.5, 4, 4), white))                     // pompom

        // Sleigh body with gold trim, on curled runners.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -34, y: 27))
        body.addLine(to: CGPoint(x: -32, y: 9))
        body.addQuadCurve(to: CGPoint(x: -27, y: 5), control: CGPoint(x: -32, y: 5))
        body.addLine(to: CGPoint(x: 16, y: 5))
        body.addQuadCurve(to: CGPoint(x: 27, y: 15), control: CGPoint(x: 26, y: 5))
        body.addQuadCurve(to: CGPoint(x: 31, y: 21), control: CGPoint(x: 26, y: 21))
        body.addQuadCurve(to: CGPoint(x: 17, y: 16), control: CGPoint(x: 22, y: 16))
        body.addLine(to: CGPoint(x: -22, y: 16))
        body.addQuadCurve(to: CGPoint(x: -34, y: 27), control: CGPoint(x: -24, y: 26))
        body.closeSubpath()
        team.addSublayer(shape(body, red, stroke: gold, width: 1.1))
        let trim = CGMutablePath()
        trim.move(to: CGPoint(x: -28, y: 10))
        trim.addLine(to: CGPoint(x: 18, y: 10))
        team.addSublayer(shape(trim, nil, stroke: gold, width: 1))

        let runner = CGMutablePath()
        runner.move(to: CGPoint(x: -31, y: 5))
        runner.addQuadCurve(to: CGPoint(x: -26, y: 0), control: CGPoint(x: -31, y: 0))
        runner.addLine(to: CGPoint(x: 24, y: 0))
        runner.addQuadCurve(to: CGPoint(x: 32, y: 8), control: CGPoint(x: 32, y: 0))
        runner.addQuadCurve(to: CGPoint(x: 27, y: 9), control: CGPoint(x: 30, y: 12))
        for x in [-18, 10] as [CGFloat] {
            runner.move(to: CGPoint(x: x, y: 0))
            runner.addLine(to: CGPoint(x: x, y: 5))
        }
        team.addSublayer(shape(runner, nil, stroke: gold, width: 1.6))
        return team
    }

    private func makeReindeer(at spot: CGPoint, phase: Double, cs: CGFloat) -> CALayer {
        let deer = CALayer()
        deer.bounds = .zero
        deer.position = spot

        let brown = RGB(0.55, 0.36, 0.20).cg()
        let dark = RGB(0.38, 0.24, 0.13).cg()
        func shape(_ path: CGPath, _ fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) -> CAShapeLayer {
            let s = CAShapeLayer()
            s.path = path
            s.fillColor = fill
            s.strokeColor = stroke
            s.lineWidth = width
            s.lineCap = .round
            s.contentsScale = cs
            return s
        }

        // Legs pivot at the body and gallop.
        func leg(x: CGFloat, forward: Bool, shade: CGFloat) -> CALayer {
            let l = CALayer()
            l.bounds = .zero
            l.position = CGPoint(x: x, y: -1)
            l.addSublayer(shape(CGPath(rect: CGRect(x: -0.9, y: -8.5, width: 1.8, height: 8.5), transform: nil),
                                RGB(0.50 * shade, 0.32 * shade, 0.18 * shade).cg()))
            l.addSublayer(shape(CGPath(rect: CGRect(x: -1, y: -9.6, width: 2, height: 1.4), transform: nil),
                                RGB(0.15, 0.10, 0.08).cg()))
            let gallop = CABasicAnimation(keyPath: "transform.rotation.z")
            gallop.fromValue = forward ? -0.9 : 0.5
            gallop.toValue = forward ? 0.2 : -0.6
            gallop.duration = 0.24
            gallop.autoreverses = true
            gallop.repeatCount = .infinity
            gallop.timeOffset = phase
            gallop.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            l.add(gallop, forKey: "gallop")
            return l
        }
        deer.addSublayer(leg(x: 6, forward: true, shade: 0.8))
        deer.addSublayer(leg(x: -7, forward: false, shade: 0.8))

        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -14, y: 1.5, width: 4.5, height: 3.5), transform: nil),
                               RGB(0.96, 0.94, 0.90).cg()))                                    // tail
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -11, y: -4, width: 22, height: 9.5), transform: nil), brown))
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -7, y: -4, width: 14, height: 4), transform: nil),
                               RGB(0.80, 0.66, 0.50).cg()))                                    // belly
        let neck = CGMutablePath()
        neck.addLines(between: [CGPoint(x: 4, y: 3), CGPoint(x: 9, y: 13), CGPoint(x: 13, y: 12), CGPoint(x: 10, y: 1)])
        neck.closeSubpath()
        deer.addSublayer(shape(neck, brown))
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 8.5, y: 9.5, width: 9, height: 5.6), transform: nil), brown))
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 14.5, y: 9.6, width: 4.6, height: 3.8), transform: nil), dark))
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 17.4, y: 11.4, width: 2, height: 2), transform: nil),
                               RGB(0.12, 0.08, 0.06).cg()))                                    // nose
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 12.4, y: 12.8, width: 1.3, height: 1.3), transform: nil),
                               RGB(0.08, 0.06, 0.05).cg()))                                    // eye
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 8.2, y: 13.4, width: 3.6, height: 1.9), transform: nil), dark))

        let antlers = CGMutablePath()
        for dx in [0, 2.2] as [CGFloat] {
            antlers.move(to: CGPoint(x: 11 + dx, y: 14.5))
            antlers.addLine(to: CGPoint(x: 8.5 + dx, y: 21))
            antlers.move(to: CGPoint(x: 10 + dx, y: 17.5))
            antlers.addLine(to: CGPoint(x: 12.6 + dx, y: 20))
            antlers.move(to: CGPoint(x: 9.2 + dx, y: 19.3))
            antlers.addLine(to: CGPoint(x: 6.5 + dx, y: 21))
        }
        deer.addSublayer(shape(antlers, nil, stroke: RGB(0.82, 0.70, 0.50).cg(), width: 1.1))

        // Harness with a little gold bell.
        deer.addSublayer(shape(CGPath(rect: CGRect(x: 3, y: -3.5, width: 2.4, height: 9), transform: nil),
                               RGB(0.80, 0.10, 0.12).cg()))
        deer.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 2.9, y: -5.6, width: 2.6, height: 2.6), transform: nil),
                               RGB(1, 0.82, 0.25).cg()))

        deer.addSublayer(leg(x: 8, forward: true, shade: 1))
        deer.addSublayer(leg(x: -5, forward: false, shade: 1))

        let bob = CABasicAnimation(keyPath: "position.y")
        bob.fromValue = spot.y - 1.2
        bob.toValue = spot.y + 1.2
        bob.duration = 0.24
        bob.autoreverses = true
        bob.repeatCount = .infinity
        bob.timeOffset = phase
        deer.add(bob, forKey: "bob")
        return deer
    }

    private func makeTrail() -> CAEmitterLayer {
        let e = CAEmitterLayer()
        e.frame = layer.bounds
        e.contentsScale = scale
        e.emitterShape = .point
        e.renderMode = .additive

        let spark = CAEmitterCell()
        spark.contents = Self.sparkle
        spark.contentsScale = 2
        spark.birthRate = 45
        spark.lifetime = 1.6
        spark.lifetimeRange = 0.5
        spark.velocity = 12
        spark.velocityRange = 10
        spark.emissionRange = .pi * 2
        spark.yAcceleration = -14
        spark.scale = 0.22
        spark.scaleRange = 0.1
        spark.scaleSpeed = -0.08
        spark.alphaSpeed = -0.6
        spark.spin = 1
        spark.spinRange = 2
        spark.color = CGColor(srgbRed: 1, green: 0.9, blue: 0.6, alpha: 1)
        spark.greenRange = 0.1
        spark.blueRange = 0.3
        e.emitterCells = [spark]
        return e
    }

    /// A small four-point twinkle.
    private static let sparkle: CGImage? = {
        let px = 32
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: space,
                                        colors: [CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                                                 CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0)] as CFArray,
                                        locations: [0, 1])
        else { return nil }
        let c = CGPoint(x: 16, y: 16)
        ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: 7, options: [])
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.9))
        let star = CGMutablePath()
        star.addLines(between: [CGPoint(x: 16, y: 1), CGPoint(x: 17.3, y: 14.7), CGPoint(x: 31, y: 16),
                                CGPoint(x: 17.3, y: 17.3), CGPoint(x: 16, y: 31), CGPoint(x: 14.7, y: 17.3),
                                CGPoint(x: 1, y: 16), CGPoint(x: 14.7, y: 14.7)])
        star.closeSubpath()
        ctx.addPath(star)
        ctx.fillPath()
        return ctx.makeImage()
    }()

    // MARK: Timing

    /// Like asyncAfter, but held while the display sleeps.
    private func after(_ seconds: Double, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            if self.paused { self.pendingSteps.append(block) } else { block() }
        }
    }
}
