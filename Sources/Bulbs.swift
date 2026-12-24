import AppKit
import QuartzCore

struct RGB: Equatable {
    var r: CGFloat, g: CGFloat, b: CGFloat

    init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) {
        self.r = r; self.g = g; self.b = b
    }

    func cg(_ alpha: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: alpha) }
    func mixedWithWhite(_ t: CGFloat) -> RGB { RGB(r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t) }
    func darker(_ f: CGFloat) -> RGB { RGB(r * f, g * f, b * f) }

    /// Real bulbs are never quite identical.
    func jittered() -> RGB {
        func j(_ v: CGFloat) -> CGFloat { min(1, max(0, v + .random(in: -0.04...0.04))) }
        return RGB(j(r), j(g), j(b))
    }
}

/// One bulb. `layer` sits at the point where it clips onto the wire and hangs
/// toward -y. `lit` and `glow` are what the effects animate.
struct Bulb {
    let layer: CALayer
    let lit: CALayer
    let glow: CALayer
}

enum Bulbs {
    /// Builds a bulb. Shapes are drawn in a y-down design space (vintage
    /// bulbs are ~33 units long) and scaled by `size`.
    static func make(_ style: BulbStyle, color: RGB, size: CGFloat, brightness: CGFloat,
                     contentsScale: CGFloat) -> Bulb {
        let bulb = CALayer()
        bulb.bounds = .zero
        bulb.sublayerTransform = CATransform3DMakeScale(size, -size, 1)
        let scale = contentsScale * max(1, size)

        let glass: CGPath, glassRect: CGRect, glowCenter: CGPoint, glowSize: CGFloat
        var socket: CGPath?, ridges: CGPath?, shine: CGPath?
        switch style {
        case .vintage:
            glass = vintageGlass()
            glassRect = CGRect(x: -7, y: 8, width: 14, height: 25)
            glowCenter = CGPoint(x: 0, y: 21)
            glowSize = 72
            socket = CGPath(roundedRect: CGRect(x: -4.5, y: -1.5, width: 9, height: 11.5),
                            cornerWidth: 2, cornerHeight: 2, transform: nil)
            ridges = ridgePath(at: [2.5, 5.5], halfWidth: 3.6)
            shine = CGPath(ellipseIn: CGRect(x: -4.8, y: 12, width: 2.4, height: 8.5), transform: nil)
        case .globe:
            glassRect = CGRect(x: -7.5, y: 5.5, width: 15, height: 15)
            glass = CGPath(ellipseIn: glassRect, transform: nil)
            glowCenter = CGPoint(x: glassRect.midX, y: glassRect.midY)
            glowSize = 66
            socket = CGPath(roundedRect: CGRect(x: -3.8, y: -1.5, width: 7.6, height: 8.5),
                            cornerWidth: 1.6, cornerHeight: 1.6, transform: nil)
            ridges = ridgePath(at: [2.0, 4.4], halfWidth: 3)
            shine = CGPath(ellipseIn: CGRect(x: -5.0, y: 8.6, width: 2.8, height: 4.6), transform: nil)
        case .fairy:
            glassRect = CGRect(x: -2.1, y: -0.6, width: 4.2, height: 4.2)
            glass = CGPath(ellipseIn: glassRect, transform: nil)
            glowCenter = CGPoint(x: glassRect.midX, y: glassRect.midY)
            glowSize = 30
        }

        // 1. Soft halo of light thrown around the bulb.
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.frame = CGRect(x: glowCenter.x - glowSize / 2, y: glowCenter.y - glowSize / 2,
                            width: glowSize, height: glowSize)
        let g = brightness * (style == .fairy ? 0.75 : 1)
        glow.colors = [color.cg(0.50 * g), color.cg(0.22 * g), color.cg(0.06 * g), color.cg(0)]
        glow.locations = [0, 0.28, 0.62, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.contentsScale = scale
        bulb.addSublayer(glow)

        // 2. The glass as it looks unlit, visible when the bulb dims.
        bulb.addSublayer(shape(glass, fill: color.darker(0.38).cg(), scale))

        // 3. The lit glass: hot near the filament, saturated toward the rim.
        let lit = CAGradientLayer()
        lit.type = .radial
        lit.frame = glassRect
        lit.colors = style == .fairy
            ? [color.mixedWithWhite(0.85).cg(), color.mixedWithWhite(0.35).cg(), color.cg()]
            : [color.mixedWithWhite(0.7).cg(), color.mixedWithWhite(0.25).cg(), color.cg(), color.darker(0.72).cg()]
        lit.locations = style == .fairy ? [0, 0.45, 1] : [0, 0.22, 0.6, 1]
        lit.startPoint = CGPoint(x: 0.45, y: 0.5)
        lit.endPoint = CGPoint(x: 1.1, y: 1.1)
        lit.contentsScale = scale
        let mask = CAShapeLayer()
        var toLocal = CGAffineTransform(translationX: -glassRect.minX, y: -glassRect.minY)
        mask.path = glass.copy(using: &toLocal)
        mask.frame = lit.bounds
        mask.contentsScale = scale
        lit.mask = mask
        bulb.addSublayer(lit)

        // 4. Specular highlight, socket and its ridges.
        if let shine { bulb.addSublayer(shape(shine, fill: CGColor(gray: 1, alpha: 0.5), scale)) }
        if let socket {
            let s = shape(socket, fill: CGColor(srgbRed: 0.10, green: 0.24, blue: 0.12, alpha: 1), scale)
            s.strokeColor = CGColor(srgbRed: 0.04, green: 0.10, blue: 0.05, alpha: 1)
            s.lineWidth = 0.6
            bulb.addSublayer(s)
        }
        if let ridges {
            let r = shape(ridges, fill: nil, scale)
            r.strokeColor = CGColor(srgbRed: 0.20, green: 0.36, blue: 0.21, alpha: 0.9)
            r.lineWidth = 0.7
            bulb.addSublayer(r)
        }

        return Bulb(layer: bulb, lit: lit, glow: glow)
    }

    /// C9 "strawberry" bulb: narrow neck, widest a third of the way down,
    /// tapering to a rounded point.
    private static func vintageGlass() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -4, y: 8))
        p.addCurve(to: CGPoint(x: -7, y: 17), control1: CGPoint(x: -4.6, y: 11), control2: CGPoint(x: -7, y: 13.5))
        p.addCurve(to: CGPoint(x: 0, y: 33), control1: CGPoint(x: -7, y: 23), control2: CGPoint(x: -2.6, y: 30))
        p.addCurve(to: CGPoint(x: 7, y: 17), control1: CGPoint(x: 2.6, y: 30), control2: CGPoint(x: 7, y: 23))
        p.addCurve(to: CGPoint(x: 4, y: 8), control1: CGPoint(x: 7, y: 13.5), control2: CGPoint(x: 4.6, y: 11))
        p.closeSubpath()
        return p
    }

    private static func ridgePath(at ys: [CGFloat], halfWidth: CGFloat) -> CGPath {
        let p = CGMutablePath()
        for y in ys {
            p.move(to: CGPoint(x: -halfWidth, y: y))
            p.addLine(to: CGPoint(x: halfWidth, y: y))
        }
        return p
    }

    private static func shape(_ path: CGPath, fill: CGColor?, _ scale: CGFloat) -> CAShapeLayer {
        let s = CAShapeLayer()
        s.path = path
        s.fillColor = fill
        s.contentsScale = scale
        return s
    }
}

/// The four lighting effects. All of them change brightness slowly (no step
/// shorter than ~1.5 s), so nothing ever flashes.
enum Effects {
    static func apply(_ effect: LightEffect, to bulb: Bulb, distance: CGFloat, index: Int, brightness: CGFloat) {
        let top = Float(0.35 + 0.65 * brightness)
        bulb.lit.opacity = top
        bulb.glow.opacity = 1

        switch effect {
        case .steady:
            return

        case .twinkle:
            // Rest at full, then once per cycle ease into a slow dip and back.
            let period = Double.random(in: 3.5...8.0)
            let dip = min(Double.random(in: 1.6...3.2) / period, 0.8)
            let start = Double.random(in: 0...(1 - dip))
            let phase = Double.random(in: 0..<period)
            let depth = Float.random(in: 0...1)
            bulb.lit.add(twinkle(top: top, low: top * (0.82 - 0.30 * depth), period: period,
                                 start: start, dip: dip, phase: phase), forKey: "effect")
            bulb.glow.add(twinkle(top: 1, low: 0.60 - 0.40 * depth, period: period,
                                  start: start, dip: dip, phase: phase), forKey: "effect")

        case .wave:
            // A soft swell of light travelling along the string.
            let period = 4.0
            let along = Double((distance / 320).truncatingRemainder(dividingBy: 1))
            let offset = period * (1 - along)
            bulb.lit.add(cycle(top: top, low: top * 0.45, period: period, offset: offset), forKey: "effect")
            bulb.glow.add(cycle(top: 1, low: 0.2, period: period, offset: offset), forKey: "effect")

        case .fade:
            // Alternate bulbs slowly cross-fade with each other.
            let period = 7.0
            let offset = index % 2 == 0 ? 0 : period / 2
            bulb.lit.add(cycle(top: top, low: top * 0.3, period: period, offset: offset), forKey: "effect")
            bulb.glow.add(cycle(top: 1, low: 0.1, period: period, offset: offset), forKey: "effect")
        }
    }

    private static func twinkle(top: Float, low: Float, period: Double, start: Double,
                                dip: Double, phase: Double) -> CAKeyframeAnimation {
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        let flat = CAMediaTimingFunction(name: .linear)
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [top, top, low, top, top]
        a.keyTimes = [0, start, start + dip / 2, start + dip, 1].map { NSNumber(value: $0) }
        a.timingFunctions = [flat, ease, ease, flat]
        return looping(a, period: period, offset: phase)
    }

    /// Smooth cosine from `top` down to `low` and back.
    private static func cycle(top: Float, low: Float, period: Double, offset: Double) -> CAKeyframeAnimation {
        let steps = 16
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = (0...steps).map { i -> Float in
            let phase = Float(i) / Float(steps)
            return top - (top - low) * (0.5 - 0.5 * cos(2 * .pi * phase))
        }
        a.calculationMode = .linear
        return looping(a, period: period, offset: offset)
    }

    private static func looping(_ a: CAKeyframeAnimation, period: Double, offset: Double) -> CAKeyframeAnimation {
        a.duration = period
        a.repeatCount = .infinity
        a.timeOffset = offset
        a.isRemovedOnCompletion = false
        // Slow fades look identical at 30 fps; don't ask for 120 Hz.
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 30)
        return a
    }
}
