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
    private let santa: SantaFlight
    private let snowfall: Snowfall
    private let decor: DockDecor
    private let pile: SnowPile
    private var config: LightConfig
    private var features = Features()
    private var displayAsleep = false
    private var occluded = false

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
        window.collectionBehavior = [
            .canJoinAllSpaces,      // every Space
            .fullScreenAuxiliary,   // over full-screen apps
            .stationary,            // not tiled by Mission Control / Exposé
            .ignoresCycle,          // not in Cmd-` window cycling
        ]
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

        santa = SantaFlight(size: size, scale: scale)
        snowfall = Snowfall(size: size, scale: scale)
        decor = DockDecor(size: size, scale: scale, config: config)
        pile = SnowPile(size: size, scale: scale)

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
        window.orderOut(nil)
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
        Shoveler.quietly { lights?.isHidden = !new.lights }
        decor.show(garland: new.garland, tree: new.tree, snowman: new.snowman)
        pile.obstacle = decor.treeObstacle
        pile.snowman = decor.snowmanObstacle
        pile.enabled = new.pile
    }

    /// Send someone out to clear the Dock now.
    func clearNow(using clearer: Clearer? = nil) {
        guard !displayAsleep else { return }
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
        guard !santa.flying, !displayAsleep else { return }
        let targets = decor.giftTargets()
        decor.clearGifts(duration: 1.2)
        santa.fly(drops: targets, into: decor.giftHostLayer, makeGift: { [decor] in decor.makeGift() },
                  landed: { [decor] in decor.keep(gift: $0) })
        if let x = decor.snowmanX {
            decor.snowmanCheer(after: santa.timeToReach(x) - 0.8)       // he waves as Santa goes over
        }
    }

    // MARK: Pausing

    func setDisplayAsleep(_ asleep: Bool) {
        displayAsleep = asleep
        updatePaused()
    }

    @objc private func occlusionChanged(_ note: Notification) {
        occluded = !window.occlusionState.contains(.visible)
        updatePaused()
    }

    private func updatePaused() {
        setPaused(displayAsleep || occluded)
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
        pile.setPaused(pause)
        santa.setPaused(pause)
    }
}
