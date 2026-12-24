import AppKit
import QuartzCore

/// Soft snow across the whole screen. A CAEmitterLayer simulates every flake
/// in the render server, so the app itself does nothing per frame.
final class Snowfall {
    let layer = CAEmitterLayer()

    init(size: CGSize, scale: CGFloat) {
        layer.frame = CGRect(origin: .zero, size: size)
        layer.contentsScale = scale
        layer.emitterShape = .line
        layer.emitterMode = .outline
        layer.emitterPosition = CGPoint(x: size.width / 2, y: size.height + 12)   // just above the top
        layer.emitterSize = CGSize(width: size.width * 1.2, height: 0)
        layer.renderMode = .unordered

        let perHundredPoints = size.width / 100
        layer.emitterCells = [
            // Far flakes: small, faint, slow.
            Self.cell(birth: 0.30 * perHundredPoints, velocity: 22, range: 6,
                      scale: 0.17, scaleRange: 0.06, alpha: 0.55, height: size.height),
            // Near flakes: bigger, brighter, a little quicker.
            Self.cell(birth: 0.13 * perHundredPoints, velocity: 40, range: 10,
                      scale: 0.36, scaleRange: 0.12, alpha: 0.85, height: size.height),
        ]
    }

    /// 0 = no snow, 0.5 = the original amount, 1 = heavy.
    func setAmount(_ amount: Double) {
        Shoveler.quietly { layer.birthRate = Float(max(0, amount) * 2) }
    }

    private static func cell(birth: CGFloat, velocity: CGFloat, range: CGFloat, scale: CGFloat,
                             scaleRange: CGFloat, alpha: Float, height: CGFloat) -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = flakeImage
        c.contentsScale = 2
        c.birthRate = Float(birth)
        c.lifetime = Float((height + 60) / (velocity - range))   // long enough to reach the bottom
        c.velocity = velocity
        c.velocityRange = range
        // Longitude 0 points along -y, which is straight down on macOS (y up).
        c.emissionLongitude = 0.06                               // down, with a breath of wind
        c.emissionRange = 0.28
        c.scale = scale
        c.scaleRange = scaleRange
        c.color = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: CGFloat(alpha))
        c.alphaRange = 0.2
        return c
    }

    /// A soft round flake: solid centre fading to nothing.
    static let flakeImage: CGImage? = {
        let px = 32
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: space,
                                        colors: [CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                                                 CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.8),
                                                 CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0)] as CFArray,
                                        locations: [0, 0.4, 1])
        else { return nil }
        let center = CGPoint(x: px / 2, y: px / 2)
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: CGFloat(px) / 2, options: [])
        return ctx.makeImage()
    }()
}
