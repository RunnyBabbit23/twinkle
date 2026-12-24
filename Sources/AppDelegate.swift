import AppKit
import Combine
import QuartzCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = TwinkleSettings.shared
    private var statusItem: NSStatusItem?
    private var panelHost: NSHostingView<SettingsPanel>?
    private var controllers: [OverlayWindowController] = []
    private var displaysAsleep = false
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
        // of "fill" (pile the Dock high), "santa", or "clear" / "clear:plow" etc.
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

        menu.addItem(.separator())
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

    private func rebuildWindows() {
        controllers.forEach { $0.close() }
        controllers = NSScreen.screens.map {
            OverlayWindowController(screen: $0, config: settings.lightConfig, snowAmount: settings.snowAmount)
        }
        controllers.forEach { $0.setDisplayAsleep(displaysAsleep) }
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
        if settings.santaVisits { sendSanta() }
    }

    @objc private func testCommand(_ note: Notification) {
        guard let command = note.object as? String,
              let target = controllers.first(where: { $0.hasDock }) else { return }
        let parts = command.split(separator: ":").map(String.init)
        switch parts.first {
        case "fill": target.fillPile()
        case "santa": sendSanta()
        case "clear": target.clearNow(using: parts.count > 1 ? Clearer(rawValue: parts[1]) : nil)
        default: break
        }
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
        rebuildWindows()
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
