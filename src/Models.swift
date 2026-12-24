import AppKit
import SwiftUI

let appDisplayName = "Hub"

// MARK: - Snap-to-Fit Grid Widths & Sizes

enum ButtonWidth: String, Codable, CaseIterable, Identifiable {
    case full   // 1 per row (6/6 columns)
    case half   // 2 per row (3/6 columns)
    case third  // 3 per row (2/6 columns)

    var id: String { rawValue }

    var columns: Int {
        switch self {
        case .full: return 6
        case .half: return 3
        case .third: return 2
        }
    }

    var label: String {
        switch self {
        case .full: return "1 / Row"
        case .half: return "2 / Row"
        case .third: return "3 / Row"
        }
    }

    var shortNumber: String {
        switch self {
        case .full: return "1"
        case .half: return "2"
        case .third: return "3"
        }
    }
}

enum ButtonSize: String, Codable, CaseIterable, Identifiable {
    case compact
    case regular
    case large

    var id: String { rawValue }

    var label: String {
        switch self {
        case .compact: return "Compact"
        case .regular: return "Regular"
        case .large: return "Large"
        }
    }

    var height: CGFloat {
        switch self {
        case .compact: return 62
        case .regular: return 86
        case .large: return 108
        }
    }

    var iconSize: CGFloat {
        switch self {
        case .compact: return 20
        case .regular: return 25
        case .large: return 30
        }
    }
}

enum TargetDisplay: String, Codable, CaseIterable, Identifiable {
    case primary
    case builtIn
    case external
    case exact

    var id: String { rawValue }

    var label: String {
        switch self {
        case .primary: return "Main Display"
        case .builtIn: return "Built-in Mac Screen"
        case .external: return "External Monitor"
        case .exact: return "Exact Multi-Display"
        }
    }

    var hint: String {
        switch self {
        case .primary: return "Places windows on your current main screen."
        case .builtIn: return "Places windows relative to your MacBook's built-in screen."
        case .external: return "Places windows relative to your external monitor."
        case .exact: return "Uses exact coordinates across all connected displays."
        }
    }
}

struct WindowEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var appName: String
    var bundleID: String
    var appPath: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var bringToFront: Bool = false

    var rect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

// MARK: - Plug & Play Quick Actions

enum QuickActionKind: String, Codable, CaseIterable, Identifiable {
    case toggleDarkMode
    case toggleMute
    case playPauseMedia
    case toggleKeepAwake
    case screenshot
    case cleanDesk
    case sleepDisplay
    case lockScreen
    case emptyTrash
    case aiAutoApprove

    var id: String { rawValue }

    var label: String {
        switch self {
        case .toggleDarkMode: return "Toggle Dark Mode"
        case .toggleMute: return "Mute / Unmute Audio"
        case .playPauseMedia: return "Play / Pause Media"
        case .toggleKeepAwake: return "Keep Awake"
        case .screenshot: return "Take Screenshot"
        case .cleanDesk: return "Clean Desk (Hide Others)"
        case .sleepDisplay: return "Sleep Display"
        case .lockScreen: return "Lock Screen"
        case .emptyTrash: return "Empty Trash"
        case .aiAutoApprove: return "AI Auto-Allow"
        }
    }

    var subtitle: String {
        switch self {
        case .toggleDarkMode: return "Switches macOS between Light and Dark appearance."
        case .toggleMute: return "Instantly mutes or unmutes your Mac's speakers."
        case .playPauseMedia: return "Plays or pauses music, podcasts, or videos."
        case .toggleKeepAwake: return "Keeps your Mac awake until you click it again."
        case .screenshot: return "Select an area to copy a screenshot to your clipboard."
        case .cleanDesk: return "Hides all open background apps for instant focus."
        case .sleepDisplay: return "Turns off your displays right away."
        case .lockScreen: return "Locks your Mac immediately."
        case .emptyTrash: return "Empties the Finder Trash cleanly."
        case .aiAutoApprove: return "Turns on answering AI permission popups: clicks Always Allow (or Allow if there is no Always Allow), and Deny only for clearly unsafe requests."
        }
    }

    var defaultSymbol: String {
        switch self {
        case .toggleDarkMode: return "moon.stars.fill"
        case .toggleMute: return "speaker.slash.fill"
        case .playPauseMedia: return "playpause.fill"
        case .toggleKeepAwake: return "cup.and.saucer.fill"
        case .screenshot: return "camera.viewfinder"
        case .cleanDesk: return "eye.slash.fill"
        case .sleepDisplay: return "moon.zzz.fill"
        case .lockScreen: return "lock.fill"
        case .emptyTrash: return "trash.fill"
        case .aiAutoApprove: return "checkmark.shield.fill"
        }
    }

    var defaultColorHex: String {
        switch self {
        case .toggleDarkMode: return "#5856D6"
        case .toggleMute: return "#FF3B30"
        case .playPauseMedia: return "#FF2D55"
        case .toggleKeepAwake: return "#FF9500"
        case .screenshot: return "#30B0C7"
        case .cleanDesk: return "#34C759"
        case .sleepDisplay: return "#007AFF"
        case .lockScreen: return "#AF52DE"
        case .emptyTrash: return "#FF3B30"
        case .aiAutoApprove: return "#34C759"
        }
    }
}

enum ButtonActionKind: String, CaseIterable, Identifiable {
    case appGroup
    case windowMode
    case quickAction
    case openFolder
    case runShortcut
    case openURL
    case windowShuffle

    var id: String { rawValue }

    var label: String {
        switch self {
        case .appGroup: return "Open Apps"
        case .windowMode: return "Window Mode"
        case .quickAction: return "Quick Action"
        case .openFolder: return "Open Folder"
        case .runShortcut: return "Apple Shortcut"
        case .openURL: return "Open Link"
        case .windowShuffle: return "Window Shuffle"
        }
    }

    var icon: String {
        switch self {
        case .appGroup: return "square.stack.3d.up.fill"
        case .windowMode: return "macwindow.on.rectangle"
        case .quickAction: return "bolt.fill"
        case .openFolder: return "folder.fill"
        case .runShortcut: return "command"
        case .openURL: return "globe"
        case .windowShuffle: return "shuffle"
        }
    }
}

enum ButtonAction: Codable, Equatable {
    case appGroup(appPaths: [String])
    case windowMode(entries: [WindowEntry], targetDisplay: TargetDisplay)
    case windowShuffle
    case openURL(urlString: String)
    case quickAction(kind: QuickActionKind)
    case openFolder(path: String)
    case runShortcut(name: String)

    var kind: ButtonActionKind {
        switch self {
        case .appGroup: return .appGroup
        case .windowMode: return .windowMode
        case .windowShuffle: return .windowShuffle
        case .openURL: return .openURL
        case .quickAction: return .quickAction
        case .openFolder: return .openFolder
        case .runShortcut: return .runShortcut
        }
    }

    var summary: String {
        switch self {
        case .appGroup(let paths):
            if paths.isEmpty { return "No apps selected" }
            if paths.count == 1 {
                return FileManager.default.displayName(atPath: paths[0]).replacingOccurrences(of: ".app", with: "")
            }
            return "\(paths.count) apps"
        case .windowMode(let entries, let target):
            if entries.isEmpty { return "No windows recorded (\(target.label))" }
            return "\(entries.count) window\(entries.count == 1 ? "" : "s") • \(target.label)"
        case .windowShuffle:
            return "Fun window shuffle animation"
        case .openURL(let url):
            return url.isEmpty ? "No link set" : url
        case .quickAction(let kind):
            return kind.label
        case .openFolder(let path):
            if path.isEmpty { return "No folder chosen" }
            return (path as NSString).lastPathComponent
        case .runShortcut(let name):
            return name.isEmpty ? "No shortcut set" : name
        }
    }
}

struct HubButton: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var symbol: String
    var colorHex: String // "accent" or "#RRGGBB"
    var width: ButtonWidth
    var size: ButtonSize
    var visible: Bool
    var action: ButtonAction

    var tintColor: Color {
        HubColors.color(from: colorHex)
    }
}

// MARK: - Top Status Indicator

enum TopIndicatorKind: String, Codable, CaseIterable, Identifiable {
    case networkDevice
    case battery
    case wifi
    case cpuMemory
    case audioOutput
    case keepAwake
    case clock
    case none

    var id: String { rawValue }

    var label: String {
        switch self {
        case .networkDevice: return "Network Device"
        case .battery: return "Battery"
        case .wifi: return "Wi-Fi"
        case .cpuMemory: return "CPU & Memory"
        case .audioOutput: return "Audio Output"
        case .keepAwake: return "Keep Awake"
        case .clock: return "Clock & Date"
        case .none: return "Hidden"
        }
    }

    var subtitle: String {
        switch self {
        case .networkDevice: return "Checks if a computer on your Wi-Fi is online (e.g. another computer on your network)."
        case .battery: return "Shows live battery percentage and charging status."
        case .wifi: return "Shows your current Wi-Fi network name or offline state."
        case .cpuMemory: return "Shows lightweight live CPU and RAM usage."
        case .audioOutput: return "Shows your active speakers/headphones and mute state."
        case .keepAwake: return "Shows whether Hub's Keep Awake mode is turned on."
        case .clock: return "Shows the current time and date."
        case .none: return "Hides the indicator pill from the top of Hub."
        }
    }

    var symbol: String {
        switch self {
        case .networkDevice: return "dot.radiowaves.left.and.right"
        case .battery: return "battery.75"
        case .wifi: return "wifi"
        case .cpuMemory: return "cpu"
        case .audioOutput: return "speaker.wave.2.fill"
        case .keepAwake: return "cup.and.saucer.fill"
        case .clock: return "clock.fill"
        case .none: return "eye.slash"
        }
    }
}

struct TopIndicatorConfig: Codable, Equatable {
    var kind: TopIndicatorKind
    var customLabel: String
    var networkHost: String
}

enum TopIndicatorTone {
    case green, yellow, orange, red, blue, gray
    var color: Color {
        switch self {
        case .green: return .green
        case .yellow: return .yellow
        case .orange: return .orange
        case .red: return .red
        case .blue: return .blue
        case .gray: return Color(nsColor: .systemGray)
        }
    }
}

struct TopIndicatorSnapshot: Equatable {
    var visible: Bool
    var text: String
    var detail: String
    var symbol: String?
    var tone: TopIndicatorTone
    var glow: Bool
    var updatedAt: Date?

    static let hidden = TopIndicatorSnapshot(visible: false, text: "", detail: "", symbol: nil, tone: .gray, glow: false, updatedAt: nil)
}

// MARK: - Brightness & Hub Config

enum BrightnessControlMode: String, Codable, CaseIterable, Identifiable {
    case darkOverlay
    case displayBrightness

    var id: String { rawValue }

    var label: String {
        switch self {
        case .darkOverlay: return "Dark Overlay"
        case .displayBrightness: return "Display Brightness"
        }
    }

    var description: String {
        switch self {
        case .darkOverlay:
            return "Dims the screen using a click-through dark layer. Works on any monitor, even when an adapter or dock blocks hardware brightness."
        case .displayBrightness:
            return "Controls real display brightness on your Mac's built-in screen, Apple displays, and external monitors that support DDC/CI."
        }
    }
}

// Legacy v2.0.0 struct kept solely for seamless JSON migration
struct LegacyStatusDotConfig: Codable, Equatable {
    var visible: Bool
    var label: String
    var host: String
}

struct HubConfig: Codable, Equatable {
    var version: Int = 3
    var buttons: [HubButton]
    var showButtons: Bool = true
    var showBrightness: Bool = true
    var brightnessControlMode: BrightnessControlMode = .darkOverlay
    var topIndicator: TopIndicatorConfig
    var bambuPrinter: BambuPrinterConfig = BambuPrinterConfig()
    var aiAutoApprove: AIAutoApproveConfig = AIAutoApproveConfig()

    enum CodingKeys: String, CodingKey {
        case version, buttons, showButtons, showBrightness, brightnessControlMode, topIndicator, statusDot, bambuPrinter, aiAutoApprove
    }

    init(version: Int = 3, buttons: [HubButton], showButtons: Bool = true, showBrightness: Bool = true,
         brightnessControlMode: BrightnessControlMode = .darkOverlay, topIndicator: TopIndicatorConfig,
         bambuPrinter: BambuPrinterConfig = BambuPrinterConfig(),
         aiAutoApprove: AIAutoApproveConfig = AIAutoApproveConfig()) {
        self.version = version
        self.buttons = buttons
        self.showButtons = showButtons
        self.showBrightness = showBrightness
        self.brightnessControlMode = brightnessControlMode
        self.topIndicator = topIndicator
        self.bambuPrinter = bambuPrinter
        self.aiAutoApprove = aiAutoApprove
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 3
        buttons = try c.decode([HubButton].self, forKey: .buttons)
        showButtons = try c.decodeIfPresent(Bool.self, forKey: .showButtons) ?? true
        showBrightness = try c.decodeIfPresent(Bool.self, forKey: .showBrightness) ?? true
        brightnessControlMode = try c.decodeIfPresent(BrightnessControlMode.self, forKey: .brightnessControlMode) ?? .darkOverlay
        if let ti = try c.decodeIfPresent(TopIndicatorConfig.self, forKey: .topIndicator) {
            topIndicator = ti
        } else if let legacy = try c.decodeIfPresent(LegacyStatusDotConfig.self, forKey: .statusDot) {
            topIndicator = TopIndicatorConfig(
                kind: legacy.visible ? .networkDevice : .none,
                customLabel: legacy.label,
                networkHost: legacy.host
            )
        } else {
            topIndicator = TopIndicatorConfig(kind: .battery, customLabel: "", networkHost: "")
        }
        bambuPrinter = try c.decodeIfPresent(BambuPrinterConfig.self, forKey: .bambuPrinter) ?? BambuPrinterConfig()
        aiAutoApprove = (try? c.decodeIfPresent(AIAutoApproveConfig.self, forKey: .aiAutoApprove)) ?? AIAutoApproveConfig()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(3, forKey: .version)
        try c.encode(buttons, forKey: .buttons)
        try c.encode(showButtons, forKey: .showButtons)
        try c.encode(showBrightness, forKey: .showBrightness)
        try c.encode(brightnessControlMode, forKey: .brightnessControlMode)
        try c.encode(topIndicator, forKey: .topIndicator)
        try c.encode(bambuPrinter, forKey: .bambuPrinter)
        try c.encode(aiAutoApprove, forKey: .aiAutoApprove)
    }
}

// MARK: - Plug & Play Templates

enum PlugAndPlayCategory: String, CaseIterable, Identifiable {
    case all = "All"
    case system = "System"
    case productivity = "Productivity"
    case layouts = "Apps & Layouts"
    var id: String { rawValue }
}

struct PlugAndPlayTemplate: Identifiable {
    let id: String
    let category: PlugAndPlayCategory
    let title: String
    let subtitle: String
    let symbol: String
    let colorHex: String
    let defaultWidth: ButtonWidth
    let action: ButtonAction

    func makeButton() -> HubButton {
        HubButton(
            title: title,
            symbol: symbol,
            colorHex: colorHex,
            width: defaultWidth,
            size: .regular,
            visible: true,
            action: action
        )
    }
}

enum PlugAndPlayCatalog {
    static var all: [PlugAndPlayTemplate] {
        let home = NSHomeDirectory()
        return [
            // System
            PlugAndPlayTemplate(id: "darkmode", category: .system, title: "Dark Mode", subtitle: QuickActionKind.toggleDarkMode.subtitle, symbol: "moon.stars.fill", colorHex: "#5856D6", defaultWidth: .third, action: .quickAction(kind: .toggleDarkMode)),
            PlugAndPlayTemplate(id: "mute", category: .system, title: "Mute Audio", subtitle: QuickActionKind.toggleMute.subtitle, symbol: "speaker.slash.fill", colorHex: "#FF3B30", defaultWidth: .third, action: .quickAction(kind: .toggleMute)),
            PlugAndPlayTemplate(id: "aiautoallow", category: .productivity, title: "AI Auto-Allow", subtitle: QuickActionKind.aiAutoApprove.subtitle, symbol: "checkmark.shield.fill", colorHex: "#34C759", defaultWidth: .third, action: .quickAction(kind: .aiAutoApprove)),
            PlugAndPlayTemplate(id: "keepawake", category: .system, title: "Keep Awake", subtitle: QuickActionKind.toggleKeepAwake.subtitle, symbol: "cup.and.saucer.fill", colorHex: "#FF9500", defaultWidth: .third, action: .quickAction(kind: .toggleKeepAwake)),
            PlugAndPlayTemplate(id: "lock", category: .system, title: "Lock Screen", subtitle: QuickActionKind.lockScreen.subtitle, symbol: "lock.fill", colorHex: "#AF52DE", defaultWidth: .third, action: .quickAction(kind: .lockScreen)),
            PlugAndPlayTemplate(id: "sleepdisplay", category: .system, title: "Sleep Screen", subtitle: QuickActionKind.sleepDisplay.subtitle, symbol: "moon.zzz.fill", colorHex: "#007AFF", defaultWidth: .third, action: .quickAction(kind: .sleepDisplay)),
            PlugAndPlayTemplate(id: "playpause", category: .system, title: "Play / Pause", subtitle: QuickActionKind.playPauseMedia.subtitle, symbol: "playpause.fill", colorHex: "#FF2D55", defaultWidth: .third, action: .quickAction(kind: .playPauseMedia)),

            // Productivity
            PlugAndPlayTemplate(id: "screenshot", category: .productivity, title: "Screenshot", subtitle: QuickActionKind.screenshot.subtitle, symbol: "camera.viewfinder", colorHex: "#30B0C7", defaultWidth: .third, action: .quickAction(kind: .screenshot)),
            PlugAndPlayTemplate(id: "cleandesk", category: .productivity, title: "Clean Desk", subtitle: QuickActionKind.cleanDesk.subtitle, symbol: "eye.slash.fill", colorHex: "#34C759", defaultWidth: .half, action: .quickAction(kind: .cleanDesk)),
            PlugAndPlayTemplate(id: "downloads", category: .productivity, title: "Downloads", subtitle: "Opens your Downloads folder in Finder.", symbol: "arrow.down.circle.fill", colorHex: "#007AFF", defaultWidth: .third, action: .openFolder(path: home + "/Downloads")),
            PlugAndPlayTemplate(id: "desktop", category: .productivity, title: "Desktop", subtitle: "Opens your Desktop folder in Finder.", symbol: "menubar.dock.rectangle", colorHex: "#30B0C7", defaultWidth: .third, action: .openFolder(path: home + "/Desktop")),
            PlugAndPlayTemplate(id: "emptytrash", category: .productivity, title: "Empty Trash", subtitle: QuickActionKind.emptyTrash.subtitle, symbol: "trash.fill", colorHex: "#FF3B30", defaultWidth: .third, action: .quickAction(kind: .emptyTrash)),
            PlugAndPlayTemplate(id: "shortcut", category: .productivity, title: "Run Shortcut", subtitle: "Runs any shortcut from Apple's Shortcuts app.", symbol: "command", colorHex: "#FF2D55", defaultWidth: .half, action: .runShortcut(name: "")),

            // Apps & Layouts
            PlugAndPlayTemplate(id: "appgroup", category: .layouts, title: "Open Apps", subtitle: "Open one app or a custom group (School, Fun, Work).", symbol: "square.stack.3d.up.fill", colorHex: "accent", defaultWidth: .half, action: .appGroup(appPaths: [])),
            PlugAndPlayTemplate(id: "windowmode", category: .layouts, title: "Window Mode", subtitle: "Record open windows' exact positions & sizes.", symbol: "macwindow.on.rectangle", colorHex: "#FF9500", defaultWidth: .half, action: .windowMode(entries: [], targetDisplay: .exact)),
            PlugAndPlayTemplate(id: "shuffle", category: .layouts, title: "Window Shuffle", subtitle: "Playfully tosses open windows and snaps them back.", symbol: "shuffle", colorHex: "#AF52DE", defaultWidth: .full, action: .windowShuffle),
            PlugAndPlayTemplate(id: "weblink", category: .layouts, title: "Quick Link", subtitle: "Opens any website in your default browser.", symbol: "globe", colorHex: "#34C759", defaultWidth: .half, action: .openURL(urlString: "https://"))
        ]
    }
}

// MARK: - Color & Symbol Helpers

enum HubColors {
    struct Swatch: Identifiable {
        let id: String
        let name: String
        let hex: String
    }

    static let presets: [Swatch] = [
        Swatch(id: "accent", name: "System Accent", hex: "accent"),
        Swatch(id: "orange", name: "Orange", hex: "#FF9500"),
        Swatch(id: "blue", name: "Blue", hex: "#007AFF"),
        Swatch(id: "purple", name: "Purple", hex: "#AF52DE"),
        Swatch(id: "green", name: "Green", hex: "#34C759"),
        Swatch(id: "pink", name: "Pink", hex: "#FF2D55"),
        Swatch(id: "red", name: "Red", hex: "#FF3B30"),
        Swatch(id: "teal", name: "Teal", hex: "#30B0C7"),
        Swatch(id: "indigo", name: "Indigo", hex: "#5856D6"),
        Swatch(id: "yellow", name: "Yellow", hex: "#FFCC00")
    ]

    static func color(from hex: String) -> Color {
        if hex == "accent" { return .accentColor }
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return .accentColor }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    static func hexString(from color: Color) -> String {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.systemBlue
        let r = Int((ns.redComponent * 255).rounded())
        let g = Int((ns.greenComponent * 255).rounded())
        let b = Int((ns.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }
}

enum HubSymbols {
    struct Category: Identifiable {
        let id: String
        let title: String
        let symbols: [String]
    }

    static let categories: [Category] = [
        Category(id: "layout", title: "Layouts", symbols: [
            "square.stack.3d.up.fill", "display", "laptopcomputer", "macwindow.on.rectangle",
            "rectangle.split.2x1.fill", "rectangle.split.3x1.fill", "square.grid.2x2.fill",
            "tv.fill", "ipad.landscape", "shuffle"
        ]),
        Category(id: "system", title: "System", symbols: [
            "moon.stars.fill", "speaker.slash.fill", "playpause.fill", "cup.and.saucer.fill",
            "camera.viewfinder", "lock.fill", "moon.zzz.fill", "eye.slash.fill",
            "trash.fill", "command"
        ]),
        Category(id: "work", title: "Work", symbols: [
            "book.fill", "graduationcap.fill", "briefcase.fill", "pencil.and.outline",
            "doc.text.fill", "folder.fill", "arrow.down.circle.fill", "terminal.fill",
            "calendar", "checkmark.circle.fill"
        ]),
        Category(id: "fun", title: "Fun & Links", symbols: [
            "gamecontroller.fill", "sparkles", "music.note", "headphones",
            "play.rectangle.fill", "globe", "link", "bolt.fill",
            "rocket.fill", "star.fill"
        ])
    ]
}

// MARK: - Persistence & Presets

enum ConfigStore {
    static var configURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Hub", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }

    static func load() -> HubConfig {
        if let data = try? Data(contentsOf: configURL),
           var cfg = try? JSONDecoder().decode(HubConfig.self, from: data) {
            if !cfg.aiAutoApprove.buttonPlaced {
                let already = cfg.buttons.contains { btn in
                    if case .quickAction(.aiAutoApprove) = btn.action { return true }
                    return false
                }
                if !already {
                    cfg.buttons.append(HubButton(title: "AI Auto-Allow", symbol: "checkmark.shield.fill", colorHex: "#34C759",
                                                 width: .third, size: .regular, visible: true,
                                                 action: .quickAction(kind: .aiAutoApprove)))
                }
                cfg.aiAutoApprove.buttonPlaced = true
                save(cfg)
            }
            return cfg
        }
        let migrated = defaultConfig()
        save(migrated)
        return migrated
    }

    static func save(_ config: HubConfig) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(config) {
            try? data.write(to: configURL, options: .atomic)
        }
    }

    /// Generic starter setup for everyone: Battery indicator, app group, sample window mode,
    /// Window Shuffle, and plug-and-play quick actions. Showcases 1/2/3-per-row snap-to-fit sizes.
    static func defaultConfig() -> HubConfig {
        let starterApps = [
            "/System/Applications/Safari.app",
            "/System/Applications/Notes.app"
        ].filter { FileManager.default.fileExists(atPath: $0) }

        return HubConfig(
            version: 3,
            buttons: [
                HubButton(title: "Open Apps", symbol: "square.stack.3d.up.fill", colorHex: "accent",
                          width: .full, size: .regular, visible: true,
                          action: .appGroup(appPaths: starterApps)),
                HubButton(title: "Sample Window Mode", symbol: "macwindow.on.rectangle", colorHex: "#FF9500",
                          width: .half, size: .regular, visible: true,
                          action: .windowMode(entries: [], targetDisplay: .exact)),
                HubButton(title: "Window Shuffle", symbol: "shuffle", colorHex: "#AF52DE",
                          width: .half, size: .regular, visible: true,
                          action: .windowShuffle),
                HubButton(title: "Dark Mode", symbol: "moon.stars.fill", colorHex: "#5856D6",
                          width: .third, size: .compact, visible: true,
                          action: .quickAction(kind: .toggleDarkMode)),
                HubButton(title: "Screenshot", symbol: "camera.viewfinder", colorHex: "#30B0C7",
                          width: .third, size: .compact, visible: true,
                          action: .quickAction(kind: .screenshot)),
                HubButton(title: "Lock Screen", symbol: "lock.fill", colorHex: "#FF2D55",
                          width: .third, size: .compact, visible: true,
                          action: .quickAction(kind: .lockScreen)),
                HubButton(title: "Keep Awake", symbol: "cup.and.saucer.fill", colorHex: "#FF9500",
                          width: .full, size: .compact, visible: true,
                          action: .quickAction(kind: .toggleKeepAwake))
            ],
            showButtons: true,
            showBrightness: true,
            brightnessControlMode: .displayBrightness,
            topIndicator: TopIndicatorConfig(kind: .battery, customLabel: "", networkHost: "")
        )
    }

    /// Same as the starter setup; used by Settings -> Layout & General -> Clean Starter Setup.
    static func cleanStarterConfig() -> HubConfig {
        defaultConfig()
    }

    private static func appPath(bundleID: String, fallback: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path ?? fallback
    }
}

// MARK: - Live UI Model

enum StatusDotState { case checking, online, offline }

final class HubModel: ObservableObject {
    @Published var config: HubConfig = ConfigStore.load()
    @Published var indicator: TopIndicatorSnapshot = .hidden
    @Published var bambuSnapshot: BambuPrinterSnapshot = BambuPrinterSnapshot()
    @Published var aiAutoApproveStatus: AIAutoApproveStatus = AIAutoApproveStatus()
    @Published var accessibilityOK = true
    @Published var brightness: Double = 100
    @Published var activeBrightnessDescription: String = ""
    @Published var brightnessAvailable = true
    @Published var keepAwakeActive = false
    @Published var launchAtLogin = false
    @Published var autoCheckUpdates = true
    @Published var lastUpdateCheck: Date? = nil

    var hasAnyWindowModeOrShuffle: Bool {
        config.buttons.contains { btn in
            guard btn.visible else { return false }
            switch btn.action {
            case .windowMode, .windowShuffle: return true
            default: return false
            }
        }
    }
}
