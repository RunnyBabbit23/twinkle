import AppKit
import QuartzCore

/// Small drawing helpers shared by the vehicles.
enum Draw {
    static func shape(_ path: CGPath, _ fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0,
                      scale: CGFloat) -> CAShapeLayer {
        let s = CAShapeLayer()
        s.path = path
        s.fillColor = fill
        s.strokeColor = stroke
        s.lineWidth = width
        s.lineCap = .round
        s.lineJoin = .round
        s.contentsScale = scale
        return s
    }

    static func line(_ points: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: points)
        return p
    }

    static func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    static func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    /// An empty layer used as a pivot or group.
    static func group(at point: CGPoint = .zero) -> CALayer {
        let l = CALayer()
        l.bounds = .zero
        l.position = point
        return l
    }

    /// A soft round glow.
    static func glow(_ color: RGB, center: CGPoint, radius r: CGFloat, alpha: CGFloat, scale: CGFloat) -> CAGradientLayer {
        let g = CAGradientLayer()
        g.type = .radial
        g.frame = CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
        g.colors = [color.cg(alpha), color.cg(alpha * 0.4), color.cg(0)]
        g.locations = [0, 0.4, 1]
        g.startPoint = CGPoint(x: 0.5, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 1)
        g.contentsScale = scale
        return g
    }

    /// A short-lived spray of snow that a moving vehicle kicks up behind it.
    static func spray(size: CGSize, scale: CGFloat, speed: CGFloat, backward dir: CGFloat,
                      birth: Float = 90, upward: CGFloat = 0.75) -> CAEmitterLayer {
        let e = CAEmitterLayer()
        e.frame = CGRect(origin: .zero, size: size)
        e.contentsScale = scale
        e.emitterShape = .point
        e.birthRate = 0
        let c = CAEmitterCell()
        c.contents = Snowfall.flakeImage
        c.contentsScale = 2
        c.birthRate = birth
        c.lifetime = 0.55
        c.lifetimeRange = 0.15
        c.velocity = speed
        c.velocityRange = speed * 0.45
        // For a point emitter longitude 0 is +x and pi/2 straight up
        // (measured); tip it back behind the vehicle.
        c.emissionLongitude = .pi / 2 + dir * upward
        c.emissionRange = 0.45
        c.yAcceleration = -speed * 1.3
        c.scale = 0.15
        c.scaleRange = 0.06
        c.scaleSpeed = 0.2
        c.alphaSpeed = -1.5
        c.color = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95)
        e.emitterCells = [c]
        return e
    }
}

/// A snowmobile and its rider, from shape layers. Drawn in a 16-unit-tall
/// design space (y up, facing +x, track on y = 0) and scaled to `height`.
final class Snowmobile {
    let layer = CALayer()
    let unit: CGFloat
    /// Pivot near the middle, for flips.
    let spin = Draw.group(at: CGPoint(x: 0, y: 5))
    /// Everything, hung under the pivot; squashes on landing.
    let rig = Draw.group(at: CGPoint(x: 0, y: -5))
    let rider = Draw.group()
    let legs = Draw.group(at: CGPoint(x: -4.5, y: 6.6))
    let arm = Draw.group(at: CGPoint(x: -2.4, y: 11.0))
    private let tread: CAShapeLayer
    private let scarf = Draw.group(at: CGPoint(x: -3.4, y: 11.9))

    /// Nose to tail, in points.
    var length: CGFloat { 24 * unit }
    /// The back of the track, behind the centre, in points.
    var rear: CGFloat { 10 * unit }

    init(height: CGFloat, contentsScale: CGFloat) {
        unit = height / 16
        let cs = contentsScale * max(1, unit)
        func add(_ to: CALayer, _ path: CGPath, _ fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) {
            to.addSublayer(Draw.shape(path, fill, stroke: stroke, width: width, scale: cs))
        }

        let paint = [RGB(0.86, 0.13, 0.14), RGB(0.98, 0.76, 0.10), RGB(0.10, 0.62, 0.50),
                     RGB(0.20, 0.42, 0.92)].randomElement()!
        let jacket = paint == RGB(0.10, 0.62, 0.50) ? RGB(0.42, 0.20, 0.62) : RGB(0.10, 0.55, 0.48)
        let dark = CGColor(gray: 0.12, alpha: 1)
        let helmet = paint == RGB(0.86, 0.13, 0.14) ? RGB(0.98, 0.98, 0.98) : RGB(0.88, 0.14, 0.16)

        layer.bounds = .zero
        layer.addSublayer(spin)
        spin.addSublayer(rig)

        // Ski and strut.
        add(rig, Draw.line([CGPoint(x: 5.2, y: 0.8), CGPoint(x: 4.4, y: 3.6)]), nil,
            stroke: CGColor(gray: 0.45, alpha: 1), width: 0.9)
        let ski = CGMutablePath()
        ski.move(to: CGPoint(x: 2.6, y: 0.45))
        ski.addLine(to: CGPoint(x: 11, y: 0.45))
        ski.addQuadCurve(to: CGPoint(x: 13.1, y: 2.0), control: CGPoint(x: 12.9, y: 0.4))
        add(rig, ski, nil, stroke: dark, width: 0.9)

        // Track, with a tread that runs while riding.
        add(rig, Draw.round(-10, 0, 11.5, 3.3, 1.6), dark)
        for wx in [-8.4, -4.6, -0.8] as [CGFloat] {
            add(rig, Draw.ellipse(wx - 0.9, 0.75, 1.8, 1.8), CGColor(gray: 0.38, alpha: 1))
        }
        tread = Draw.shape(Draw.round(-9.8, 0.2, 11.1, 2.9, 1.4), nil,
                           stroke: CGColor(gray: 0.32, alpha: 1), width: 0.55, scale: cs)
        tread.lineDashPattern = [0.9, 0.8]
        rig.addSublayer(tread)

        // Hood and body.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -10.6, y: 3.0))
        body.addLine(to: CGPoint(x: -10.6, y: 5.3))
        body.addLine(to: CGPoint(x: -1.5, y: 5.7))
        body.addLine(to: CGPoint(x: 5.4, y: 7.6))
        body.addQuadCurve(to: CGPoint(x: 12.3, y: 3.5), control: CGPoint(x: 11.2, y: 7.1))
        body.addLine(to: CGPoint(x: 11.4, y: 2.5))
        body.addLine(to: CGPoint(x: 1.5, y: 2.5))
        body.closeSubpath()
        add(rig, body, paint.cg())
        add(rig, Draw.line([CGPoint(x: -9.4, y: 4.2), CGPoint(x: 9.8, y: 4.7)]), nil,
            stroke: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.85), width: 0.6)
        add(rig, Draw.line([CGPoint(x: 1.5, y: 2.9), CGPoint(x: 11.2, y: 3.0)]), nil,
            stroke: paint.darker(0.7).cg(), width: 0.7)
        rig.addSublayer(Draw.glow(RGB(1, 0.93, 0.6), center: CGPoint(x: 11.4, y: 4.7), radius: 3.4, alpha: 0.55, scale: cs))
        add(rig, Draw.ellipse(10.6, 4.1, 1.5, 1.2), RGB(1, 0.95, 0.7).cg())

        // Seat, windshield, handlebar.
        add(rig, Draw.round(-9.8, 5.0, 8.4, 1.4, 0.6), CGColor(gray: 0.08, alpha: 1))
        let shield = CGMutablePath()
        shield.addLines(between: [CGPoint(x: 5.0, y: 7.5), CGPoint(x: 6.6, y: 10.4),
                                  CGPoint(x: 7.7, y: 10.1), CGPoint(x: 7.3, y: 6.9)])
        shield.closeSubpath()
        add(rig, shield, CGColor(srgbRed: 0.75, green: 0.9, blue: 1, alpha: 0.6))
        add(rig, Draw.line([CGPoint(x: 4.9, y: 7.3), CGPoint(x: 4.3, y: 8.8)]), nil, stroke: dark, width: 0.7)

        // Rider: legs (pivot at the hip), body, scarf, helmet, arm (pivot at the shoulder).
        rig.addSublayer(rider)
        let navy = RGB(0.14, 0.16, 0.30).cg()
        add(legs, Draw.line([.zero, CGPoint(x: 5.3, y: 1.0), CGPoint(x: 5.7, y: -1.4)]), nil, stroke: navy, width: 2.0)
        add(legs, Draw.ellipse(4.8, -2.4, 2.4, 1.4), RGB(0.25, 0.15, 0.08).cg())
        rider.addSublayer(legs)

        add(scarf, Draw.line([.zero, CGPoint(x: -3.6, y: 0.7), CGPoint(x: -3.2, y: -0.6), CGPoint(x: 0, y: -0.5)]),
            RGB(0.90, 0.16, 0.16).cg())
        let flutter = CABasicAnimation(keyPath: "transform.scale.y")
        flutter.fromValue = 1.0
        flutter.toValue = 0.55
        flutter.duration = 0.16
        flutter.autoreverses = true
        flutter.repeatCount = .infinity
        scarf.add(flutter, forKey: "flutter")
        rider.addSublayer(scarf)

        add(rider, Draw.line([CGPoint(x: -4.5, y: 6.9), CGPoint(x: -2.6, y: 11.4)]), nil, stroke: jacket.cg(), width: 3.4)
        add(rider, Draw.ellipse(-4.4, 11.3, 4.8, 4.8), helmet.cg())
        add(rider, Draw.round(-1.0, 12.6, 2.6, 1.7, 0.8), CGColor(srgbRed: 0.10, green: 0.12, blue: 0.18, alpha: 0.92))
        add(rider, Draw.line([CGPoint(x: -3.9, y: 15.6), CGPoint(x: -1.5, y: 15.9)]), nil,
            stroke: (helmet == RGB(0.98, 0.98, 0.98) ? paint : RGB(0.98, 0.98, 0.98)).cg(), width: 0.6)

        add(arm, Draw.line([.zero, CGPoint(x: 3.4, y: -1.4), CGPoint(x: 6.8, y: -2.4)]), nil, stroke: jacket.cg(), width: 1.4)
        add(arm, Draw.ellipse(6.1, -3.1, 1.5, 1.4), dark)
        rider.addSublayer(arm)
    }

    func place(at point: CGPoint, facing dir: CGFloat) {
        Shoveler.quietly {
            layer.position = point
            layer.setAffineTransform(CGAffineTransform(scaleX: dir * unit, y: unit))
        }
    }

    func runTread(_ on: Bool) {
        if on {
            let run = CABasicAnimation(keyPath: "lineDashPhase")
            run.fromValue = 0
            run.toValue = 1.7
            run.duration = 0.12
            run.repeatCount = .infinity
            tread.add(run, forKey: "run")
        } else {
            tread.removeAnimation(forKey: "run")
        }
    }
}

extension SnowPile {
    /// A snowmobiler rides the length of the pile, packing it down and
    /// spraying snow, launches off a kicker with a trick, then takes a big
    /// jump over the tree and lands on the ground beyond the Dock.
    func runSnowmobile(on s: Surface) {
        let fig = s.figureHeight
        let sled = Snowmobile(height: fig * 1.3, contentsScale: scale)
        // Towards the tree (and away from the snowman) on a bottom Dock.
        let middle = (s.minX + s.maxX) / 2
        let fromLeft = s.entryFromLeft
            ?? obstacle.map { ($0.span.lowerBound + $0.span.upperBound) / 2 > middle }
            ?? snowman.map { ($0.span.lowerBound + $0.span.upperBound) / 2 < middle }
            ?? true
        let dir: CGFloat = fromLeft ? 1 : -1
        let start = fromLeft ? s.minX : s.maxX
        let end = fromLeft ? s.maxX : s.minX
        let speed = min(165, max(85, s.width / 10))
        let gravity: CGFloat = 400 * fig / 27
        let snow = heights

        // Kickers: one just before the tree (or the end), one partway along if there's room.
        struct Ramp { var lip: CGFloat; var length: CGFloat; var height: CGFloat; var final: Bool }
        var finalLip = end - dir * 14
        var clearAbove = s.y + fig * 1.5
        if let ob = obstacle {
            let near = dir > 0 ? ob.span.lowerBound : ob.span.upperBound
            let along = (near - 6 - start) * dir
            if along > fig * 2, along < s.width { finalLip = near - dir * 6 }
            clearAbove = max(clearAbove, s.y + ob.height + fig * 0.9)
        }
        let finalLength = min(fig * 3.6, max(10, (finalLip - start) * dir * 0.7))
        var ramps = [Ramp(lip: finalLip, length: finalLength, height: fig * 0.75, final: true)]
        let room = (finalLip - start) * dir - finalLength
        let midLength = min(fig * 4.6, s.width * 0.2)
        let needed = midLength + 40 + speed * 1.5
        if room > needed {
            let lip = start + dir * (midLength + 30 + (room - needed) * .random(in: 0.35...0.7))
            ramps.insert(Ramp(lip: lip, length: midLength, height: fig * 1.0, final: false), at: 0)
        }
        func rampHeight(_ x: CGFloat) -> CGFloat {
            var h: CGFloat = 0
            for r in ramps {
                let d = (x - r.lip) * dir
                if d <= 0, d >= -r.length { h = max(h, r.height * pow(1 + d / r.length, 1.6)) }
                if d > 0, d < r.height * 1.1 { h = max(h, r.height * (1 - d / (r.height * 1.1))) }
            }
            return h
        }
        // Each kicker sits on top of the snow (blending in at its foot), so it
        // stands out however deep the pile is.
        // Under a kicker the snow is smoothed out, so it looks built, not lumpy.
        let tallest = ramps.map(\.height).max() ?? 1
        let reach = 6
        let smooth = snow.indices.map { i -> CGFloat in
            let lo = max(0, i - reach), hi = min(snow.count - 1, i + reach)
            return snow[lo...hi].reduce(0, +) / CGFloat(hi - lo + 1)
        }
        let rampCols = heights.indices.map { i -> CGFloat in
            let r = rampHeight(columnX(i, on: s))
            return r > 0 ? r + smooth[i] * min(1, r / (0.35 * tallest)) : 0
        }
        heights = zip(snow, rampCols).map { max($0, $1) }
        show(heights, duration: 1.2, timing: .easeInEaseOut)       // the kickers drift up

        // A faint blue-grey edge along each kicker, so it reads against the white pile.
        var edges: [CAShapeLayer] = []
        for r in ramps {
            let from = r.lip - dir * r.length, to = r.lip + dir * r.height * 1.1
            let n = max(4, Int(abs(to - from) / 3))
            let line = CGMutablePath()
            for k in 0...n {
                let x = from + (to - from) * CGFloat(k) / CGFloat(n)
                let p = CGPoint(x: x, y: s.y + depth(of: heights, at: x, on: s) - 0.6)
                k == 0 ? line.move(to: p) : line.addLine(to: p)
            }
            let edge = Draw.shape(line, nil, stroke: CGColor(srgbRed: 0.55, green: 0.65, blue: 0.84, alpha: 0.85),
                                  width: 1.2, scale: scale)
            Shoveler.quietly {
                edge.opacity = 0
                layer.addSublayer(edge)
            }
            edges.append(edge)
        }
        after(0.9) {
            for e in edges { Shoveler.animate(e, "opacity", from: Float(0), to: Float(1), duration: 0.5, timing: .easeOut) }
        }

        func ground(_ x: CGFloat) -> CGFloat {
            s.y + max(0.45 * depth(of: snow, at: x, on: s), depth(of: rampCols, at: x, on: s))
        }
        /// Where the sled comes down after the final jump: the Dock if it's still over it, else the ground.
        func landing(_ x: CGFloat) -> CGFloat {
            x >= s.minX && x <= s.maxX ? s.y : s.floorY
        }

        // Simulate the whole ride once, then hand Core Animation the keyframes.
        struct Frame { var pos: CGPoint; var angle: CGFloat; var squash: CGFloat; var lift: CGFloat; var fist: CGFloat; var spray: Float }
        var frames: [Frame] = []
        let dt = 1.0 / 30
        let idle = 1.3, wheelie = 0.7
        var t = 0.0
        var x = start - dir * (sled.length * 0.45)
        var y = s.y
        var vy: CGFloat = 0, vx = speed
        var airborne = false, finalDone = false
        var spinBase: CGFloat = 0
        var trick: (start: Double, length: Double, turns: CGFloat, superman: Bool, from: CGFloat)?
        var nextRamp = 0
        var lastLanding = -10.0, rideOutUntil = Double.infinity
        var lastClear = start
        var events: [(Double, () -> Void)] = []
        var clearMarks: [(time: Double, to: CGFloat)] = []
        var slope: CGFloat = 0

        while t < rideOutUntil, t < 90 {
            var lift: CGFloat = 0, fist: CGFloat = 0, spray: Float = 0
            if t < idle {
                slope = 0.012 * CGFloat(sin(t * 2 * .pi * 6))               // engine idling
            } else if !airborne {
                x += dir * vx * CGFloat(dt)
                y = finalDone ? landing(x) : ground(x)
                let ahead = finalDone ? landing(x + dir * 3) : ground(x + dir * 3)
                let behind = finalDone ? landing(x - dir * 3) : ground(x - dir * 3)
                slope = atan((ahead - behind) / 6)
                let moving = t - idle
                if moving < wheelie {                                     // pop a wheelie leaving
                    let w = 0.3 * CGFloat(sin(.pi * moving / wheelie))
                    slope += w
                    y += sled.rear * sin(w) * 0.6
                }
                let onSnow = x >= s.minX && x <= s.maxX && !finalDone
                spray = onSnow ? 1 : 0

                // Pack the snow down behind the track.
                let rearX = x - dir * sled.rear
                if onSnow, (rearX - lastClear) * dir > 34 {
                    let to = rearX
                    lastClear = to
                    clearMarks.append((t, to))
                    events.append((t, { [weak self] in self?.clear(from: start, to: to, on: s, duration: 0.4) }))
                }

                if nextRamp < ramps.count, (x - ramps[nextRamp].lip) * dir >= 0 {
                    // Launch!
                    let r = ramps[nextRamp]
                    nextRamp += 1
                    airborne = true
                    let apex = r.final ? max(clearAbove, y + fig * 1.4) : y + fig * 1.9
                    vy = sqrt(2 * gravity * max(10, apex - y))
                    vx = r.final ? speed * 1.12 : speed
                    let downTo = r.final ? s.floorY : s.y
                    let air = Double((vy + sqrt(vy * vy + 2 * gravity * max(0, y - downTo))) / gravity)
                    let superman = !r.final && Bool.random()
                    let turns: CGFloat = superman ? 0 : (r.final && air > 1.75 ? 2 : 1)
                    trick = (t + air * 0.08, air * 0.78, turns, superman, slope)
                    if r.final { finalDone = true }
                }
            } else {
                x += dir * vx * CGFloat(dt)
                vy -= gravity * CGFloat(dt)
                y += vy * CGFloat(dt)
                let floor = finalDone ? landing(x) : ground(x)
                if vy < 0, y <= floor {
                    y = floor
                    airborne = false
                    lastLanding = t
                    spinBase += (trick?.turns ?? 0) * 2 * .pi
                    trick = nil
                    vx = speed
                    let at = CGPoint(x: x, y: y + 2)
                    events.append((t, { [weak self] in
                        self?.toss(from: at, away: dir, size: fig)
                        self?.toss(from: at, away: -dir, size: fig * 0.8)
                    }))
                    if finalDone {
                        rideOutUntil = t + 1.6
                        events.append((t + 0.05, { [weak self] in self?.clear(from: start, to: end, on: s, duration: 0.6) }))
                        clearMarks.append((t + 0.05, end))
                    }
                }
            }

            // Trick in the air: flips round the middle, or a superman.
            var angle = spinBase + slope
            if let tr = trick {
                let p = min(1, max(0, (t - tr.start) / tr.length))
                let e = CGFloat(p * p * (3 - 2 * p))
                angle = spinBase + tr.from * (1 - e) + tr.turns * 2 * .pi * e - 0.12 * e
                if tr.superman { lift = CGFloat(pow(sin(.pi * p), 0.8)) }
            }
            if finalDone, !airborne, t - lastLanding > 0.1 {             // stoked
                let f = min(1, (t - lastLanding - 0.1) / 0.25)
                fist = CGFloat(f) * (1 + 0.15 * CGFloat(sin((t - lastLanding) * 18)))
            }
            let since = t - lastLanding
            let squash: CGFloat = since >= 0 && since < 0.3 ? 1 - 0.2 * CGFloat(sin(.pi * since / 0.3)) : 1
            frames.append(Frame(pos: CGPoint(x: x, y: y), angle: angle, squash: squash, lift: lift, fist: fist, spray: spray))
            t += dt
        }
        let duration = Double(frames.count - 1) * dt

        // Build it.
        let spray = Draw.spray(size: layer.bounds.size, scale: scale, speed: 110 * fig / 27, backward: dir)
        sled.place(at: frames[0].pos, facing: dir)
        Shoveler.quietly {
            sled.layer.opacity = 0
            layer.addSublayer(spray)
            layer.addSublayer(sled.layer)
        }
        Shoveler.animate(sled.layer, "opacity", from: Float(0), to: Float(1), duration: 0.5, timing: .easeOut)

        func keyframes(_ layer: CALayer, _ keyPath: String, _ values: [Any], discrete: Bool = false) {
            let a = CAKeyframeAnimation(keyPath: keyPath)
            a.values = values
            a.duration = duration
            a.calculationMode = discrete ? .discrete : .linear
            Shoveler.quietly { layer.setValue(values.last, forKeyPath: keyPath) }
            layer.add(a, forKey: keyPath)
        }
        keyframes(sled.layer, "position", frames.map { NSValue(point: $0.pos) })
        keyframes(sled.spin, "transform.rotation.z", frames.map { $0.angle })
        keyframes(sled.rig, "transform.scale.y", frames.map { $0.squash })
        keyframes(sled.rider, "position.y", frames.map { $0.lift * 3.6 })
        keyframes(sled.rider, "transform.rotation.z", frames.map { -0.3 * $0.lift })
        keyframes(sled.legs, "transform.rotation.z", frames.map { 2.3 * $0.lift })
        keyframes(sled.arm, "transform.rotation.z", frames.map { 1.9 * $0.fist + 0.4 * $0.lift })
        let back = CGPoint(x: -dir * sled.rear, y: 1)
        keyframes(spray, "emitterPosition", frames.map { NSValue(point: CGPoint(x: $0.pos.x + back.x, y: $0.pos.y + back.y)) })
        keyframes(spray, "birthRate", frames.map { $0.spray }, discrete: true)
        Shoveler.quietly { spray.birthRate = 0 }
        sled.runTread(true)

        for (time, block) in events { after(time, block) }
        // Each kicker's outline fades as soon as the packing reaches its foot,
        // so it never hangs over flattened snow.
        for (r, edge) in zip(ramps, edges) {
            let foot = r.lip - dir * r.length * 0.85
            let gone = clearMarks.first { ($0.to - foot) * dir >= 0 }?.time ?? duration
            after(gone) {
                Shoveler.animate(edge, "opacity", from: Float(1), to: Float(0), duration: 0.35, timing: .easeOut)
            }
        }
        after(duration + 0.5) { edges.forEach { $0.removeFromSuperlayer() } }
        after(max(0, duration - 0.6)) {
            Shoveler.animate(sled.layer, "opacity", from: Float(1), to: Float(0), duration: 0.6, timing: .easeIn)
        }
        after(duration) { [weak self] in
            sled.runTread(false)
            sled.layer.removeFromSuperlayer()
            self?.finishClearing()
            self?.after(1) { spray.removeFromSuperlayer() }
        }
    }
}
