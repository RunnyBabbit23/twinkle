import AppKit
import QuartzCore

/// A tiny bundled-up person with a shovel, built from shape layers.
/// Drawn in a 16-unit-tall design space (y up, facing +x, feet at the origin)
/// and scaled to `height`. Every motion is a Core Animation animation.
final class Shoveler {
    let layer = CALayer()
    let height: CGFloat
    private let unit: CGFloat
    private(set) var x: CGFloat = 0
    private(set) var facing: CGFloat = 1

    private let upper = CALayer()
    private let backLeg = CALayer()
    private let frontLeg = CALayer()
    private let tool = CALayer()
    private let load = CAShapeLayer()

    /// How far ahead of the feet the blade reaches, in points.
    var reach: CGFloat { 9 * unit }

    private static let coat = CGColor(srgbRed: 0.17, green: 0.43, blue: 0.80, alpha: 1)
    private static let red = CGColor(srgbRed: 0.86, green: 0.15, blue: 0.15, alpha: 1)
    private static let white = CGColor(srgbRed: 0.97, green: 0.98, blue: 1, alpha: 1)

    init(height: CGFloat, contentsScale: CGFloat) {
        self.height = height
        unit = height / 16
        let scale = contentsScale * max(1, unit)      // keep shapes crisp after scaling up

        layer.bounds = .zero
        upper.bounds = .zero
        tool.bounds = .zero
        tool.position = CGPoint(x: 0.6, y: 10.4)        // shoulder

        // Legs pivot at the hip.
        for (leg, hipX, shade) in [(backLeg, -0.9 as CGFloat, 0.75 as CGFloat), (frontLeg, 0.9, 1)] {
            leg.bounds = CGRect(x: 0, y: 0, width: 3, height: 6.2)
            leg.anchorPoint = CGPoint(x: 0.5, y: 1)
            leg.position = CGPoint(x: hipX, y: 6.2)
            leg.addSublayer(Self.shape(CGPath(rect: CGRect(x: 0.4, y: 1.2, width: 2.2, height: 5), transform: nil),
                                       CGColor(srgbRed: 0.16 * shade, green: 0.18 * shade, blue: 0.30 * shade, alpha: 1), scale))
            leg.addSublayer(Self.shape(Self.round(CGRect(x: 0.2, y: 0, width: 3.1, height: 1.7), 0.7),
                                       CGColor(srgbRed: 0.30 * shade, green: 0.18 * shade, blue: 0.10 * shade, alpha: 1), scale))
        }

        // Body, scarf, head, hat.
        upper.addSublayer(Self.shape(CGPath(rect: CGRect(x: -2.9, y: 7.8, width: 1.3, height: 2.9), transform: nil), Self.red, scale))
        upper.addSublayer(Self.shape(Self.round(CGRect(x: -3.2, y: 5.4, width: 6.4, height: 6.0), 2.2), Self.coat, scale))
        upper.addSublayer(Self.shape(Self.round(CGRect(x: -3.0, y: 10.3, width: 6.0, height: 1.6), 0.7), Self.red, scale))
        upper.addSublayer(Self.shape(CGPath(ellipseIn: CGRect(x: -2.0, y: 11.0, width: 4.8, height: 4.8), transform: nil),
                                     CGColor(srgbRed: 0.99, green: 0.84, blue: 0.70, alpha: 1), scale))
        upper.addSublayer(Self.shape(CGPath(ellipseIn: CGRect(x: 2.2, y: 12.6, width: 1.0, height: 1.0), transform: nil),
                                     CGColor(srgbRed: 0.96, green: 0.58, blue: 0.52, alpha: 1), scale))
        upper.addSublayer(Self.shape(CGPath(ellipseIn: CGRect(x: 1.3, y: 13.6, width: 0.7, height: 0.7), transform: nil),
                                     CGColor(gray: 0.1, alpha: 1), scale))
        upper.addSublayer(Self.shape(Self.round(CGRect(x: -2.3, y: 14.3, width: 5.2, height: 2.8), 1.4), Self.red, scale))
        upper.addSublayer(Self.shape(Self.round(CGRect(x: -2.5, y: 13.9, width: 5.6, height: 1.2), 0.5), Self.white, scale))
        upper.addSublayer(Self.shape(CGPath(ellipseIn: CGRect(x: -0.6, y: 16.6, width: 2.0, height: 2.0), transform: nil),
                                     Self.white, scale))

        // Arm and shovel, relative to the shoulder.
        let arm = CGMutablePath()
        arm.move(to: .zero)
        arm.addLine(to: CGPoint(x: 2.6, y: -2.6))
        let armLayer = Self.shape(arm, nil, scale)
        armLayer.strokeColor = Self.coat
        armLayer.lineWidth = 1.8
        armLayer.lineCap = .round

        let handle = CGMutablePath()
        handle.move(to: CGPoint(x: 0.8, y: -0.4))
        handle.addLine(to: CGPoint(x: 8.6, y: -9.2))
        let handleLayer = Self.shape(handle, nil, scale)
        handleLayer.strokeColor = CGColor(srgbRed: 0.55, green: 0.36, blue: 0.20, alpha: 1)
        handleLayer.lineWidth = 0.8
        handleLayer.lineCap = .round

        let blade = Self.shape(Self.round(CGRect(x: 7.2, y: -10.2, width: 3.6, height: 1.5), 0.4),
                               CGColor(srgbRed: 0.66, green: 0.69, blue: 0.74, alpha: 1), scale)
        load.path = CGPath(ellipseIn: CGRect(x: 7.3, y: -9.3, width: 3.4, height: 2.4), transform: nil)
        load.fillColor = Self.white
        load.contentsScale = scale
        load.opacity = 0

        tool.addSublayer(handleLayer)
        tool.addSublayer(blade)
        tool.addSublayer(load)
        tool.addSublayer(armLayer)
        tool.addSublayer(Self.shape(CGPath(ellipseIn: CGRect(x: 1.8, y: -3.5, width: 1.7, height: 1.7), transform: nil),
                                    Self.red, scale))
        upper.addSublayer(tool)

        layer.addSublayer(backLeg)
        layer.addSublayer(upper)
        layer.addSublayer(frontLeg)
    }

    // MARK: Moves

    func place(x: CGFloat, y: CGFloat, facing dir: CGFloat) {
        Self.quietly {
            self.x = x
            layer.position = CGPoint(x: x, y: y)
            face(dir)
        }
    }

    func face(_ dir: CGFloat) {
        facing = dir
        Self.quietly { layer.setAffineTransform(CGAffineTransform(scaleX: dir * unit, y: unit)) }
    }

    func walk(to newX: CGFloat, duration: Double) {
        let from = layer.position
        let to = CGPoint(x: newX, y: from.y)
        x = newX
        Self.animate(layer, "position", from: NSValue(point: from), to: NSValue(point: to),
                     duration: duration, timing: .linear)
        startLegs()
    }

    func startLegs() {
        let step = 0.22
        for (leg, sign) in [(frontLeg, 1.0), (backLeg, -1.0)] {
            let swing = CABasicAnimation(keyPath: "transform.rotation.z")
            swing.fromValue = 0.5 * sign
            swing.toValue = -0.5 * sign
            swing.duration = step
            swing.autoreverses = true
            swing.repeatCount = .infinity
            swing.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            leg.add(swing, forKey: "walk")
        }
        let bob = CABasicAnimation(keyPath: "position.y")
        bob.fromValue = 0
        bob.toValue = 0.5
        bob.duration = step
        bob.autoreverses = true
        bob.repeatCount = .infinity
        upper.add(bob, forKey: "walk")
    }

    func stopLegs() {
        [frontLeg, backLeg, upper].forEach { $0.removeAnimation(forKey: "walk") }
    }

    /// Push the blade down into the snow.
    func scoop(duration: Double) {
        rotateTool(to: -0.2, duration: duration)
    }

    /// Heave the load up and over the shoulder.
    func lift(duration: Double) {
        rotateTool(to: 1.8, duration: duration)
        let carry = CAKeyframeAnimation(keyPath: "opacity")
        carry.values = [1, 1, 0]
        carry.keyTimes = [0, 0.7, 0.85]
        carry.duration = duration
        load.add(carry, forKey: "carry")
    }

    func rest(duration: Double) {
        rotateTool(to: 0, duration: duration)
    }

    func fade(to opacity: Float, duration: Double) {
        Self.animate(layer, "opacity", from: layer.presentation()?.opacity ?? layer.opacity,
                     to: opacity, duration: duration, timing: .easeInEaseOut)
    }

    /// Where the snow leaves the shovel at the top of the swing, in superlayer coordinates.
    var throwPoint: CGPoint {
        CGPoint(x: x - facing * 1.5 * unit, y: layer.position.y + 17 * unit)
    }

    // MARK: Helpers

    private func rotateTool(to angle: CGFloat, duration: Double) {
        let from = tool.presentation()?.value(forKeyPath: "transform.rotation.z") ?? 0
        Self.animate(tool, "transform.rotation.z", from: from, to: angle,
                     duration: duration, timing: .easeInEaseOut)
    }

    static func animate(_ layer: CALayer, _ keyPath: String, from: Any?, to: Any,
                        duration: Double, timing: CAMediaTimingFunctionName) {
        quietly { layer.setValue(to, forKeyPath: keyPath) }
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: timing)
        layer.add(a, forKey: keyPath)
    }

    static func quietly(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    private static func shape(_ path: CGPath, _ fill: CGColor?, _ scale: CGFloat) -> CAShapeLayer {
        let s = CAShapeLayer()
        s.path = path
        s.fillColor = fill
        s.contentsScale = scale
        return s
    }

    private static func round(_ rect: CGRect, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }
}
