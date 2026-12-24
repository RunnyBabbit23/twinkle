import AppKit
import Combine
import QuartzCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private let settings = TwinkleSettings.shared
    private var statusItem: NSStatusItem?
    private var panelHost: NSHostingView<SettingsPanel>?
    private var controllers: [OverlayWindowController] = []
    private var displaysAsleep = false
    private var hiddenUntil: Date?
    private var hideItem: NSMenuItem?
    private var screenLayout: [ScreenShape] = []
    private var timers: [Timer] = []
    private var subscriptions = Set<AnyCancellable>()
    private var lastSettle = CACurrentMediaTime()

    /// How often the snow pile grows and the Dock is re-measured.
    private let settleInterval: TimeInterval = 4
    /// How often Santa comes by on his own.
    private let santaInterval: TimeInterval = 5 * 60

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpStatusItem()
        rebuildWindows()
        observeSettings()

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(displaysDidSleep),
            name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(displaysDidWake),
            name: NSWorkspace.screensDidWakeNotification, object: nil)

        // Test hook (no UI needed): post "com.chuck.twinkle.test" with an object
        // of "fill" (pile the Dock high), "santa", "clear" / "clear:plow" etc.,
        // "snowman" (start a new one), "hide" / "show", or "pause" / "resume"
        // (as if the display slept).
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(testCommand), name: Notification.Name("com.chuck.twinkle.test"), object: nil)

        schedule(every: settleInterval, tolerance: 1, #selector(settle))
        schedule(every: santaInterval, tolerance: 5, #selector(santaComesBy))
    }

    private func schedule(every interval: TimeInterval, tolerance: TimeInterval, _ selector: Selector) {
        let timer = Timer(timeInterval: interval, target: self, selector: selector, userInfo: nil, repeats: true)
        timer.tolerance = tolerance
        RunLoop.main.add(timer, forMode: .common)       // keeps running while the menu is open
        timers.append(timer)
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Twinkle")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Twinkle"
        }

        let menu = NSMenu()
        menu.delegate = self

        let host = NSHostingView(rootView: SettingsPanel(settings: settings))
        host.frame.size = host.fittingSize
        let panel = NSMenuItem()
        panel.view = host
        menu.addItem(panel)
        panelHost = host

        menu.addItem(.separator())
        let santa = NSMenuItem(title: "Send Santa", action: #selector(sendSanta), keyEquivalent: "")
        santa.target = self
        santa.image = NSImage(systemSymbolName: "gift", accessibilityDescription: nil)
        menu.addItem(santa)
        let clear = NSMenuItem(title: "Clear the Dock", action: #selector(clearDock), keyEquivalent: "")
        clear.target = self
        clear.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: nil)
        menu.addItem(clear)
        let snowman = NSMenuItem(title: "Build a New Snowman", action: #selector(newSnowman), keyEquivalent: "")
        snowman.target = self
        snowman.image = NSImage(systemSymbolName: "figure.wave", accessibilityDescription: nil)
        menu.addItem(snowman)

        menu.addItem(.separator())
        let hide = NSMenuItem(title: "", action: #selector(toggleHidden), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        hideItem = hide
        updateHideItem()
        let quit = NSMenuItem(title: "Quit Twinkle",
                              action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        settings.refreshSystemState()
        if let host = panelHost { host.frame.size = host.fittingSize }
    }

    /// Nothing to send out while everything is hidden, and only a finished snowman makes way for another.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(sendSanta): return hiddenUntil == nil
        case #selector(clearDock): return hiddenUntil == nil && settings.snowPile
        case #selector(newSnowman): return hiddenUntil == nil && controllers.contains { $0.snowmanFinished }
        default: return true
        }
    }

    // MARK: Hiding

    @objc private func toggleHidden() {
        setHidden(until: hiddenUntil == nil ? Date().addingTimeInterval(60 * 60) : nil)
    }

    private func setHidden(until date: Date?) {
        hiddenUntil = date
        controllers.forEach { $0.setHidden(date != nil) }
        updateHideItem()
        if date == nil { settle() }         // catch up with the Dock
    }

    private func updateHideItem() {
        let hidden = hiddenUntil != nil
        hideItem?.title = hidden ? "Show Twinkle Now" : "Hide for an Hour"
        hideItem?.image = NSImage(systemSymbolName: hidden ? "eye" : "eye.slash", accessibilityDescription: nil)
        statusItem?.button?.appearsDisabled = hidden
        statusItem?.button?.toolTip = hiddenUntil.map {
            "Twinkle is hidden until \($0.formatted(date: .omitted, time: .shortened))"
        } ?? "Twinkle"
    }

    // MARK: Settings

    private func observeSettings() {
        // GCD's main queue (unlike RunLoop.main) is serviced while the menu is
        // tracking, so changes show up live as you drag the sliders.
        Publishers.CombineLatest4(settings.$bulbStyle, settings.$theme, settings.$effect, settings.$brightness)
            .map { LightConfig(style: $0, theme: $1, effect: $2, brightness: CGFloat($3)) }
            .removeDuplicates()
            .debounce(for: .milliseconds(120), scheduler: DispatchQueue.main)
            .sink { [weak self] config in self?.controllers.forEach { $0.apply(config: config) } }
            .store(in: &subscriptions)

        settings.$snowAmount
            .removeDuplicates()
            .debounce(for: .milliseconds(80), scheduler: DispatchQueue.main)
            .sink { [weak self] amount in self?.controllers.forEach { $0.setSnowAmount(amount) } }
            .store(in: &subscriptions)

        // Show/hide toggles and who clears the Dock.
        settings.objectWillChange
            .debounce(for: .milliseconds(30), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.applyFeatures() }
            .store(in: &subscriptions)

        // The panel can grow (e.g. a login-item note); keep the menu item sized to it.
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                if let host = self?.panelHost { host.frame.size = host.fittingSize }
            }
            .store(in: &subscriptions)
    }

    // MARK: Windows

    /// What the overlay windows depend on. The Dock isn't part of it: that's followed separately.
    private struct ScreenShape: Equatable {
        var number: Int?
        var frame: CGRect
        var scale: CGFloat
        var menuBarBottom: CGFloat

        static var current: [ScreenShape] {
            NSScreen.screens.map {
                ScreenShape(number: ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue,
                            frame: $0.frame, scale: $0.backingScaleFactor, menuBarBottom: $0.visibleFrame.maxY)
            }
        }
    }

    private func rebuildWindows() {
        screenLayout = ScreenShape.current
        controllers.forEach { $0.close() }
        controllers = NSScreen.screens.map {
            OverlayWindowController(screen: $0, config: settings.lightConfig, snowAmount: settings.snowAmount)
        }
        controllers.forEach { $0.setDisplayAsleep(displaysAsleep); $0.setHidden(hiddenUntil != nil) }
        applyFeatures()
        let dock = DockLocator.locate()
        controllers.forEach { $0.update(dock: dock, dt: 0) }
        lastSettle = CACurrentMediaTime()
    }

    /// Every few seconds: find the Dock (it may have moved, resized or
    /// started hiding) and let a little more snow settle on it.
    @objc private func settle() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastSettle, settleInterval * 2)
        lastSettle = now
        if let until = hiddenUntil {
            if until <= Date() { setHidden(until: nil) }
            return
        }
        guard !displaysAsleep else { return }
        let dock = DockLocator.locate()
        controllers.forEach { $0.update(dock: dock, dt: dt) }
    }

    private func applyFeatures() {
        let features = settings.features, clearer = settings.clearer
        controllers.forEach { $0.apply(features: features, clearer: clearer) }
    }

    /// The five-minute visit, if Santa visits are switched on.
    @objc private func santaComesBy() {
        if settings.santaVisits, hiddenUntil == nil { sendSanta() }
    }

    @objc private func testCommand(_ note: Notification) {
        guard let command = note.object as? String,
              let target = controllers.first(where: { $0.hasDock }) else { return }
        let parts = command.split(separator: ":").map(String.init)
        switch parts.first {
        case "fill": target.fillPile()
        case "santa": sendSanta()
        case "clear": target.clearNow(using: parts.count > 1 ? Clearer(rawValue: parts[1]) : nil)
        case "snowman": newSnowman()
        case "hide": setHidden(until: Date().addingTimeInterval(parts.count > 1 ? Double(parts[1]) ?? 3600 : 3600))
        case "show": setHidden(until: nil)
        case "pause": controllers.forEach { $0.setDisplayAsleep(true) }
        case "resume": controllers.forEach { $0.setDisplayAsleep(displaysAsleep) }
        default: break
        }
    }

    @objc private func newSnowman() {
        controllers.first { $0.snowmanFinished }?.startNewSnowman()
    }

    @objc private func clearDock() {
        (controllers.first { $0.hasDock })?.clearNow()
    }

    /// Santa flies over the Dock's screen (or the main one) and leaves gifts.
    @objc private func sendSanta() {
        guard !displaysAsleep else { return }
        (controllers.first { $0.hasDock } ?? controllers.first)?.sendSanta()
    }

    @objc private func screensChanged(_ note: Notification) {
        // This also fires when only the Dock changed; starting over then would
        // wipe the snow, the gifts and anyone out clearing.
        if ScreenShape.current == screenLayout { settle() } else { rebuildWindows() }
    }

    // MARK: Display sleep

    @objc private func displaysDidSleep(_ note: Notification) {
        displaysAsleep = true
        controllers.forEach { $0.setDisplayAsleep(true) }
    }

    @objc private func displaysDidWake(_ note: Notification) {
        displaysAsleep = false
        controllers.forEach { $0.setDisplayAsleep(false) }
    }
}
