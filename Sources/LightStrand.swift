import AppKit
import QuartzCore

/// A string of lights hung between hooks, sagging in swags. Used for the
/// string under the menu bar, the garland on the Dock and the tree's lights.
/// Every bulb animation runs in the render server; nothing redraws on a timer.
final class LightStrand {
    struct Spec {
        /// Hook points in the parent layer's coordinates (y up).
        var hooks: [CGPoint]
        /// How far each swag droops below the line between its hooks.
        var sag: CGFloat
        var bulbsPerSwag: Int
        var bulbSize: CGFloat = 1
        var wireWidth: CGFloat = 2.4
        var clips = true
        /// Where in the theme's colour order to start.
        var colorOffset = 0
        /// Random sway of each bulb, in radians.
        var sway: CGFloat = 0.13
    }

    let layer = CALayer()

    /// `spec.hooks` are in the parent's coordinates; the strand sizes its own
    /// frame to fit the swags and bulbs, so the rasterized wire stays small.
    init(spec original: Spec, config: LightConfig, contentsScale: CGFloat) {
        layer.contentsScale = contentsScale
        guard original.hooks.count >= 2 else { return }

        let xs = original.hooks.map(\.x), ys = original.hooks.map(\.y)
        let below = original.sag + 75 * original.bulbSize + 12
        let frame = CGRect(x: xs.min()! - 40, y: ys.min()! - below,
                           width: xs.max()! - xs.min()! + 80, height: ys.max()! - ys.min()! + below + 20)
        layer.frame = frame
        var spec = original
        spec.hooks = original.hooks.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }

        Shoveler.quietly {
            layer.addSublayer(makeWire(spec, style: config.style, scale: contentsScale))

            let palette = config.theme.colors
            var index = spec.colorOffset
            var travelled: CGFloat = 0
            for (a, b) in zip(spec.hooks, spec.hooks.dropFirst()) {
                let n = max(1, spec.bulbsPerSwag)
                for k in 0..<n {
                    let u = (CGFloat(k) + 0.5) / CGFloat(n)
                    // Same curve as the wire: straight line between hooks minus a parabola.
                    let x = a.x + (b.x - a.x) * u
                    let y = a.y + (b.y - a.y) * u - spec.sag * 4 * u * (1 - u)
                    let slope = ((b.y - a.y) - spec.sag * 4 * (1 - 2 * u)) / max(abs(b.x - a.x), 1)

                    let bulb = Bulbs.make(config.style, color: palette[index % palette.count].jittered(),
                                          size: spec.bulbSize, brightness: config.brightness,
                                          contentsScale: contentsScale)
                    bulb.layer.position = CGPoint(x: x, y: y)
                    if config.style != .fairy {
                        // Bulbs hang mostly by gravity, nudged a little by the wire.
                        let tilt = atan(slope) * 0.4 + CGFloat.random(in: -spec.sway...spec.sway)
                        bulb.layer.setAffineTransform(CGAffineTransform(rotationAngle: tilt))
                    }
                    Effects.apply(config.effect, to: bulb, distance: travelled + abs(x - a.x),
                                  index: index, brightness: config.brightness)
                    layer.addSublayer(bulb.layer)
                    index += 1
                }
                travelled += abs(b.x - a.x)
            }
        }
    }

    private func makeWire(_ spec: Spec, style: BulbStyle, scale: CGFloat) -> CALayer {
        let path = CGMutablePath()
        path.move(to: spec.hooks[0])
        for (a, b) in zip(spec.hooks, spec.hooks.dropFirst()) {
            // A quadratic with its control point 2×sag below the midpoint
            // droops by exactly `sag`, matching where the bulbs are placed.
            path.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - 2 * spec.sag))
        }

        let container = CALayer()
        container.frame = layer.bounds
        container.contentsScale = scale
        // The wire never changes: rasterize once and let the GPU reuse it.
        container.shouldRasterize = true
        container.rasterizationScale = scale

        let fairy = style == .fairy
        let width = spec.wireWidth * (fairy ? 0.4 : 1)

        let wire = shape(path, scale)
        wire.fillColor = nil
        wire.strokeColor = fairy ? CGColor(srgbRed: 0.62, green: 0.48, blue: 0.34, alpha: 0.9)
                                 : CGColor(srgbRed: 0.06, green: 0.15, blue: 0.07, alpha: 1)
        wire.lineWidth = width
        wire.lineCap = .round
        wire.shadowColor = .black
        wire.shadowOpacity = 0.4
        wire.shadowRadius = 1.2
        wire.shadowOffset = .zero
        container.addSublayer(wire)

        if !fairy {
            // A dashed lighter strand on top reads as two twisted wires.
            let strand = shape(path, scale)
            strand.fillColor = nil
            strand.strokeColor = CGColor(srgbRed: 0.22, green: 0.38, blue: 0.22, alpha: 0.85)
            strand.lineWidth = width * 0.38
            strand.lineDashPattern = [NSNumber(value: Double(width)), NSNumber(value: Double(width * 1.25))]
            strand.setAffineTransform(CGAffineTransform(translationX: 0, y: width * 0.2))
            container.addSublayer(strand)
        }

        if spec.clips {
            // Little clips where the string is tacked up.
            let k = spec.wireWidth / 2.4
            for hook in spec.hooks {
                let clip = shape(CGPath(roundedRect: CGRect(x: hook.x - 2.5 * k, y: hook.y - 4 * k,
                                                            width: 5 * k, height: 8 * k),
                                        cornerWidth: 1.5 * k, cornerHeight: 1.5 * k, transform: nil), scale)
                clip.fillColor = CGColor(srgbRed: 0.14, green: 0.14, blue: 0.15, alpha: 1)
                container.addSublayer(clip)
            }
        }
        return container
    }

    private func shape(_ path: CGPath, _ scale: CGFloat) -> CAShapeLayer {
        let s = CAShapeLayer()
        s.path = path
        s.contentsScale = scale
        return s
    }
}
