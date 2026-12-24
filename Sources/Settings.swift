import AppKit
import ApplicationServices
import Combine
import ServiceManagement

enum BulbStyle: String, CaseIterable, Identifiable {
    case vintage, globe, fairy
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum LightEffect: String, CaseIterable, Identifiable {
    case steady, twinkle, wave, fade
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum ColorTheme: String, CaseIterable, Identifiable {
    case classic, warmWhite, candyCane, icyBlue, pastel, goldSilver
    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .warmWhite: return "Warm White"
        case .candyCane: return "Candy Cane"
        case .icyBlue: return "Icy Blue"
        case .pastel: return "Pastel"
        case .goldSilver: return "Gold & Silver"
        }
    }

    /// The repeating order of bulbs on the string.
    var colors: [RGB] {
        switch self {
        case .classic:
            return [RGB(0.96, 0.12, 0.10), RGB(0.10, 0.78, 0.28), RGB(1.00, 0.80, 0.18),
                    RGB(0.14, 0.38, 1.00), RGB(1.00, 0.48, 0.06)]
        case .warmWhite:
            return [RGB(1.00, 0.86, 0.62), RGB(1.00, 0.79, 0.50), RGB(1.00, 0.91, 0.74)]
        case .candyCane:
            return [RGB(0.95, 0.10, 0.14), RGB(0.98, 0.96, 0.93)]
        case .icyBlue:
            return [RGB(0.55, 0.80, 1.00), RGB(0.88, 0.95, 1.00), RGB(0.30, 0.52, 1.00), RGB(0.70, 0.72, 1.00)]
        case .pastel:
            return [RGB(1.00, 0.60, 0.76), RGB(0.58, 0.98, 0.78), RGB(0.76, 0.66, 1.00),
                    RGB(1.00, 0.78, 0.55), RGB(0.60, 0.85, 1.00)]
        case .goldSilver:
            return [RGB(1.00, 0.78, 0.28), RGB(0.86, 0.89, 0.96)]
        }
    }
}

/// Who comes to clear the snow off the Dock.
enum Clearer: String, CaseIterable, Identifiable {
    case shovel, plow, snowmobile, surprise
    var id: String { rawValue }
    var title: String {
        switch self {
        case .shovel: return "Shovel"
        case .plow: return "Plow"
        case .snowmobile: return "Snowmobile"
        case .surprise: return "Surprise me"
        }
    }
    /// The one to send this time ("surprise" picks one at random).
    var resolved: Clearer {
        self == .surprise ? [.shovel, .plow, .snowmobile].randomElement()! : self
    }
}

/// Which decorations are switched on.
struct Features: Equatable {
    var lights = true
    var garland = true
    var tree = true
    var santa = true
    var pile = true
    var snowman = true
    var hideInFullScreen = true
}

/// Everything the lights need to draw themselves.
struct LightConfig: Equatable {
    var style: BulbStyle
    var theme: ColorTheme
    var effect: LightEffect
    var brightness: CGFloat
}

/// The user's choices, saved in UserDefaults so they survive a restart.
final class TwinkleSettings: ObservableObject {
    static let shared = TwinkleSettings()
    private let defaults = UserDefaults.standard

    @Published var bulbStyle: BulbStyle { didSet { defaults.set(bulbStyle.rawValue, forKey: Key.style) } }
    @Published var theme: ColorTheme { didSet { defaults.set(theme.rawValue, forKey: Key.theme) } }
    @Published var effect: LightEffect { didSet { defaults.set(effect.rawValue, forKey: Key.effect) } }
    /// 0.2 (dim) ... 1 (full).
    @Published var brightness: Double { didSet { defaults.set(brightness, forKey: Key.brightness) } }
    /// 0 (no snow) ... 1 (heavy). 0.5 is the original amount.
    @Published var snowAmount: Double { didSet { defaults.set(snowAmount, forKey: Key.snow) } }

    @Published var clearer: Clearer { didSet { defaults.set(clearer.rawValue, forKey: Key.clearer) } }
    @Published var showLights: Bool { didSet { defaults.set(showLights, forKey: Key.lights) } }
    @Published var showGarland: Bool { didSet { defaults.set(showGarland, forKey: Key.garland) } }
    @Published var showTree: Bool { didSet { defaults.set(showTree, forKey: Key.tree) } }
    @Published var santaVisits: Bool { didSet { defaults.set(santaVisits, forKey: Key.santa) } }
    @Published var snowPile: Bool { didSet { defaults.set(snowPile, forKey: Key.pile) } }
    @Published var showSnowman: Bool { didSet { defaults.set(showSnowman, forKey: Key.snowman) } }

    /// Stay out of the way of full-screen apps.
    @Published var hideInFullScreen: Bool { didSet { defaults.set(hideInFullScreen, forKey: Key.fullScreen) } }

    @Published var openAtLogin: Bool {
        didSet {
            guard !revertingLogin, openAtLogin != oldValue else { return }
            applyOpenAtLogin(oldValue: oldValue)
        }
    }
    @Published private(set) var loginNote: String?
    @Published private(set) var dockAccess = AXIsProcessTrusted()

    private var revertingLogin = false

    private enum Key {
        static let style = "bulbStyle", theme = "colorTheme", effect = "lightEffect"
        static let brightness = "brightness", snow = "snowAmount", login = "openAtLogin"
        static let clearer = "clearer", lights = "showLights", garland = "showGarland", tree = "showTree"
        static let santa = "santaVisits", pile = "snowPile", snowman = "showSnowman"
        static let fullScreen = "hideInFullScreen"
    }

    private init() {
        bulbStyle = BulbStyle(rawValue: defaults.string(forKey: Key.style) ?? "") ?? .vintage
        theme = ColorTheme(rawValue: defaults.string(forKey: Key.theme) ?? "") ?? .classic
        effect = LightEffect(rawValue: defaults.string(forKey: Key.effect) ?? "") ?? .twinkle
        brightness = defaults.object(forKey: Key.brightness) as? Double ?? 1
        snowAmount = defaults.object(forKey: Key.snow) as? Double ?? 0.5
        clearer = Clearer(rawValue: defaults.string(forKey: Key.clearer) ?? "") ?? .surprise
        showLights = defaults.object(forKey: Key.lights) as? Bool ?? true
        showGarland = defaults.object(forKey: Key.garland) as? Bool ?? true
        showTree = defaults.object(forKey: Key.tree) as? Bool ?? true
        santaVisits = defaults.object(forKey: Key.santa) as? Bool ?? true
        snowPile = defaults.object(forKey: Key.pile) as? Bool ?? true
        showSnowman = defaults.object(forKey: Key.snowman) as? Bool ?? true
        hideInFullScreen = defaults.object(forKey: Key.fullScreen) as? Bool ?? true
        // The system is the source of truth for login items (you can remove
        // Twinkle in System Settings); mirror it into our defaults.
        openAtLogin = [.enabled, .requiresApproval].contains(SMAppService.mainApp.status)
        defaults.set(openAtLogin, forKey: Key.login)
        updateLoginNote()
    }

    var lightConfig: LightConfig {
        LightConfig(style: bulbStyle, theme: theme, effect: effect, brightness: CGFloat(brightness))
    }

    var features: Features {
        Features(lights: showLights, garland: showGarland, tree: showTree,
                 santa: santaVisits, pile: snowPile, snowman: showSnowman,
                 hideInFullScreen: hideInFullScreen)
    }

    /// Re-read things the user can change outside Twinkle.
    func refreshSystemState() {
        dockAccess = AXIsProcessTrusted()
        let enabled = [.enabled, .requiresApproval].contains(SMAppService.mainApp.status)
        if enabled != openAtLogin {
            revertingLogin = true
            openAtLogin = enabled
            revertingLogin = false
            defaults.set(enabled, forKey: Key.login)
        }
        updateLoginNote()
    }

    /// Ask macOS to let Twinkle read the Dock's layout (shows the system prompt).
    func requestDockAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        dockAccess = AXIsProcessTrustedWithOptions(options)
    }

    private func applyOpenAtLogin(oldValue: Bool) {
        do {
            if openAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            defaults.set(openAtLogin, forKey: Key.login)
            updateLoginNote()
        } catch {
            loginNote = "Couldn't change: \(error.localizedDescription)"
            revertingLogin = true
            openAtLogin = oldValue
            revertingLogin = false
        }
    }

    private func updateLoginNote() {
        loginNote = SMAppService.mainApp.status == .requiresApproval
            ? "Allow Twinkle in System Settings › General › Login Items."
            : nil
    }
}
