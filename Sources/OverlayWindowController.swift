import AppKit
import QuartzCore

/// One borderless, transparent, click-through window covering a whole screen:
/// the light string under the menu bar, falling snow, Santa's flights and (on
/// the Dock's screen) the garland, tree, gifts, snowman, snow pile and
/// whoever comes to clear it.
final class OverlayWindowController: NSObject {
    let screenNumber: Int
    private let window: NSWindow
    private let screenOrigin: CGPoint
    private let scale: CGFloat
    private let topY: CGFloat
    private let scene = CALayer()
    private var lights: CALayer?
    private let clock = SceneClock()
    private let santa: SantaFlight
    private let snowfall: Snowfall
    private let decor: DockDecor
    private let pile: SnowPile
    private var config: LightConfig
    private var features = Features()
    private var displayAsleep = false
    private var occluded = false
    private var hidden = false

    init(screen: NSScreen, config: LightConfig, snowAmount: Double) {
        screenNumber = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0
        let frame = screen.frame
        screenOrigin = frame.origin
        scale = screen.backingScaleFactor
        self.config = config

        window = NSWindow(contentRect: frame, styleMask: .borderless,
                          backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar                // above the Dock, so snow can sit on it
        window.collectionBehavior = Self.behavior(hideInFullScreen: features.hideInFullScreen)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.hidesOnDeactivate = false
        window.isExcludedFromWindowsMenu = true

        // Layer-hosting view: we own the layer tree, AppKit never redraws it.
        let size = frame.size
        let view = NSView(frame: NSRect(origin: .zero, size: size))
        let host = CALayer()
        view.layer = host
        view.wantsLayer = true

        let reserved = frame.maxY - screen.visibleFrame.maxY
        let menuBar = reserved > 0 ? reserved : max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
        topY = size.height - menuBar - 3

        santa = SantaFlight(size: size, scale: scale, clock: clock)
        snowfall = Snowfall(size: size, scale: scale)
        decor = DockDecor(size: size, scale: scale, config: config, clock: clock)
        pile = SnowPile(size: size, scale: scale, clock: clock)

        // Back to front. Nothing is on screen yet, so no implicit animations.
        scene.frame = CGRect(origin: .zero, size: size)
        scene.addSublayer(santa.layer)
        scene.addSublayer(snowfall.layer)
        scene.addSublayer(decor.back)
        scene.addSublayer(pile.layer)
        scene.addSublayer(decor.front)
        host.addSublayer(scene)
        window.contentView = view

        super.init()

        pile.onCleared = { [decor] in decor.snowmanGrow() }
        buildLights()
        setSnowAmount(snowAmount)

        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged),
            name: NSWindow.didChangeOcclusionStateNotification, object: window)

        window.orderFrontRegardless()
    }

    func close() {
        NotificationCenter.default.removeObserver(self)
        setPaused(true)
        clock.cancelAll()
        window.orderOut(nil)
    }

    private static func behavior(hideInFullScreen: Bool) -> NSWindow.CollectionBehavior {
        [
            .canJoinAllSpaces,      // every Space
            hideInFullScreen ? .fullScreenNone : .fullScreenAuxiliary,   // over full-screen apps, or not
            .stationary,            // not tiled by Mission Control / Exposé
            .ignoresCycle,          // not in Cmd-` window cycling
        ]
    }

    // MARK: Settings

    func apply(config new: LightConfig) {
        guard new != config else { return }
        config = new
        buildLights()
        decor.apply(config: new)
    }

    func apply(features new: Features, clearer: Clearer) {
        pile.clearer = clearer
        guard new != features else { return }
        features = new
        window.collectionBehavior = Self.behavior(hideInFullScreen: new.hideInFullScreen)
        Shoveler.quietly { lights?.isHidden = !new.lights }
        decor.show(garland: new.garland, tree: new.tree, snowman: new.snowman)
        pile.obstacle = decor.treeObstacle
        pile.snowman = decor.snowmanObstacle
        pile.enabled = new.pile
    }

    /// Send someone out to clear the Dock now.
    func clearNow(using clearer: Clearer? = nil) {
        guard !clock.paused else { return }
        pile.clearNow(using: clearer)
    }

    /// Testing: pile the snow up to "high" at once.
    func fillPile() { pile.fillUp() }

    func setSnowAmount(_ amount: Double) {
        snowfall.setAmount(amount)
        pile.growth = amount * 2
    }

    /// The string of lights hanging just under the menu bar, edge to edge.
    private func buildLights() {
        let width = scene.bounds.width
        let swag: CGFloat = 224
        let count = Int(ceil(width / swag))
        let startX = (width - CGFloat(count) * swag) / 2        // centre the pattern
        let hooks = (0...count).map { CGPoint(x: startX + CGFloat($0) * swag, y: topY) }
        let spec = LightStrand.Spec(hooks: hooks, sag: 16, bulbsPerSwag: config.style == .fairy ? 12 : 4,
                                    bulbSize: config.style == .fairy ? 1.2 : 1)
        let strand = LightStrand(spec: spec, config: config, contentsScale: scale)
        Shoveler.quietly {
            lights?.removeFromSuperlayer()
            strand.layer.isHidden = !features.lights
            scene.insertSublayer(strand.layer, at: 0)
        }
        lights = strand.layer
    }

    // MARK: Dock and Santa

    /// Periodic update: follow the Dock and let more snow settle.
    func update(dock: DockPlacement?, dt: Double) {
        var local: DockDecor.Local?
        if let dock, dock.screenNumber == screenNumber {
            let ox = screenOrigin.x, oy = screenOrigin.y
            local = DockDecor.Local(edge: dock.edge, autoHidden: dock.autoHidden, thickness: dock.thickness,
                                    surfaceY: dock.surfaceY - oy, minX: dock.minX - ox, maxX: dock.maxX - ox,
                                    garland: dock.garland.map { ($0.lowerBound - ox)...($0.upperBound - ox) })
        }
        decor.update(dock: local)
        pile.obstacle = decor.treeObstacle
        pile.snowman = decor.snowmanObstacle
        pile.update(surface: local.map {
            SnowPile.Surface(y: $0.surfaceY, minX: $0.minX, maxX: $0.maxX,
                             entryFromLeft: dock?.entryFromLeft, thickness: $0.thickness, autoHidden: $0.autoHidden,
                             floorY: 0)
        })
        pile.tick(dt: dt)
    }

    var hasDock: Bool { decor.dock != nil }

    /// Fade out the old gifts, then fly Santa across, dropping three new ones
    /// under the tree (if this screen has the Dock).
    func sendSanta() {
        guard !santa.flying, !clock.paused else { return }
        let targets = decor.giftTargets()
        santa.fly(drops: targets, into: decor.startGifts(), makeGift: { [decor] in decor.makeGift() })
        if let x = decor.snowmanX {
            decor.snowmanCheer(after: santa.timeToReach(x) - 0.8)       // he waves as Santa goes over
        }
    }

    var snowmanFinished: Bool { decor.snowmanFinished }
    func startNewSnowman() { decor.startNewSnowman() }

    // MARK: Pausing

    /// Take everything off the screen (and freeze it) until shown again.
    func setHidden(_ hide: Bool) {
        guard hide != hidden else { return }
        hidden = hide
        if hide {
            window.orderOut(nil)
        } else {
            occluded = false        // a notification follows if it's covered after all
            window.orderFrontRegardless()
        }
        updatePaused()
    }

    func setDisplayAsleep(_ asleep: Bool) {
        displayAsleep = asleep
        updatePaused()
    }

    @objc private func occlusionChanged(_ note: Notification) {
        occluded = !window.occlusionState.contains(.visible)
        updatePaused()
    }

    private func updatePaused() {
        setPaused(displayAsleep || occluded || hidden)
    }

    /// Freezes every animation in the window.
    private func setPaused(_ pause: Bool) {
        if pause, scene.speed != 0 {
            let now = scene.convertTime(CACurrentMediaTime(), from: nil)
            scene.speed = 0
            scene.timeOffset = now
        } else if !pause, scene.speed == 0 {
            let pausedAt = scene.timeOffset
            scene.speed = 1
            scene.timeOffset = 0
            scene.beginTime = 0
            scene.beginTime = scene.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
        }
        clock.setPaused(pause)
    }
}
