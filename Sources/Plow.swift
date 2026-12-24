import AppKit
import QuartzCore

/// A little municipal snowplow: orange truck, yellow blade, a softly
/// sweeping amber beacon, and a driver in a bobble hat. Drawn in a
/// 16-unit-tall design space (y up, facing +x, wheels on y = 0).
final class Plow {
    let layer = CALayer()
    let unit: CGFloat
    private let rig = Draw.group()
    private var wheels: [CALayer] = []
    private let beaconGlow: CAGradientLayer

    /// From the truck's centre to the front of the blade, in points.
    var bladeFront: CGFloat { 12.8 * unit }
    /// Top of the exhaust stack, relative to the centre.
    var stack: CGPoint { CGPoint(x: -3.4 * unit, y: 14.8 * unit) }

    init(height: CGFloat, contentsScale: CGFloat) {
        unit = height / 16
        let cs = contentsScale * max(1, unit)
        func add(_ to: CALayer, _ path: CGPath, _ fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) {
            to.addSublayer(Draw.shape(path, fill, stroke: stroke, width: width, scale: cs))
        }
        let orange = RGB(0.95, 0.50, 0.10)
        let yellow = RGB(0.99, 0.78, 0.12)
        let dark = CGColor(gray: 0.12, alpha: 1)

        layer.bounds = .zero
        layer.addSublayer(rig)

        // Exhaust stack and the beacon's glow sit behind the cab.
        add(rig, Draw.line([CGPoint(x: -3.4, y: 11.5), CGPoint(x: -3.4, y: 14.8)]), nil,
            stroke: CGColor(gray: 0.42, alpha: 1), width: 0.9)
        beaconGlow = Draw.glow(RGB(1, 0.62, 0.1), center: CGPoint(x: 1.1, y: 13.2), radius: 6.5, alpha: 0.75, scale: cs)
        rig.addSublayer(beaconGlow)

        // Salt hopper, chassis, hood, cab.
        let hopper = CGMutablePath()
        hopper.addLines(between: [CGPoint(x: -10.2, y: 5), CGPoint(x: -10.8, y: 9.6),
                                  CGPoint(x: -3.6, y: 9.6), CGPoint(x: -3.6, y: 5)])
        hopper.closeSubpath()
        add(rig, hopper, orange.darker(0.78).cg())
        add(rig, Draw.line([CGPoint(x: -10.6, y: 8.6), CGPoint(x: -3.8, y: 8.6)]), nil,
            stroke: orange.darker(0.6).cg(), width: 0.5)
        add(rig, Draw.round(-10.4, 2.3, 18.4, 3.2, 0.6), orange.darker(0.88).cg())
        add(rig, Draw.round(4.6, 4.8, 4.2, 3.6, 0.9), orange.cg())
        add(rig, Draw.round(-3.2, 4.8, 8.6, 7.5, 1.3), orange.cg())

        // Driver behind the glass.
        add(rig, Draw.ellipse(-0.2, 7.9, 2.7, 2.7), RGB(0.99, 0.84, 0.70).cg())
        add(rig, Draw.round(-0.4, 10.0, 3.1, 1.3, 0.6), RGB(0.12, 0.45, 0.80).cg())
        add(rig, Draw.ellipse(0.6, 11.0, 1.1, 1.1), CGColor(gray: 0.97, alpha: 1))
        add(rig, Draw.round(-1.8, 7.6, 6.2, 3.9, 0.7), CGColor(srgbRed: 0.72, green: 0.88, blue: 1, alpha: 0.5))
        add(rig, Draw.line([CGPoint(x: 1.6, y: 7.6), CGPoint(x: 1.6, y: 11.5)]), nil, stroke: orange.darker(0.85).cg(), width: 0.4)

        // Beacon on the roof.
        add(rig, Draw.round(0.1, 12.2, 2.0, 1.5, 0.7), RGB(1, 0.66, 0.12).cg())
        add(rig, Draw.ellipse(0.5, 12.8, 0.6, 0.5), CGColor(srgbRed: 1, green: 0.95, blue: 0.8, alpha: 0.9))

        // Headlight and a stripe.
        rig.addSublayer(Draw.glow(RGB(1, 0.94, 0.65), center: CGPoint(x: 8.6, y: 6.9), radius: 3.2, alpha: 0.6, scale: cs))
        add(rig, Draw.ellipse(7.9, 6.3, 1.2, 1.1), RGB(1, 0.96, 0.75).cg())
        add(rig, Draw.line([CGPoint(x: -10, y: 3.6), CGPoint(x: 7.6, y: 3.6)]), nil,
            stroke: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.75), width: 0.5)

        // Blade on its push frame, with a steel cutting edge.
        add(rig, Draw.line([CGPoint(x: 7.8, y: 3.4), CGPoint(x: 10.6, y: 2.8)]), nil, stroke: dark, width: 1.0)
        add(rig, Draw.line([CGPoint(x: 7.8, y: 5.2), CGPoint(x: 10.8, y: 4.6)]), nil, stroke: dark, width: 0.7)
        let blade = CGMutablePath()
        blade.move(to: CGPoint(x: 10.0, y: 0.25))
        blade.addQuadCurve(to: CGPoint(x: 12.8, y: 7.6), control: CGPoint(x: 9.6, y: 5.6))
        blade.addLine(to: CGPoint(x: 13.4, y: 7.2))
        blade.addQuadCurve(to: CGPoint(x: 11.6, y: 0.25), control: CGPoint(x: 11.0, y: 4.6))
        blade.closeSubpath()
        add(rig, blade, yellow.cg(), stroke: yellow.darker(0.7).cg(), width: 0.3)
        add(rig, Draw.line([CGPoint(x: 10.0, y: 0.3), CGPoint(x: 11.8, y: 0.3)]), nil,
            stroke: CGColor(gray: 0.62, alpha: 1), width: 0.6)

        // Wheels, each with a hub mark so you can see them turn.
        for wx in [-6.4, 3.4] as [CGFloat] {
            let w = Draw.group(at: CGPoint(x: wx, y: 2.7))
            add(w, Draw.ellipse(-2.7, -2.7, 5.4, 5.4), dark)
            add(w, Draw.ellipse(-1.3, -1.3, 2.6, 2.6), CGColor(gray: 0.6, alpha: 1))
            add(w, Draw.line([CGPoint(x: 0, y: 0), CGPoint(x: 1.2, y: 0)]), nil, stroke: CGColor(gray: 0.25, alpha: 1), width: 0.5)
            add(w, Draw.line([CGPoint(x: 0, y: 0), CGPoint(x: -0.6, y: 1.05)]), nil, stroke: CGColor(gray: 0.25, alpha: 1), width: 0.5)
            add(w, Draw.line([CGPoint(x: 0, y: 0), CGPoint(x: -0.6, y: -1.05)]), nil, stroke: CGColor(gray: 0.25, alpha: 1), width: 0.5)
            rig.addSublayer(w)
            wheels.append(w)
        }

        // Beacon sweeps softly round.
        let sweep = CAKeyframeAnimation(keyPath: "opacity")
        sweep.values = [0.25, 1, 0.25]
        sweep.duration = 1.1
        sweep.repeatCount = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sweep.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 30)
        beaconGlow.add(sweep, forKey: "sweep")
        let stretch = CAKeyframeAnimation(keyPath: "transform.scale.x")
        stretch.values = [0.6, 1.2, 0.6]
        stretch.duration = 1.1
        stretch.repeatCount = .infinity
        beaconGlow.add(stretch, forKey: "stretch")

        // Diesel rumble.
        let rumble = CABasicAnimation(keyPath: "position.y")
        rumble.fromValue = 0
        rumble.toValue = 0.22
        rumble.duration = 0.09
        rumble.autoreverses = true
        rumble.repeatCount = .infinity
        rig.add(rumble, forKey: "rumble")
    }

    func place(at point: CGPoint, facing dir: CGFloat) {
        Shoveler.quietly {
            layer.position = point
            layer.setAffineTransform(CGAffineTransform(scaleX: dir * unit, y: unit))
        }
    }

    /// Turn the wheels for a speed in points per second (negative: reversing). 0 stops them.
    func roll(speed: CGFloat) {
        for w in wheels {
            w.removeAnimation(forKey: "roll")
            guard speed != 0 else { continue }
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = speed > 0 ? -2 * CGFloat.pi : 2 * CGFloat.pi
            turn.duration = Double(2 * .pi * 2.7 * unit / abs(speed))
            turn.repeatCount = .infinity
            w.add(turn, forKey: "roll")
        }
    }
}

extension SnowPile {
    /// The plow starts at the tree end and drives the length of the Dock,
    /// pushing a growing berm ahead of its blade. It delivers the berm to the
    /// snowman (his next piece) or, with no snowman, shoves it off the far
    /// end in a little avalanche. Then it backs up the way it came.
    func runPlow(on s: Surface) {
        let fig = s.figureHeight
        let plow = Plow(height: fig * 1.2, contentsScale: scale)
        let middle = (s.minX + s.maxX) / 2
        let fromLeft = s.entryFromLeft
            ?? obstacle.map { ($0.span.lowerBound + $0.span.upperBound) / 2 < middle }
            ?? snowman.map { ($0.span.lowerBound + $0.span.upperBound) / 2 > middle }
            ?? Bool.random()
        let dir: CGFloat = fromLeft ? 1 : -1
        let start = fromLeft ? s.minX : s.maxX
        let end = fromLeft ? s.maxX : s.minX
        let maxBerm = fig * 0.8
        let speed = min(120, max(50, s.width / 14))
        let c0 = start - dir * (plow.bladeFront + 2)
        // Stop with the berm against the snowman, if he's at the far end.
        var target: Obstacle?
        if let man = snowman {
            let near = dir > 0 ? man.span.lowerBound : man.span.upperBound
            if (near - middle) * dir > 0 { target = man }
        }
        let stopAt: CGFloat? = target.map { (dir > 0 ? $0.span.lowerBound : $0.span.upperBound) - dir * (maxBerm * 1.6 + 6) }
        let c1 = (stopAt ?? end + dir * maxBerm * 1.6) - dir * plow.bladeFront
        let warmUp = 1.2
        let drive = Double(abs(c1 - c0) / speed)
        let wait = 0.9
        let back = c0 - dir * fig
        let reverse = Double(abs(c1 - back) / (speed * 1.5))
        let total = warmUp + drive + wait + reverse
        let y = s.y

        // The truck: warm up, drive, pause, back up.
        plow.place(at: CGPoint(x: c0, y: y), facing: dir)
        let exhaust = Self.exhaust(size: layer.bounds.size, scale: scale, figure: fig)
        Shoveler.quietly {
            plow.layer.opacity = 0
            layer.addSublayer(exhaust)
            layer.addSublayer(plow.layer)
        }
        Shoveler.animate(plow.layer, "opacity", from: Float(0), to: Float(1), duration: 0.6, timing: .easeOut)
        let times = [0, warmUp, warmUp + drive, warmUp + drive + wait, total].map { NSNumber(value: $0 / total) }
        let xs = [c0, c0, c1, c1, back]
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = xs.map { NSValue(point: CGPoint(x: $0, y: y)) }
        move.keyTimes = times
        // The drive is linear so the blade keeps pace with the berm steps below.
        move.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .linear),
                                CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeInEaseOut)]
        move.duration = total
        Shoveler.quietly { plow.layer.position = CGPoint(x: back, y: y) }
        plow.layer.add(move, forKey: "drive")

        let stack = CGPoint(x: plow.stack.x * dir, y: plow.stack.y)
        let puff = CAKeyframeAnimation(keyPath: "emitterPosition")
        puff.values = xs.map { NSValue(point: CGPoint(x: $0 + stack.x, y: y + stack.y)) }
        puff.keyTimes = times
        puff.timingFunctions = move.timingFunctions
        puff.duration = total
        Shoveler.quietly { exhaust.emitterPosition = CGPoint(x: back + stack.x, y: y + stack.y) }
        exhaust.add(puff, forKey: "follow")

        after(warmUp) { plow.roll(speed: speed) }
        after(warmUp + drive) { plow.roll(speed: 0) }
        after(warmUp + drive + wait) { plow.roll(speed: -speed * 1.5) }

        // The blade and its berm, in steps the pile's path animates between.
        let steps = max(6, Int(drive / 0.15))
        let stepTime = drive / Double(steps)
        var pushed: CGFloat = 0
        var spilled = false
        for k in 1...steps {
            after(warmUp + stepTime * Double(k - 1)) { [weak self] in
                guard let self else { return }
                let blade = c0 + dir * (plow.bladeFront + speed * CGFloat(stepTime * Double(k)))
                var h = self.heights
                let n = h.count
                let dx = s.width / CGFloat(max(1, n - 1))
                for i in 0..<n {
                    let x = self.columnX(i, on: s)
                    if (x - start) * dir >= -1, (blade - x) * dir >= 0 {
                        pushed += h[i] * dx
                        h[i] = 0
                    }
                }
                let berm = min(maxBerm, 2 + 0.33 * sqrt(pushed))
                let reach = berm * 1.6 + 4
                for i in 0..<n {
                    let d = (self.columnX(i, on: s) - blade) * dir
                    guard d >= 0, d <= reach else { continue }
                    let q = d / reach
                    h[i] = max(h[i], berm * sqrt(max(0, 1 - q * q)) * (1 - 0.25 * q))
                }
                self.heights = h
                self.show(h, duration: stepTime)

                // Snow tumbling over the top of the blade once it's full.
                if berm >= maxBerm * 0.95, k % 4 == 0 {
                    self.toss(from: CGPoint(x: blade + dir * 2, y: s.y + berm), away: dir, size: fig * 0.55)
                }
                // Over the edge it goes (unless the snowman is waiting for it).
                if stopAt == nil, !spilled, (blade + dir * reach * 0.5 - end) * dir >= 0 {
                    spilled = true
                    self.avalanche(from: CGPoint(x: end, y: s.y + berm * 0.6), down: s.floorY,
                                   dir: dir, size: fig, count: 10 + Int(min(14, pushed / 600)))
                }
            }
        }

        // Hand the berm over: it flies up onto the snowman.
        if target != nil {
            after(warmUp + drive + 0.3) { [weak self] in
                guard let self else { return }
                let blade = c1 + dir * plow.bladeFront
                for k in 0..<3 {
                    self.after(Double(k) * 0.12) {
                        self.toss(from: CGPoint(x: blade + dir * maxBerm, y: s.y + maxBerm * 0.5), away: dir, size: fig * 0.8)
                    }
                }
                self.after(0.35) {
                    for i in self.heights.indices where (self.columnX(i, on: s) - blade) * dir >= -2 { self.heights[i] = 0 }
                    self.show(self.heights, duration: 0.4, timing: .easeIn)
                    self.onCleared?()
                }
            }
        }

        after(total - 0.6) {
            Shoveler.animate(plow.layer, "opacity", from: Float(1), to: Float(0), duration: 0.6, timing: .easeIn)
        }
        after(total) { [weak self] in
            plow.roll(speed: 0)
            plow.layer.removeFromSuperlayer()
            Shoveler.quietly { exhaust.birthRate = 0 }
            self?.after(2.5) { exhaust.removeFromSuperlayer() }
            self?.finishClearing(notify: target == nil)
        }
    }

    /// Lumps of snow pouring off the end of the Dock and landing in a heap below.
    func avalanche(from edge: CGPoint, down floor: CGFloat, dir: CGFloat, size: CGFloat, count: Int) {
        let u = size / 16
        for k in 0..<count {
            let r = CGFloat.random(in: 0.9...2.2) * u
            let dot = CAShapeLayer()
            dot.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
            dot.fillColor = CGColor(srgbRed: 0.98, green: 0.99, blue: 1, alpha: 1)
            dot.contentsScale = scale
            let from = CGPoint(x: edge.x - dir * .random(in: 0...6) * u, y: edge.y + .random(in: -3...3) * u)
            let land = CGPoint(x: edge.x + dir * .random(in: 1...12) * u, y: floor + r * 0.6)
            Shoveler.quietly {
                dot.position = land
                dot.opacity = 0
            }
            layer.addSublayer(dot)

            let arc = CGMutablePath()
            arc.move(to: from)
            arc.addQuadCurve(to: land, control: CGPoint(x: edge.x + dir * .random(in: 3...9) * u, y: from.y + 3 * u))
            let fall = Double(sqrt(max(0.04, 2 * (from.y - floor) / 600)))
            let fly = CAKeyframeAnimation(keyPath: "position")
            fly.path = arc
            fly.duration = fall
            fly.timingFunction = CAMediaTimingFunction(name: .easeIn)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.7, 1]
            fade.duration = fall + 1.6
            let squash = CAKeyframeAnimation(keyPath: "transform.scale.y")
            squash.values = [1, 1, 0.6, 0.75]
            squash.keyTimes = [0, NSNumber(value: fall / (fall + 1.6)), NSNumber(value: (fall + 0.15) / (fall + 1.6)), 1]
            squash.duration = fall + 1.6

            let group = CAAnimationGroup()
            group.animations = [fly, fade, squash]
            group.duration = fall + 1.6
            group.beginTime = dot.convertTime(CACurrentMediaTime(), from: nil) + Double(k) * 0.05 + .random(in: 0...0.12)
            group.fillMode = .backwards
            dot.add(group, forKey: "fall")
            after(group.duration + 1) { dot.removeFromSuperlayer() }
        }
    }

    private static func exhaust(size: CGSize, scale: CGFloat, figure fig: CGFloat) -> CAEmitterLayer {
        let e = CAEmitterLayer()
        e.frame = CGRect(origin: .zero, size: size)
        e.contentsScale = scale
        e.emitterShape = .point
        let c = CAEmitterCell()
        c.contents = Snowfall.flakeImage
        c.contentsScale = 2
        c.birthRate = 7
        c.lifetime = 1.6
        c.velocity = 14 * fig / 27
        c.velocityRange = 5
        c.emissionLongitude = .pi / 2         // straight up (point emitter)
        c.emissionRange = 0.4
        c.xAcceleration = 0
        c.scale = 0.12 * fig / 27
        c.scaleSpeed = 0.22 * fig / 27
        c.alphaSpeed = -0.45
        c.color = CGColor(srgbRed: 0.62, green: 0.64, blue: 0.68, alpha: 0.55)
        e.emitterCells = [c]
        return e
    }
}
