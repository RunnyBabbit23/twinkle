import AppKit
import ApplicationServices

/// Where the Dock is, reduced to what the decorations need.
struct DockPlacement: Equatable {
    enum Edge: String { case bottom, left, right }

    var edge: Edge
    var autoHidden: Bool
    /// Dock thickness (the frame/visibleFrame gap, or an estimate when hidden).
    var thickness: CGFloat
    var screenNumber: Int
    /// The surface snow settles on, in global Cocoa coordinates.
    var surfaceY: CGFloat
    var minX: CGFloat
    var maxX: CGFloat
    /// The end the shoveller walks in from; nil means either end.
    var entryFromLeft: Bool?
    /// Centres of the first and last icons, for the garland (visible bottom Dock only).
    var garland: ClosedRange<CGFloat>?
    /// True when measured through Accessibility rather than estimated.
    var exact: Bool
}

enum DockLocator {
    /// A gap this big is a visible Dock; a thinner sliver is an auto-hidden one.
    private static let visibleGap: CGFloat = 10
    /// How much floor a hidden side Dock gets for its pile.
    private static let hiddenSideSpan: CGFloat = 170

    static func locate() -> DockPlacement? {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return nil }

        // A visible Dock carves its thickness out of one screen's visibleFrame.
        for screen in screens {
            let (edge, gap) = largestGap(on: screen)
            if gap >= visibleGap {
                return placement(on: screen, edge: edge, thickness: gap, autoHidden: false)
            }
        }

        // Auto-hidden: at most a sliver is reserved, so the prefs name the side.
        guard prefBool("autohide") == true else { return nil }
        let edge = DockPlacement.Edge(rawValue: prefString("orientation") ?? "") ?? .bottom
        let screen = screens.first { gap(on: $0, edge: edge) > 0 } ?? primary
        return placement(on: screen, edge: edge, thickness: tileSize() + 20, autoHidden: true)
    }

    // MARK: Gap between frame and visibleFrame

    private static func gap(on screen: NSScreen, edge: DockPlacement.Edge) -> CGFloat {
        let f = screen.frame, v = screen.visibleFrame
        switch edge {
        case .bottom: return v.minY - f.minY
        case .left: return v.minX - f.minX
        case .right: return f.maxX - v.maxX
        }
    }

    private static func largestGap(on screen: NSScreen) -> (DockPlacement.Edge, CGFloat) {
        [DockPlacement.Edge.bottom, .left, .right]
            .map { ($0, gap(on: screen, edge: $0)) }
            .max { $0.1 < $1.1 }!
    }

    // MARK: Placement

    private static func placement(on screen: NSScreen, edge: DockPlacement.Edge,
                                  thickness: CGFloat, autoHidden: Bool) -> DockPlacement? {
        let f = screen.frame, v = screen.visibleFrame
        let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0
        let horizontal = edge == .bottom

        // The gap gives the side and thickness. The length along the edge (and
        // where the icons sit) comes from Accessibility when Twinkle may ask,
        // otherwise from an estimate built from the Dock's prefs.
        let measured = accessibilityDock()
        let shelf: ClosedRange<CGFloat>, icons: ClosedRange<CGFloat>
        if let measured {
            shelf = horizontal ? measured.shelf.minX...measured.shelf.maxX : measured.shelf.minY...measured.shelf.maxY
            icons = horizontal ? measured.firstIcon.midX...measured.lastIcon.midX
                               : min(measured.firstIcon.midY, measured.lastIcon.midY)...max(measured.firstIcon.midY, measured.lastIcon.midY)
        } else {
            let center = horizontal ? f.midX : v.midY
            let half = estimatedLength() / 2
            let inset = 3 + (tileSize() + 2) / 2          // end padding + half a tile
            shelf = (center - half)...(center + half)
            icons = (shelf.lowerBound + inset)...(shelf.upperBound - inset)
        }

        var p = DockPlacement(edge: edge, autoHidden: autoHidden, thickness: thickness, screenNumber: number,
                              surfaceY: 0, minX: 0, maxX: 0, entryFromLeft: nil, garland: nil,
                              exact: measured != nil)
        switch (edge, autoHidden) {
        case (.bottom, false):
            p.surfaceY = v.minY - 1.5                       // top of the shelf
            p.minX = shelf.lowerBound + 1                   // the whole shelf
            p.maxX = shelf.upperBound - 1
            p.garland = icons
        case (.left, false), (.right, false):
            p.surfaceY = shelf.upperBound - 1.5             // top end of the shelf
            p.minX = edge == .left ? f.minX + 4 : f.maxX - thickness + 1
            p.maxX = edge == .left ? f.minX + thickness - 1 : f.maxX - 4
            p.entryFromLeft = edge == .left                 // walks in from the screen edge
        case (.bottom, true):
            // Tucked away below the screen: snow settles on the floor where it hides.
            p.surfaceY = f.minY
            p.minX = shelf.lowerBound
            p.maxX = shelf.upperBound
        case (.left, true), (.right, true):
            p.surfaceY = f.minY
            p.minX = edge == .left ? f.minX : f.maxX - hiddenSideSpan
            p.maxX = edge == .left ? f.minX + hiddenSideSpan : f.maxX
            p.entryFromLeft = edge == .left
        }

        p.minX = max(p.minX, f.minX)
        p.maxX = min(p.maxX, f.maxX)
        return p.maxX - p.minX >= 20 ? p : nil
    }

    // MARK: Accessibility (exact)

    private struct Measured {
        var shelf: CGRect
        var firstIcon: CGRect
        var lastIcon: CGRect
    }

    /// Exact Dock shelf and icon frames (global Cocoa coordinates), only if
    /// the user has granted Twinkle Accessibility access. Never prompts.
    private static func accessibilityDock() -> Measured? {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let primaryHeight = NSScreen.screens.first?.frame.height
        else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)

        guard let list = children(of: app).first(where: { string($0, kAXRoleAttribute) == kAXListRole }),
              let shelf = frame(of: list, primaryHeight: primaryHeight)
        else { return nil }

        let icons = children(of: list)
            .filter { string($0, kAXSubroleAttribute) != "AXSeparatorDockItem" }
            .compactMap { frame(of: $0, primaryHeight: primaryHeight) }
        guard let first = icons.first, let last = icons.last else { return nil }
        return Measured(shelf: shelf, firstIcon: first, lastIcon: last)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success
        else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value as? String
    }

    private static func frame(of element: AXUIElement, primaryHeight: CGFloat) -> CGRect? {
        guard let origin = axPoint(element, kAXPositionAttribute),
              let size = axSize(element, kAXSizeAttribute) else { return nil }
        // AX uses a top-left origin; flip to Cocoa's bottom-left.
        return CGRect(x: origin.x, y: primaryHeight - origin.y - size.height, width: size.width, height: size.height)
    }

    private static func axValue(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        return unsafeBitCast(value, to: AXValue.self)
    }

    private static func axPoint(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        var point = CGPoint.zero
        guard let v = axValue(element, attribute), AXValueGetValue(v, .cgPoint, &point) else { return nil }
        return point
    }

    private static func axSize(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        var size = CGSize.zero
        guard let v = axValue(element, attribute), AXValueGetValue(v, .cgSize, &size) else { return nil }
        return size
    }

    // MARK: Estimate (no permission needed)

    /// Dock length from its prefs: Finder + pinned apps + running/recent apps +
    /// folders + Trash, at the tile pitch, plus separators and end padding.
    /// Minimized windows can't be counted this way, so it can come up short.
    private static func estimatedLength() -> CGFloat {
        let pitch = tileSize() + 2
        let pinnedTiles = (pref("persistent-apps") as? [Any])?.count ?? 0
        let pinned = Set(bundleIDs("persistent-apps"))
        let others = (pref("persistent-others") as? [Any])?.count ?? 0

        var extra = Set(NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier))
        extra.remove("com.apple.finder")
        if prefBool("show-recents") ?? true {
            extra.formUnion(bundleIDs("recent-apps"))
        }
        extra.subtract(pinned)

        let items = 1 + pinnedTiles + extra.count + others + 1
        let separators = extra.isEmpty ? 1 : 2
        return CGFloat(items) * pitch + CGFloat(separators) * pitch * 0.45 + 6
    }

    // MARK: Dock prefs

    private static func pref(_ key: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, "com.apple.dock" as CFString)
    }

    private static func prefBool(_ key: String) -> Bool? { (pref(key) as? NSNumber)?.boolValue }
    private static func prefString(_ key: String) -> String? { pref(key) as? String }

    static func tileSize() -> CGFloat {
        CGFloat((pref("tilesize") as? NSNumber)?.doubleValue ?? 48)
    }

    private static func bundleIDs(_ key: String) -> [String] {
        ((pref(key) as? [[String: Any]]) ?? []).compactMap {
            ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
        }
    }
}
