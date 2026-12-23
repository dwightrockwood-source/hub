import AppKit
import ApplicationServices
import CoreGraphics

// MARK: - Window Manager (Window Modes, Live Window Recorder, Window Shuffle)

struct CapturedWindow: Identifiable {
    let id = UUID()
    let appName: String
    let bundleID: String
    let appPath: String
    let windowTitle: String
    let rect: CGRect          // Adjusted for target display
    let rawAXRect: CGRect     // Global AX rect
    let displayName: String
    let isFrontmost: Bool
}

final class WindowManager {
    static let shared = WindowManager()

    final class ShuffleWin {
        let el: AXUIElement
        let pid: pid_t
        let name: String
        let orig: CGRect
        let screen: CGRect
        var alive = true
        var cur: CGRect
        var bias = CGPoint.zero
        var lastSize = CGSize.zero
        init(el: AXUIElement, pid: pid_t, name: String, orig: CGRect, screen: CGRect) {
            self.el = el; self.pid = pid; self.name = name; self.orig = orig; self.screen = screen; self.cur = orig
        }
    }

    private let shuffleLock = NSLock()
    private var shuffleRunning = false
    private let modeLock = NSLock()
    private var modeRunning = false

    // MARK: - Screen Coordinate Helpers (Accessibility top-left origin)

    func axScreens() -> [(screen: NSScreen, full: CGRect, visible: CGRect, isBuiltIn: Bool)] {
        guard let primary = NSScreen.screens.first else { return [] }
        let top = primary.frame.maxY
        return NSScreen.screens.map { s in
            let f = s.frame, v = s.visibleFrame
            let num = (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            let builtIn = CGDisplayIsBuiltin(CGDirectDisplayID(num)) != 0
            return (
                s,
                CGRect(x: f.minX, y: top - f.maxY, width: f.width, height: f.height),
                CGRect(x: v.minX, y: top - v.maxY, width: v.width, height: v.height),
                builtIn
            )
        }
    }

    func builtInScreen() -> NSScreen? {
        axScreens().first(where: { $0.isBuiltIn })?.screen ?? NSScreen.screens.first
    }

    func externalScreen() -> NSScreen? {
        let list = axScreens().filter { !$0.isBuiltIn }
        if let mp = list.first(where: { $0.screen.localizedName.contains("MP341") }) { return mp.screen }
        return list.first?.screen ?? NSScreen.main ?? NSScreen.screens.first
    }

    func axRect(for screen: NSScreen?) -> CGRect {
        guard let primary = NSScreen.screens.first, let s = screen else {
            return CGRect(x: 0, y: 0, width: 1710, height: 1107)
        }
        let f = s.frame
        return CGRect(x: f.minX, y: primary.frame.maxY - f.maxY, width: f.width, height: f.height)
    }

    func visibleAXRect(for screen: NSScreen?) -> CGRect {
        guard let primary = NSScreen.screens.first, let s = screen else {
            return CGRect(x: 0, y: 0, width: 3440, height: 1440)
        }
        let v = s.visibleFrame
        return CGRect(x: v.minX, y: primary.frame.maxY - v.maxY, width: v.width, height: v.height)
    }

    func mainVisibleAXRect() -> CGRect {
        visibleAXRect(for: NSScreen.main ?? NSScreen.screens.first)
    }

    func clamp(_ r: CGRect, to v: CGRect) -> CGRect {
        let w = min(r.width, v.width), h = min(r.height, v.height)
        let x = max(v.minX, min(r.minX, v.maxX - w))
        let y = max(v.minY, min(r.minY, v.maxY - h))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    // MARK: - AX Primitives

    func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }

    func mainWindow(of app: AXUIElement) -> AXUIElement? {
        if let f = attr(app, kAXFocusedWindowAttribute) { return (f as! AXUIElement) }
        let wins = (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        let std = wins.filter { (attr($0, kAXSubroleAttribute) as? String) == kAXStandardWindowSubrole }
        return std.first ?? wins.first
    }

    func frame(of w: AXUIElement) -> CGRect? {
        guard let p = attr(w, kAXPositionAttribute), let s = attr(w, kAXSizeAttribute) else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pt)
        AXValueGetValue(s as! AXValue, .cgSize, &sz)
        return CGRect(origin: pt, size: sz)
    }

    func setFrame(_ w: AXUIElement, _ r: CGRect) {
        var pt = r.origin, sz = r.size
        let pv = AXValueCreate(.cgPoint, &pt)!, sv = AXValueCreate(.cgSize, &sz)!
        AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv)
        AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, pv)
        AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv)
    }

    func runningApp(_ bundleID: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }

    func resolvedAppPath(bundleID: String, fallback: String) -> String {
        if !bundleID.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return url.path
        }
        return fallback
    }

    func ensureRunning(bundleID: String, appPath: String, then: @escaping () -> Void) {
        if !bundleID.isEmpty, runningApp(bundleID) != nil {
            then()
            return
        }
        let path = resolvedAppPath(bundleID: bundleID, fallback: appPath)
        guard FileManager.default.fileExists(atPath: path) else {
            then()
            return
        }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: cfg) { _, _ in
            DispatchQueue.main.async(execute: then)
        }
    }

    func raise(bundleID: String) {
        guard let app = runningApp(bundleID) else { return }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        if let win = mainWindow(of: ax) {
            AXUIElementPerformAction(win, kAXRaiseAction as CFString)
        }
        DispatchQueue.main.async { app.activate(options: [.activateIgnoringOtherApps]) }
    }

    func arrange(bundleID: String, target: CGRect, clampTo: CGRect? = nil) {
        let want = clamp(target, to: clampTo ?? mainVisibleAXRect())
        for _ in 0..<40 {
            guard let app = runningApp(bundleID) else { usleep(250_000); continue }
            let ax = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(ax, 2)
            guard var win = mainWindow(of: ax) else {
                app.activate(options: [])
                usleep(250_000)
                continue
            }
            if (attr(win, "AXFullScreen") as? Bool) == true {
                AXUIElementSetAttributeValue(win, "AXFullScreen" as CFString, kCFBooleanFalse)
                usleep(800_000)
                win = mainWindow(of: ax) ?? win
            }
            if (attr(win, kAXMinimizedAttribute) as? Bool) == true {
                AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                usleep(500_000)
            }
            for _ in 0..<4 {
                setFrame(win, want)
                usleep(150_000)
                if let f = frame(of: win),
                   abs(f.minX - want.minX) <= 2, abs(f.minY - want.minY) <= 2,
                   abs(f.width - want.width) <= 2, abs(f.height - want.height) <= 2 {
                    return
                }
            }
            return
        }
        NSLog("\(appDisplayName): no window found for \(bundleID)")
    }

    // MARK: - Dynamic Window Mode Runner

    func runWindowMode(entries: [WindowEntry], targetDisplay: TargetDisplay) {
        guard !entries.isEmpty else { return }
        modeLock.lock()
        if modeRunning { modeLock.unlock(); return }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) {
            modeLock.unlock()
            NSLog("\(appDisplayName): Window Mode needs Accessibility permission")
            return
        }
        modeRunning = true
        modeLock.unlock()

        let group = DispatchGroup()
        for entry in entries {
            group.enter()
            ensureRunning(bundleID: entry.bundleID, appPath: entry.appPath) {
                group.leave()
            }
        }

        group.notify(queue: .global(qos: .userInitiated)) { [self] in
            defer {
                modeLock.lock()
                modeRunning = false
                modeLock.unlock()
            }

            let screens = axScreens()
            let builtInFull = axRect(for: builtInScreen())
            let builtInVis = visibleAXRect(for: builtInScreen())
            let extFull = axRect(for: externalScreen())
            let extVis = visibleAXRect(for: externalScreen())
            let mainVis = mainVisibleAXRect()

            func resolvedTarget(_ entry: WindowEntry) -> (rect: CGRect, clampRect: CGRect) {
                let raw = entry.rect
                switch targetDisplay {
                case .primary:
                    return (raw, mainVis)
                case .builtIn:
                    return (raw.offsetBy(dx: builtInFull.minX, dy: builtInFull.minY), builtInVis)
                case .external:
                    return (raw.offsetBy(dx: extFull.minX, dy: extFull.minY), extVis)
                case .exact:
                    let center = CGPoint(x: raw.midX, y: raw.midY)
                    let matching = screens.first { $0.full.contains(center) } ?? screens.first
                    return (raw, matching?.visible ?? mainVis)
                }
            }

            // Two passes so apps that nudge each other settle into exact positions.
            for _ in 0..<2 {
                for entry in entries {
                    let (target, clampRect) = resolvedTarget(entry)
                    arrange(bundleID: entry.bundleID, target: target, clampTo: clampRect)
                }
            }
            for entry in entries where entry.bringToFront {
                raise(bundleID: entry.bundleID)
            }
        }
    }

    // MARK: - Live Window Recorder

    func captureCurrentWindows(targetDisplay: TargetDisplay) -> [CapturedWindow] {
        let screens = axScreens()
        let myPID = getpid()
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
        let builtInOrigin = axRect(for: builtInScreen()).origin
        let extOrigin = axRect(for: externalScreen()).origin

        let cgList = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        var cgByPID: [pid_t: (rect: CGRect, title: String)] = [:]
        for w in cgList {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            guard r.width >= 100, r.height >= 80 else { continue }
            if cgByPID[pid] == nil {
                cgByPID[pid] = (r, (w[kCGWindowName as String] as? String) ?? "")
            }
        }

        var results: [CapturedWindow] = []
        let axTrusted = AXIsProcessTrusted()

        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isHidden && app.processIdentifier != myPID {
            let pid = app.processIdentifier
            guard let bundleID = app.bundleIdentifier, bundleID != "com.codie.quicklaunch" else { continue }
            let appName = app.localizedName ?? bundleID
            let appPath = app.bundleURL?.path ?? resolvedAppPath(bundleID: bundleID, fallback: "")

            var rawRect: CGRect? = nil
            var winTitle = ""

            if axTrusted {
                let ax = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(ax, 0.5)
                if let win = mainWindow(of: ax),
                   (attr(win, kAXMinimizedAttribute) as? Bool) != true,
                   let f = frame(of: win), f.width >= 80, f.height >= 60 {
                    rawRect = f
                    winTitle = (attr(win, kAXTitleAttribute) as? String) ?? ""
                }
            }
            if rawRect == nil, let cg = cgByPID[pid] {
                rawRect = cg.rect
                winTitle = cg.title
            }
            guard let raw = rawRect else { continue }

            let center = CGPoint(x: raw.midX, y: raw.midY)
            let screenInfo = screens.first { $0.full.contains(center) } ?? screens.first
            let displayName = screenInfo?.screen.localizedName ?? "Display"

            let stored: CGRect
            switch targetDisplay {
            case .builtIn:
                stored = raw.offsetBy(dx: -builtInOrigin.x, dy: -builtInOrigin.y)
            case .external:
                stored = raw.offsetBy(dx: -extOrigin.x, dy: -extOrigin.y)
            case .primary, .exact:
                stored = raw
            }

            results.append(CapturedWindow(
                appName: appName,
                bundleID: bundleID,
                appPath: appPath,
                windowTitle: winTitle,
                rect: CGRect(x: stored.minX.rounded(), y: stored.minY.rounded(), width: stored.width.rounded(), height: stored.height.rounded()),
                rawAXRect: raw,
                displayName: displayName,
                isFrontmost: pid == frontPID
            ))
        }

        return results.sorted { $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending }
    }

    // MARK: - Window Shuffle

    private func onScreenCGWindows() -> [(pid: pid_t, rect: CGRect)] {
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        var out: [(pid_t, CGRect)] = []
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            out.append((pid, CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)))
        }
        return out
    }

    private func collectShuffleWindows() -> [ShuffleWin] {
        let screens = axScreens()
        let cg = onScreenCGWindows()
        let myPID = getpid()
        var out: [ShuffleWin] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isHidden && app.processIdentifier != myPID {
            let pid = app.processIdentifier
            let ax = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(ax, 0.5)
            for w in (attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? [] {
                guard (attr(w, kAXRoleAttribute) as? String) == kAXWindowRole,
                      (attr(w, kAXSubroleAttribute) as? String) == kAXStandardWindowSubrole,
                      (attr(w, kAXMinimizedAttribute) as? Bool) != true,
                      (attr(w, "AXFullScreen") as? Bool) != true,
                      let f = frame(of: w), f.width >= 80, f.height >= 60 else { continue }
                var settable = DarwinBoolean(false)
                guard AXUIElementIsAttributeSettable(w, kAXPositionAttribute as CFString, &settable) == .success, settable.boolValue else { continue }
                guard cg.contains(where: { $0.pid == pid && abs($0.rect.minX - f.minX) < 3 && abs($0.rect.minY - f.minY) < 3 && abs($0.rect.width - f.width) < 3 && abs($0.rect.height - f.height) < 3 }) else { continue }
                let c = CGPoint(x: f.midX, y: f.midY)
                func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }
                let scr = screens.first { $0.full.contains(c) } ?? screens.max { a, b in area(a.full.intersection(f)) < area(b.full.intersection(f)) }
                guard let scr = scr, scr.full.intersects(f) else { continue }
                AXUIElementSetMessagingTimeout(w, 0.3)
                out.append(ShuffleWin(el: w, pid: pid, name: app.localizedName ?? "?", orig: f, screen: scr.visible))
            }
        }
        return out
    }

    private func frontWindow() -> (AXUIElement, pid_t)? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        guard let f = attr(ax, kAXFocusedWindowAttribute) else { return nil }
        return ((f as! AXUIElement), app.processIdentifier)
    }

    private func sameFrame(_ a: CGRect, _ b: CGRect, tol: CGFloat = 1) -> Bool {
        abs(a.minX - b.minX) <= tol && abs(a.minY - b.minY) <= tol && abs(a.width - b.width) <= tol && abs(a.height - b.height) <= tol
    }

    private func shufflePlace(_ w: ShuffleWin, _ r: CGRect, resize: Bool) {
        guard w.alive else { return }
        var pt = CGPoint(x: (r.minX + w.bias.x).rounded(), y: (r.minY + w.bias.y).rounded())
        if resize {
            let sz = CGSize(width: r.width.rounded(), height: r.height.rounded())
            if sz != w.lastSize {
                var sz2 = sz
                AXUIElementSetAttributeValue(w.el, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &sz2)!)
                w.lastSize = sz
            }
        }
        let e = AXUIElementSetAttributeValue(w.el, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &pt)!)
        if e == .invalidUIElement { w.alive = false }
        w.cur = r
    }

    private func keepOnScreen(_ r: CGRect, _ s: CGRect) -> CGRect {
        var r = r
        if r.width <= s.width { r.origin.x = max(s.minX, min(r.minX, s.maxX - r.width)) } else { r.origin.x = max(s.maxX - r.width, min(r.minX, s.minX)) }
        if r.height <= s.height { r.origin.y = max(s.minY, min(r.minY, s.maxY - r.height)) } else { r.origin.y = max(s.maxY - r.height, min(r.minY, s.minY)) }
        return r
    }

    private func lerp(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
               width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }
    private func ease(_ t: CGFloat) -> CGFloat { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }

    private func shuffleSegment(_ wins: [ShuffleWin], targets: [CGRect], dur: Double, resize: Bool, arc: CGFloat = 0) {
        let starts = wins.map { $0.cur }
        let t0 = Date()
        while true {
            let raw = min(1, Date().timeIntervalSince(t0) / dur)
            let t = ease(CGFloat(raw))
            for (k, w) in wins.enumerated() where w.alive {
                var r = lerp(starts[k], targets[k], t)
                if arc != 0 { r.origin.y -= sin(CGFloat(raw) * .pi) * arc }
                shufflePlace(w, keepOnScreen(r, w.screen), resize: resize)
            }
            if raw >= 1 { break }
            Thread.sleep(forTimeInterval: 1.0 / 60.0)
        }
    }

    func windowShuffle() {
        shuffleLock.lock()
        if shuffleRunning { shuffleLock.unlock(); return }
        shuffleRunning = true
        shuffleLock.unlock()
        let done = { [self] in shuffleLock.lock(); shuffleRunning = false; shuffleLock.unlock() }
        guard AXIsProcessTrusted() else {
            NSLog("\(appDisplayName): Window Shuffle needs Accessibility permission")
            done()
            return
        }
        let front = frontWindow()
        DispatchQueue.global(qos: .userInteractive).async { [self] in
            defer { done() }
            let wins = collectShuffleWindows()
            guard !wins.isEmpty else { return }

            func shrunk(_ w: ShuffleWin) -> CGRect {
                var settable = DarwinBoolean(false)
                guard AXUIElementIsAttributeSettable(w.el, kAXSizeAttribute as CFString, &settable) == .success, settable.boolValue else { return w.orig }
                let nw = max(300, w.orig.width * 0.85), nh = max(200, w.orig.height * 0.85)
                return CGRect(x: w.orig.midX - nw / 2, y: w.orig.midY - nh / 2, width: min(nw, w.orig.width), height: min(nh, w.orig.height))
            }
            func randomSpot(_ w: ShuffleWin, size: CGSize) -> CGRect {
                let s = w.screen
                let x = s.minX + CGFloat.random(in: 0...max(0, s.width - size.width))
                let y = s.minY + CGFloat.random(in: 0...max(0, s.height - size.height))
                return keepOnScreen(CGRect(origin: CGPoint(x: x, y: y), size: size), s)
            }

            for w in wins { w.lastSize = w.orig.size }
            let small = wins.map { shrunk($0) }
            for (k, w) in wins.enumerated() where small[k].size != w.orig.size {
                shufflePlace(w, keepOnScreen(small[k], w.screen), resize: true)
                w.cur = keepOnScreen(small[k], w.screen)
            }
            let wave1 = wins.indices.map { randomSpot(wins[$0], size: small[$0].size) }
            shuffleSegment(wins, targets: wave1, dur: 1.1, resize: false, arc: 60)

            var wave2 = wins.map { $0.cur }
            let groups = Dictionary(grouping: wins.indices, by: { "\(wins[$0].screen.origin.x),\(wins[$0].screen.origin.y),\(wins[$0].screen.width),\(wins[$0].screen.height)" })
            for (_, idx) in groups {
                let sorted = idx.sorted { wins[$0].orig.minX < wins[$1].orig.minX }
                guard sorted.count > 1 else {
                    for k in sorted { wave2[k] = randomSpot(wins[k], size: wins[k].cur.size) }
                    continue
                }
                for (j, k) in sorted.enumerated() {
                    let from = wins[sorted[(j + 1) % sorted.count]].cur
                    wave2[k] = keepOnScreen(CGRect(x: from.midX - wins[k].cur.width / 2, y: from.midY - wins[k].cur.height / 2, width: wins[k].cur.width, height: wins[k].cur.height), wins[k].screen)
                }
            }
            shuffleSegment(wins, targets: wave2, dur: 0.9, resize: false)

            let wave3 = wins.indices.map { randomSpot(wins[$0], size: wins[$0].cur.size) }
            shuffleSegment(wins, targets: wave3, dur: 0.8, resize: false, arc: 40)

            shuffleSegment(wins, targets: wins.indices.map { k in
                let o = wins[k].orig, c = wins[k].cur
                return CGRect(x: o.midX - c.width / 2, y: o.midY - c.height / 2, width: c.width, height: c.height)
            }, dur: 0.9, resize: false)

            for w in wins where w.alive {
                var aim = w.orig
                for _ in 0..<6 {
                    setFrame(w.el, aim)
                    usleep(40_000)
                    guard let f = frame(of: w.el) else { w.alive = false; break }
                    if sameFrame(f, w.orig, tol: 0.5) { break }
                    let dx = w.orig.minX - f.minX, dy = w.orig.minY - f.minY
                    let dw = w.orig.width - f.width, dh = w.orig.height - f.height
                    if abs(dx) > 4 || abs(dy) > 4 || abs(dw) > 4 || abs(dh) > 4 { aim = w.orig; continue }
                    aim = CGRect(x: aim.minX + dx, y: aim.minY + dy, width: aim.width + dw, height: aim.height + dh)
                }
            }
            if let (fw, pid) = front {
                AXUIElementPerformAction(fw, kAXRaiseAction as CFString)
                DispatchQueue.main.async { NSRunningApplication(processIdentifier: pid)?.activate(options: []) }
            }
        }
    }
}
