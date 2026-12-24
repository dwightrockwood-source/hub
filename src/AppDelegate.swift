import AppKit
import ApplicationServices
import ServiceManagement
import Sparkle
import SwiftUI
import UniformTypeIdentifiers

// MARK: - App Entry Point & Delegate

@main
enum HubAppMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    var item: NSStatusItem!
    let popover = NSPopover()
    let model = HubModel()
    var settingsWindow: NSWindow?
    var timer: Timer?
    var refreshingIndicator = false
    var pendingBrightness: Int?
    var brightnessWork: DispatchWorkItem?
    let bambuManager = BambuPrinterManager()
    let aiAutoApproveWatcher = AIAutoApproveWatcher.shared

    lazy var updaterController: SPUStandardUpdaterController = {
        SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }()

    func applicationDidFinishLaunching(_ n: Notification) {
        _ = updaterController
        model.autoCheckUpdates = updaterController.updater.automaticallyChecksForUpdates
        model.lastUpdateCheck = updaterController.updater.lastUpdateCheckDate
        model.launchAtLogin = (SMAppService.mainApp.status == .enabled)

        BrightnessController.shared.controlMode = model.config.brightnessControlMode
        BrightnessController.shared.restoreShadeIfNeeded()

        bambuManager.onSnapshot = { [weak self] snap in
            DispatchQueue.main.async {
                self?.model.bambuSnapshot = snap
            }
        }
        bambuManager.configure(model.config.bambuPrinter)

        aiAutoApproveWatcher.onStatus = { [weak self] s in
            DispatchQueue.main.async { self?.model.aiAutoApproveStatus = s }
        }
        aiAutoApproveWatcher.configure(model.config.aiAutoApprove)

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: appDisplayName)
        item.button?.target = self
        item.button?.action = #selector(togglePanel(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = appDisplayName

        let root = PanelView(
            model: model,
            runButton: { [self] btn in
                closePanel()
                runButton(btn)
            },
            openSettings: { [self] in
                closePanel()
                openSettingsWindow()
            },
            quit: { NSApp.terminate(nil) },
            setBrightness: { [self] v in setBrightness(v) },
            refreshBambu: { [self] in bambuManager.refreshNow() }
        )
        let vc = NSHostingController(rootView: root)
        vc.sizingOptions = [.preferredContentSize]
        popover.contentViewController = vc
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        DistributedNotificationCenter.default().addObserver(self, selector: #selector(runMonitorModeHook), name: NSNotification.Name("com.codie.quicklaunch.schoolMode"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(showPanelNote), name: NSNotification.Name("com.codie.quicklaunch.showPanel"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(runMacModeHook), name: NSNotification.Name("com.codie.quicklaunch.macMode"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(runShuffleHook), name: NSNotification.Name("com.codie.quicklaunch.windowShuffle"), object: nil)

        if CommandLine.arguments.contains("--school-mode") { runMonitorModeHook() }
        if CommandLine.arguments.contains("--mac-mode") { runMacModeHook() }
        if CommandLine.arguments.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.showPanel() }
        }
        if CommandLine.arguments.contains("--show-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.openSettingsWindow() }
        }

        refreshIndicator()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    @objc func showPanelNote() { showPanel() }
    @objc func togglePanel(_ sender: Any?) { popover.isShown ? closePanel() : showPanel() }

    func showPanel() {
        guard let b = item.button else { return }
        model.accessibilityOK = AXIsProcessTrusted()
        model.keepAwakeActive = QuickActionRunner.shared.keepAwakeActive
        refreshBrightness()
        refreshIndicator()
        if model.config.bambuPrinter.enabled && model.config.bambuPrinter.isConfigured {
            bambuManager.refreshNow()
        }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        timer?.invalidate()
        let interval: TimeInterval = (model.config.topIndicator.kind == .networkDevice) ? 30 : 3
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [self] _ in refreshIndicator() }
    }

    func closePanel() { popover.performClose(nil) }
    func popoverDidClose(_ n: Notification) { timer?.invalidate(); timer = nil }

    // MARK: - Button Execution

    func runButton(_ btn: HubButton) {
        switch btn.action {
        case .appGroup(let paths):
            for p in paths { launch(p) }
        case .windowMode(let entries, let target):
            WindowManager.shared.runWindowMode(entries: entries, targetDisplay: target)
        case .windowShuffle:
            WindowManager.shared.windowShuffle()
        case .openURL(let urlString):
            let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: trimmed), url.scheme != nil {
                NSWorkspace.shared.open(url)
            } else if !trimmed.isEmpty, let url = URL(string: "https://" + trimmed) {
                NSWorkspace.shared.open(url)
            }
        case .quickAction(.aiAutoApprove):
            var cfg = model.config
            cfg.aiAutoApprove.enabled.toggle()
            model.config = cfg
            ConfigStore.save(cfg)
            aiAutoApproveWatcher.configure(cfg.aiAutoApprove)
        case .quickAction(let kind):
            QuickActionRunner.shared.run(kind) { [self] in
                DispatchQueue.main.async { [self] in
                    self.model.keepAwakeActive = QuickActionRunner.shared.keepAwakeActive
                    self.refreshIndicator()
                }
            }
        case .openFolder(let path):
            QuickActionRunner.shared.openFolder(path)
        case .runShortcut(let name):
            QuickActionRunner.shared.runShortcut(name)
        }
    }

    func launch(_ path: String) {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: cfg)
    }

    @objc func runMonitorModeHook() {
        if let btn = model.config.buttons.first(where: { $0.title.localizedCaseInsensitiveContains("Monitor Mode") }) {
            runButton(btn)
        }
    }

    @objc func runMacModeHook() {
        if let btn = model.config.buttons.first(where: { $0.title.localizedCaseInsensitiveContains("Mac Mode") }) {
            runButton(btn)
        }
    }

    @objc func runShuffleHook() {
        WindowManager.shared.windowShuffle()
    }

    // MARK: - Settings Window

    func openSettingsWindow() {
        model.accessibilityOK = AXIsProcessTrusted()
        model.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        model.autoCheckUpdates = updaterController.updater.automaticallyChecksForUpdates
        model.lastUpdateCheck = updaterController.updater.lastUpdateCheckDate
        model.keepAwakeActive = QuickActionRunner.shared.keepAwakeActive
        refreshBrightness()
        refreshIndicator()

        if let w = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }

        let actions = SettingsActions(
            saveConfig: { [self] cfg in
                model.config = cfg
                ConfigStore.save(cfg)
                BrightnessController.shared.controlMode = cfg.brightnessControlMode
                if cfg.brightnessControlMode != .darkOverlay {
                    BrightnessController.shared.hideShade()
                }
                bambuManager.configure(cfg.bambuPrinter)
                aiAutoApproveWatcher.configure(cfg.aiAutoApprove)
            },
            runButton: { [self] btn in runButton(btn) },
            refreshIndicator: { [self] in refreshIndicator() },
            refreshBrightness: { [self] in refreshBrightness() },
            setLaunchAtLogin: { [self] enable in setLaunchAtLogin(enable) },
            checkForUpdates: { [self] in
                NSApp.activate(ignoringOtherApps: true)
                updaterController.checkForUpdates(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
                    model.lastUpdateCheck = updaterController.updater.lastUpdateCheckDate
                }
            },
            setAutoCheckUpdates: { [self] enable in
                updaterController.updater.automaticallyChecksForUpdates = enable
                model.autoCheckUpdates = enable
            },
            exportConfig: { [self] in exportConfig() },
            importConfig: { [self] in importConfig() },
            pickApps: { [self] completion in pickApps(completion) },
            pickFolder: { [self] completion in pickFolder(completion) },
            testBambuConnection: { cfg, completion in
                BambuPrinterManager.testConnection(config: cfg, completion: completion)
            },
            reconnectBambu: { [self] in bambuManager.refreshNow() }
        )

        let view = SettingsWindowView(model: model, actions: actions)
        let host = NSHostingController(rootView: view)
        // Don't let SwiftUI resize the window down to its minimum/ideal size.
        host.sizingOptions = []
        let w = NSWindow(contentViewController: host)
        w.title = "\(appDisplayName) Settings"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        w.contentMinSize = NSSize(width: 1040, height: 640)
        w.setContentSize(NSSize(width: 1120, height: 720))
        w.center()
        w.isReleasedWhenClosed = false
        settingsWindow = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    // MARK: - Brightness

    func refreshBrightness() {
        BrightnessController.shared.controlMode = model.config.brightnessControlMode
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let st = BrightnessController.shared.refresh()
            DispatchQueue.main.async { [self] in
                model.brightness = Double(st.value)
                model.brightnessAvailable = st.available
                model.activeBrightnessDescription = st.description
            }
        }
    }

    func setBrightness(_ v: Int) {
        pendingBrightness = v
        brightnessWork?.cancel()
        let work = DispatchWorkItem { [self] in
            guard let v = pendingBrightness else { return }
            BrightnessController.shared.set(v)
        }
        brightnessWork = work
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    // MARK: - Top Indicator Refresh

    func refreshIndicator() {
        let cfg = model.config.topIndicator
        if cfg.kind == .none {
            model.indicator = .hidden
            return
        }
        if refreshingIndicator { return }
        refreshingIndicator = true
        let awake = QuickActionRunner.shared.keepAwakeActive
        DispatchQueue.global(qos: .utility).async { [self] in
            let snap = TopIndicatorService.shared.read(config: cfg, keepAwakeActive: awake)
            DispatchQueue.main.async { [self] in
                model.indicator = snap
                refreshingIndicator = false
            }
        }
    }

    // MARK: - Launch at Login, Export/Import, Pickers

    func setLaunchAtLogin(_ enable: Bool) {
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("\(appDisplayName): launch at login error: \(error)")
        }
        model.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func pickApps(_ completion: @escaping ([String]) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true
        if p.runModal() == .OK {
            completion(p.urls.map(\.path))
        }
    }

    func pickFolder(_ completion: @escaping (String) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let url = p.url {
            completion(url.path)
        }
    }

    func exportConfig() {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSSavePanel()
        p.nameFieldStringValue = "Hub-Setup.json"
        p.allowedContentTypes = [.json]
        if p.runModal() == .OK, let url = p.url {
            var exportable = model.config
            exportable.bambuPrinter = exportable.bambuPrinter.sanitizedForExport()
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? enc.encode(exportable) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func importConfig() {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let url = p.url,
           let data = try? Data(contentsOf: url),
           let cfg = try? JSONDecoder().decode(HubConfig.self, from: data) {
            model.config = cfg
            ConfigStore.save(cfg)
            BrightnessController.shared.controlMode = cfg.brightnessControlMode
            bambuManager.configure(cfg.bambuPrinter)
            aiAutoApproveWatcher.configure(cfg.aiAutoApprove)
            refreshBrightness()
            refreshIndicator()
        }
    }
}
