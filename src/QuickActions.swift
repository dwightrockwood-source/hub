import AppKit
import Darwin
import IOKit.pwr_mgt

// MARK: - Native Plug & Play Quick Action Runner

final class QuickActionRunner {
    static let shared = QuickActionRunner()

    private var assertionID: IOPMAssertionID = 0
    private(set) var keepAwakeActive: Bool = false

    func run(_ kind: QuickActionKind, onStateChange: @escaping () -> Void) {
        switch kind {
        case .aiAutoApprove:
            break // Handled by AppDelegate (toggles the AI Auto-Allow watcher).

        case .toggleDarkMode:
            runAppleScript(#"tell application "System Events" to tell appearance preferences to set dark mode to not dark mode"#)

        case .toggleMute:
            runAppleScript(#"set volume output muted (not output muted of (get volume settings))"#)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { onStateChange() }

        case .playPauseMedia:
            sendMediaKey(keyCode: 16) // NX_KEYTYPE_PLAY

        case .toggleKeepAwake:
            if keepAwakeActive {
                IOPMAssertionRelease(assertionID)
                assertionID = 0
                keepAwakeActive = false
            } else {
                let reason = "Hub Keep Awake" as CFString
                let res = IOPMAssertionCreateWithName(
                    kIOPMAssertionTypeNoDisplaySleep as CFString,
                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                    reason,
                    &assertionID
                )
                keepAwakeActive = (res == kIOReturnSuccess)
            }
            onStateChange()

        case .screenshot:
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-i", "-c"]
                try? p.run()
            }

        case .cleanDesk:
            let myPID = getpid()
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != myPID {
                app.hide()
            }

        case .sleepDisplay:
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
                p.arguments = ["displaysleepnow"]
                try? p.run()
            }

        case .lockScreen:
            lockScreenImmediately()

        case .emptyTrash:
            runAppleScript(#"tell application "Finder" to empty trash"#)
        }
    }

    func openFolder(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        guard !expanded.isEmpty else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: expanded))
    }

    func runShortcut(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["run", trimmed]
            try? p.run()
        }
    }

    private func runAppleScript(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try? p.run()
        }
    }

    private func lockScreenImmediately() {
        typealias LockFn = @convention(c) () -> Void
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            let fn = unsafeBitCast(sym, to: LockFn.self)
            fn()
        } else {
            runAppleScript(#"tell application "System Events" to keystroke "q" using {control down, command down}"#)
        }
    }

    private func sendMediaKey(keyCode: Int32) {
        func post(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (down ? 0xa00 : 0xb00))
            if let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )?.cgEvent {
                ev.post(tap: .cghidEventTap)
            }
        }
        post(down: true)
        post(down: false)
    }
}
