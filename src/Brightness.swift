import AppKit
import CoreGraphics
import Darwin
import IOKit

// MARK: - Brightness Controller (Dark Overlay + Native/DDC Display Brightness)

final class BrightnessController {
    static let shared = BrightnessController()

    private typealias CreateFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<AnyObject>?
    private typealias WriteFn = @convention(c) (AnyObject?, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> Int32
    private typealias ReadFn = @convention(c) (AnyObject?, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> Int32
    private typealias DSGetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private var createFn: CreateFn?
    private var writeFn: WriteFn?
    private var readFn: ReadFn?
    private var dsGetFn: DSGetFn?
    private var dsSetFn: DSSetFn?

    private var service: AnyObject?
    private var chip: UInt32 = 0x37
    private var ddcSupported = false
    let minSoftware: Float = 0.15

    var controlMode: BrightnessControlMode = .darkOverlay

    private var shade: NSWindow?
    private let shadeKey = "hubSoftwareBrightness"
    private var shadeLevel: Int {
        get { (UserDefaults.standard.object(forKey: shadeKey) as? Int) ?? 100 }
        set { UserDefaults.standard.set(newValue, forKey: shadeKey) }
    }

    init() {
        if let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) {
            if let c = dlsym(h, "IOAVServiceCreateWithService"),
               let w = dlsym(h, "IOAVServiceWriteI2C"),
               let r = dlsym(h, "IOAVServiceReadI2C") {
                createFn = unsafeBitCast(c, to: CreateFn.self)
                writeFn = unsafeBitCast(w, to: WriteFn.self)
                readFn = unsafeBitCast(r, to: ReadFn.self)
            }
        }
        if let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY) {
            if let g = dlsym(ds, "DisplayServicesGetBrightness"),
               let s = dlsym(ds, "DisplayServicesSetBrightness") {
                dsGetFn = unsafeBitCast(g, to: DSGetFn.self)
                dsSetFn = unsafeBitCast(s, to: DSSetFn.self)
            }
        }
    }

    func onlineDisplays() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return (0..<Int(n)).map { ids[$0] }
    }

    func externalDisplay() -> CGDirectDisplayID? {
        let online = onlineDisplays()
        for id in online where CGDisplayIsBuiltin(id) == 0 {
            let name = screen(for: id)?.localizedName ?? ""
            if name.contains("MP341") { return id }
        }
        return online.first { CGDisplayIsBuiltin($0) == 0 }
    }

    func builtInDisplay() -> CGDirectDisplayID? {
        onlineDisplays().first { CGDisplayIsBuiltin($0) != 0 }
    }

    func screen(for id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }

    private func targetOverlayScreen() -> NSScreen? {
        if let ext = externalDisplay(), let s = screen(for: ext) { return s }
        return NSScreen.main ?? NSScreen.screens.first
    }

    // MARK: - DDC/CI (External Monitors)

    private func findService() -> AnyObject? {
        guard let createFn = createFn else { return nil }
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        var found: AnyObject?
        while case let p = IOIteratorNext(it), p != 0 {
            let loc = IORegistryEntryCreateCFProperty(p, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            if loc == "External", found == nil, let svc = createFn(kCFAllocatorDefault, p)?.takeRetainedValue() {
                found = svc
            }
            IOObjectRelease(p)
        }
        return found
    }

    private func ddcRead(retries: Int = 2) -> Int? {
        guard let svc = service, let writeFn = writeFn, let readFn = readFn else { return nil }
        var w: [UInt8] = [0x82, 0x01, 0x10, 0]
        w[3] = 0x6E ^ 0x51 ^ w[0] ^ w[1] ^ w[2]
        for _ in 0..<retries {
            var wr: Int32 = -1
            for _ in 0..<2 {
                usleep(10_000)
                wr = w.withUnsafeMutableBytes { writeFn(svc, chip, 0x51, $0.baseAddress, 4) }
            }
            if wr != 0 { usleep(40_000); continue }
            usleep(50_000)
            var r = [UInt8](repeating: 0, count: 12)
            let rr = r.withUnsafeMutableBytes { readFn(svc, chip, 0x51, $0.baseAddress, 12) }
            if rr != 0 { continue }
            if r[0] == 0x6E && r[2] == 0x02 && r[4] == 0x10 && r[3] == 0x00 {
                var sum: UInt8 = 0x50 ^ 0x6E ^ 0x88
                for i in 2..<10 { sum ^= r[i] }
                if sum == r[10] || r[1] == 0x51 {
                    let maxV = Int(r[6]) << 8 | Int(r[7])
                    let cur = Int(r[8]) << 8 | Int(r[9])
                    if maxV > 0 { return Int((Double(cur) / Double(maxV) * 100).rounded()) }
                }
            }
        }
        return nil
    }

    private func ddcWrite(_ value: Int) -> Bool {
        guard let svc = service, let writeFn = writeFn else { return false }
        let v = UInt16(max(0, min(100, value)))
        var w: [UInt8] = [0x84, 0x03, 0x10, UInt8(v >> 8), UInt8(v & 0xff), 0]
        w[5] = 0x6E ^ 0x51 ^ w[0] ^ w[1] ^ w[2] ^ w[3] ^ w[4]
        var ok = false
        for _ in 0..<2 {
            usleep(10_000)
            ok = w.withUnsafeMutableBytes { writeFn(svc, chip, 0x51, $0.baseAddress, 6) } == 0
        }
        return ok
    }

    // MARK: - Native DisplayServices (Built-in / Apple Displays)

    private func nativeRead(_ displayID: CGDirectDisplayID) -> Int? {
        guard let fn = dsGetFn else { return nil }
        var b: Float = 0
        guard fn(displayID, &b) == 0 else { return nil }
        return max(0, min(100, Int((b * 100).rounded())))
    }

    private func nativeWrite(_ displayID: CGDirectDisplayID, value: Int) -> Bool {
        guard let fn = dsSetFn else { return false }
        let clamped = Float(max(0, min(100, value))) / 100.0
        return fn(displayID, clamped) == 0
    }

    // MARK: - Dark Overlay (Software Shade)

    func hideShade() {
        DispatchQueue.main.async { [self] in
            shade?.orderOut(nil)
        }
    }

    private func applyShade(_ value: Int) {
        let v = max(Int(minSoftware * 100), min(100, value))
        shadeLevel = v
        DispatchQueue.main.async { [self] in
            guard let screen = targetOverlayScreen(), v < 100 else {
                shade?.orderOut(nil)
                return
            }
            if shade == nil {
                let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
                w.isOpaque = false
                w.ignoresMouseEvents = true
                w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
                w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
                w.hasShadow = false
                w.isReleasedWhenClosed = false
                shade = w
            }
            shade?.setFrame(screen.frame, display: true)
            let alpha = CGFloat(100 - v) / 100 * 0.85
            shade?.backgroundColor = NSColor.black.withAlphaComponent(alpha)
            shade?.orderFrontRegardless()
        }
    }

    func restoreShadeIfNeeded() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [self] _ in
            if controlMode == .darkOverlay { applyShade(shadeLevel) }
        }
        if controlMode == .darkOverlay && shadeLevel < 100 {
            applyShade(shadeLevel)
        }
    }

    // MARK: - Unified Read / Write

    struct Status {
        let value: Int
        let available: Bool
        let description: String
    }

    func refresh() -> Status {
        switch controlMode {
        case .darkOverlay:
            let screenName = targetOverlayScreen()?.localizedName ?? "Display"
            return Status(
                value: shadeLevel,
                available: targetOverlayScreen() != nil,
                description: "Dark Overlay on \(screenName)"
            )

        case .displayBrightness:
            hideShade()
            // 1. If an external display is connected, try DDC/CI first, then native DisplayServices (Apple displays)
            if let ext = externalDisplay() {
                if service == nil { service = findService() }
                if service != nil {
                    for c: UInt32 in [0x37, 0xB7] {
                        chip = c
                        if let v = ddcRead() {
                            ddcSupported = true
                            let name = screen(for: ext)?.localizedName ?? "External Display"
                            return Status(value: v, available: true, description: "Hardware brightness (DDC) on \(name)")
                        }
                    }
                }
                ddcSupported = false
                if let v = nativeRead(ext) {
                    let name = screen(for: ext)?.localizedName ?? "External Display"
                    return Status(value: v, available: true, description: "Native display brightness on \(name)")
                }
                // External monitor doesn't support hardware brightness; try built-in Mac screen if present
                if let builtIn = builtInDisplay(), let v = nativeRead(builtIn) {
                    let extName = screen(for: ext)?.localizedName ?? "External monitor"
                    return Status(
                        value: v,
                        available: true,
                        description: "Built-in Mac display (\(extName) blocks hardware brightness — use Dark Overlay to dim it)"
                    )
                }
                return Status(
                    value: 100,
                    available: false,
                    description: "Hardware brightness unavailable for this external monitor — switch to Dark Overlay in Settings"
                )
            }
            // 2. Built-in display only
            if let builtIn = builtInDisplay(), let v = nativeRead(builtIn) {
                return Status(value: v, available: true, description: "Built-in Mac display brightness")
            }
            return Status(value: 100, available: false, description: "No controllable display found")
        }
    }

    func set(_ value: Int) {
        switch controlMode {
        case .darkOverlay:
            applyShade(value)
        case .displayBrightness:
            if let ext = externalDisplay() {
                if ddcSupported && ddcWrite(value) { return }
                if nativeWrite(ext, value: value) { return }
            }
            if let builtIn = builtInDisplay() {
                _ = nativeWrite(builtIn, value: value)
            }
        }
    }
}
