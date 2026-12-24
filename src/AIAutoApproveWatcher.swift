import AppKit
import ApplicationServices
import Foundation

// MARK: - Live status shown in Hub

struct AIAutoApproveStatus: Equatable {
    var running: Bool = false
    var accessibilityOK: Bool = true
    var allowedCount: Int = 0
    var deniedCount: Int = 0
    var leftCount: Int = 0
    var lastMessage: String = ""
}

// MARK: - Accessibility watcher

final class AIAutoApproveWatcher {
    static let shared = AIAutoApproveWatcher()

    var onStatus: ((AIAutoApproveStatus) -> Void)?
    private(set) var status = AIAutoApproveStatus()
    private var config = AIAutoApproveConfig()
    private var timer: Timer?
    private let queue = DispatchQueue(label: "com.codie.quicklaunch.aiAutoApprove", qos: .utility)
    private var scanning = false

    /// Extra bundle ids treated as AI apps (used only by the fake-popup test harness).
    var extraAIBundleIDs: Set<String> = []
    /// Only look at these process ids when non-empty (test harness).
    var restrictToPIDs: Set<pid_t> = []
    var logDecisions = false

    /// Popups already handled, keyed by pid + signature, so one popup is never clicked twice.
    private var handled: [String: Date] = [:]
    /// Chromium/Electron apps we already asked to expose their web content.
    private var manualAXEnabled = Set<pid_t>()

    func configure(_ cfg: AIAutoApproveConfig) {
        DispatchQueue.main.async {
            self.config = cfg
            if cfg.enabled { self.start() } else { self.stop() }
        }
    }

    private func start() {
        guard timer == nil else { return }
        status.running = true
        publish()
        let t = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        status.running = false
        publish()
    }

    private func publish() {
        let s = status
        DispatchQueue.main.async { self.onStatus?(s) }
    }

    private func tick() {
        guard config.enabled, !scanning else { return }
        guard AXIsProcessTrusted() else {
            if status.accessibilityOK { status.accessibilityOK = false; publish() }
            return
        }
        if !status.accessibilityOK { status.accessibilityOK = true; publish() }
        scanning = true
        let mode = AIAutoApproveMode.alwaysAllow
        queue.async { [weak self] in
            guard let self = self else { return }
            let results = self.scanOnce(mode: mode)
            DispatchQueue.main.async {
                self.scanning = false
                guard !results.isEmpty else { return }
                for r in results {
                    switch r.choice {
                    case .pressAllow, .pressAlwaysAllow: self.status.allowedCount += 1
                    case .pressDeny: self.status.deniedCount += 1
                    case .leave: self.status.leftCount += 1
                    }
                    self.status.lastMessage = r.message
                }
                self.publish()
            }
        }
    }

    struct ScanResult {
        var choice: AutoApproveChoice
        var message: String
    }

    // MARK: AX helpers

    private func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var v: AnyObject?
        let err = AXUIElementCopyAttributeValue(el, name as CFString, &v)
        return err == .success ? v : nil
    }

    private func str(_ el: AXUIElement, _ name: String) -> String {
        guard let v = attr(el, name) else { return "" }
        if let s = v as? String { return s }
        if let u = v as? URL { return u.absoluteString }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    private func children(_ el: AXUIElement) -> [AXUIElement] {
        (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }

    private func windows(_ app: AXUIElement) -> [AXUIElement] {
        var out = (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        if let focused = attr(app, kAXFocusedWindowAttribute) {
            let f = focused as! AXUIElement
            if !out.contains(where: { CFEqual($0, f) }) { out.append(f) }
        }
        return out
    }

    /// Builds a plain tree, remembering each element by handle so buttons can be pressed later.
    private func buildTree(_ el: AXUIElement, depth: Int, store: inout [AXUIElement], budget: inout Int) -> PopupNode {
        budget -= 1
        store.append(el)
        var node = PopupNode(role: str(el, kAXRoleAttribute), handle: store.count - 1)
        node.subrole = str(el, kAXSubroleAttribute)
        node.title = str(el, kAXTitleAttribute)
        if !node.isSecure {
            node.value = String(str(el, kAXValueAttribute).prefix(600))
        }
        node.description = str(el, kAXDescriptionAttribute)
        if depth >= 45 || budget <= 0 { return node }
        for c in children(el) {
            if budget <= 0 { break }
            node.children.append(buildTree(c, depth: depth + 1, store: &store, budget: &budget))
        }
        return node
    }

    private func enableManualAX(_ app: AXUIElement, pid: pid_t) {
        guard !manualAXEnabled.contains(pid) else { return }
        manualAXEnabled.insert(pid)
        // Chromium/Electron only build their web accessibility tree for assistive apps.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    // MARK: Scan

    func scanOnce(mode: AIAutoApproveMode) -> [ScanResult] {
        var results: [ScanResult] = []
        let now = Date()
        handled = handled.filter { now.timeIntervalSince($0.value) < 8 }

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular || app.activationPolicy == .accessory else { continue }
            let pid = app.processIdentifier
            if !restrictToPIDs.isEmpty && !restrictToPIDs.contains(pid) { continue }
            let bundle = app.bundleIdentifier
            if AIAppMatcher.isExcluded(bundleID: bundle) { continue }
            let isBrowser = AIAppMatcher.isBrowser(bundleID: bundle)
            let isAI = AIAppMatcher.isNativeAIApp(bundleID: bundle, name: app.localizedName)
                || (bundle.map { extraAIBundleIDs.contains($0) } ?? false)
            guard isBrowser || isAI else { continue }

            let axApp = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(axApp, 0.5)
            let wins = windows(axApp)
            if wins.isEmpty { continue }
            if isBrowser || isAI { enableManualAX(axApp, pid: pid) }

            for w in wins {
                if isBrowser {
                    let title = str(w, kAXTitleAttribute)
                    let url = str(w, "AXURL") + " " + str(w, kAXDocumentAttribute)
                    guard AIAppMatcher.looksLikeAIPage(title: title, url: url) else { continue }
                }
                var store: [AXUIElement] = []
                var budget = 4000
                let tree = buildTree(w, depth: 0, store: &store, budget: &budget)
                let prompts = PermissionPopupAnalyzer.findPrompts(in: tree)
                for p in prompts {
                    let key = "\(pid)|" + p.signature
                    if handled[key] != nil { continue }
                    let decision = AutoApproveDecider.decide(prompt: p, mode: mode)
                    let appName = app.localizedName ?? "AI app"
                    switch decision.choice {
                    case .leave(let why):
                        handled[key] = now
                        results.append(ScanResult(choice: decision.choice, message: "Left a \(appName) popup for you: \(why)"))
                    case .pressDeny:
                        if let h = p.denyHandle, h < store.count, press(store[h]) {
                            handled[key] = now
                            var reason = "unsafe"
                            if case .unsafe(let label) = decision.verdict { reason = label }
                            results.append(ScanResult(choice: .pressDeny, message: "Denied in \(appName): \(reason)"))
                        }
                    case .pressAllow, .pressAlwaysAllow:
                        let h = decision.choice == .pressAlwaysAllow ? p.alwaysAllowHandle : p.allowHandle
                        if let h = h, h < store.count, press(store[h]) {
                            handled[key] = now
                            let what = decision.choice == .pressAlwaysAllow ? "Always Allow" : "Allow"
                            results.append(ScanResult(choice: decision.choice, message: "Clicked \(what) in \(appName)"))
                        }
                    }
                    if logDecisions {
                        print("[AIAutoApprove] \(appName): \(decision.choice) verdict=\(decision.verdict) text=\(p.actionText.replacingOccurrences(of: "\n", with: " / "))")
                    }
                }
            }
        }
        return results
    }

    private func press(_ el: AXUIElement) -> Bool {
        var enabled: AnyObject?
        if AXUIElementCopyAttributeValue(el, kAXEnabledAttribute as CFString, &enabled) == .success,
           let n = enabled as? NSNumber, !n.boolValue {
            return false
        }
        return AXUIElementPerformAction(el, kAXPressAction as CFString) == .success
    }
}
