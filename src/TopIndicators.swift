import CoreAudio
import CoreWLAN
import Darwin
import Foundation
import IOKit.ps

// MARK: - Top Bar Live Status Indicators

final class TopIndicatorService {
    static let shared = TopIndicatorService()

    private var prevCPUInfo: processor_info_array_t?
    private var prevCPUInfoCount: mach_msg_type_number_t = 0
    private let cpuLock = NSLock()

    func read(config: TopIndicatorConfig, keepAwakeActive: Bool) -> TopIndicatorSnapshot {
        let now = Date()
        let custom = config.customLabel.trimmingCharacters(in: .whitespacesAndNewlines)

        switch config.kind {
        case .none:
            return .hidden

        case .networkDevice:
            let prefix = custom.isEmpty ? "Status" : custom
            let (state, detail) = NetworkDeviceCheck.check(host: config.networkHost)
            let text: String
            let tone: TopIndicatorTone
            switch state {
            case .online:
                text = "\(prefix) online"
                tone = .green
            case .offline:
                text = "\(prefix) offline"
                tone = .gray
            case .checking:
                text = "Checking…"
                tone = .gray
            }
            return TopIndicatorSnapshot(
                visible: true,
                text: text,
                detail: detail,
                symbol: nil,
                tone: tone,
                glow: state == .online,
                updatedAt: now
            )

        case .battery:
            return readBattery(customLabel: custom, now: now)

        case .wifi:
            return readWiFi(customLabel: custom, now: now)

        case .cpuMemory:
            return readCPUMemory(customLabel: custom, now: now)

        case .audioOutput:
            return readAudioOutput(customLabel: custom, now: now)

        case .keepAwake:
            let prefix = custom.isEmpty ? "Awake" : custom
            return TopIndicatorSnapshot(
                visible: true,
                text: keepAwakeActive ? "\(prefix) on" : "\(prefix) off",
                detail: keepAwakeActive ? "Your Mac is staying awake (click Keep Awake to turn off)" : "Normal Mac sleep schedule active",
                symbol: "cup.and.saucer.fill",
                tone: keepAwakeActive ? .orange : .gray,
                glow: keepAwakeActive,
                updatedAt: now
            )

        case .clock:
            let df = DateFormatter()
            df.dateFormat = "h:mm a"
            let timeStr = df.string(from: now)
            let fullDF = DateFormatter()
            fullDF.dateStyle = .full
            fullDF.timeStyle = .short
            let text = custom.isEmpty ? timeStr : "\(custom) \(timeStr)"
            return TopIndicatorSnapshot(
                visible: true,
                text: text,
                detail: fullDF.string(from: now),
                symbol: "clock.fill",
                tone: .blue,
                glow: false,
                updatedAt: now
            )
        }
    }

    private func readBattery(customLabel: String, now: Date) -> TopIndicatorSnapshot {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              let first = list.first,
              let desc = IOPSGetPowerSourceDescription(blob, first)?.takeUnretainedValue() as? [String: Any],
              let cur = desc[kIOPSCurrentCapacityKey as String] as? Int,
              let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int,
              maxCap > 0 else {
            return TopIndicatorSnapshot(visible: true, text: "AC Power", detail: "No battery detected (desktop Mac)", symbol: "powerplug.fill", tone: .green, glow: false, updatedAt: now)
        }
        let pct = max(0, min(100, Int((Double(cur) / Double(maxCap) * 100).rounded())))
        let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        let state = (desc[kIOPSPowerSourceStateKey as String] as? String) ?? ""
        let pluggedIn = (state == kIOPSACPowerValue as String)

        let tone: TopIndicatorTone = isCharging ? .green : (pct <= 15 ? .red : (pct <= 30 ? .yellow : .green))
        let sym = isCharging ? "bolt.fill" : (pct <= 20 ? "battery.25" : (pct <= 60 ? "battery.50" : "battery.100"))
        let prefix = customLabel.isEmpty ? "" : "\(customLabel) "
        let detail = isCharging ? "Charging (\(pct)%)" : (pluggedIn ? "Plugged in (\(pct)%)" : "On battery (\(pct)%)")
        return TopIndicatorSnapshot(
            visible: true,
            text: "\(prefix)\(pct)%",
            detail: detail,
            symbol: sym,
            tone: tone,
            glow: isCharging,
            updatedAt: now
        )
    }

    private func readWiFi(customLabel: String, now: Date) -> TopIndicatorSnapshot {
        let iface = CWWiFiClient.shared().interface()
        let powerOn = iface?.powerOn() ?? false
        let ssid = iface?.ssid()
        let rssi = iface?.rssiValue() ?? 0
        if !powerOn {
            return TopIndicatorSnapshot(visible: true, text: "Wi-Fi off", detail: "Wi-Fi is turned off", symbol: "wifi.slash", tone: .gray, glow: false, updatedAt: now)
        }
        if let name = ssid, !name.isEmpty {
            let text = customLabel.isEmpty ? name : "\(customLabel): \(name)"
            return TopIndicatorSnapshot(visible: true, text: text, detail: "Connected to \(name) (signal \(rssi) dBm)", symbol: "wifi", tone: .green, glow: true, updatedAt: now)
        }
        if iface?.wlanChannel() != nil {
            let text = customLabel.isEmpty ? "Wi-Fi on" : customLabel
            return TopIndicatorSnapshot(visible: true, text: text, detail: "Connected to Wi-Fi (signal \(rssi) dBm)", symbol: "wifi", tone: .green, glow: true, updatedAt: now)
        }
        return TopIndicatorSnapshot(visible: true, text: "Offline", detail: "Not connected to a Wi-Fi network", symbol: "wifi.exclamationmark", tone: .orange, glow: false, updatedAt: now)
    }

    private func readCPUMemory(customLabel: String, now: Date) -> TopIndicatorSnapshot {
        let cpu = sampleCPUUsage()
        let (usedGB, totalGB) = sampleMemoryGB()
        let text = customLabel.isEmpty
            ? String(format: "CPU %d%% • %.0fG", cpu, usedGB)
            : String(format: "%@ %d%%", customLabel, cpu)
        let detail = String(format: "CPU load: %d%%\nMemory used: %.1f GB of %.0f GB", cpu, usedGB, totalGB)
        let tone: TopIndicatorTone = cpu > 80 ? .red : (cpu > 50 ? .orange : .green)
        return TopIndicatorSnapshot(visible: true, text: text, detail: detail, symbol: "cpu", tone: tone, glow: false, updatedAt: now)
    }

    private func sampleCPUUsage() -> Int {
        cpuLock.lock()
        defer { cpuLock.unlock() }
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0
        let err = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCPUInfo)
        guard err == KERN_SUCCESS, let info = cpuInfo else { return 0 }

        var totalInUse: Double = 0
        var totalAll: Double = 0
        for i in 0..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            let u = Double(info[base + Int(CPU_STATE_USER)])
            let s = Double(info[base + Int(CPU_STATE_SYSTEM)])
            let n = Double(info[base + Int(CPU_STATE_NICE)])
            let idle = Double(info[base + Int(CPU_STATE_IDLE)])
            if let prev = prevCPUInfo, prevCPUInfoCount == numCPUInfo {
                let du = u - Double(prev[base + Int(CPU_STATE_USER)])
                let ds = s - Double(prev[base + Int(CPU_STATE_SYSTEM)])
                let dn = n - Double(prev[base + Int(CPU_STATE_NICE)])
                let di = idle - Double(prev[base + Int(CPU_STATE_IDLE)])
                totalInUse += max(0, du + ds + dn)
                totalAll += max(0, du + ds + dn + di)
            } else {
                totalInUse += u + s + n
                totalAll += u + s + n + idle
            }
        }
        if let prev = prevCPUInfo {
            let prevSize = vm_size_t(MemoryLayout<integer_t>.stride * Int(prevCPUInfoCount))
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prev), prevSize)
        }
        prevCPUInfo = info
        prevCPUInfoCount = numCPUInfo
        guard totalAll > 0 else { return 0 }
        return max(0, min(100, Int((totalInUse / totalAll * 100).rounded())))
    }

    private func sampleMemoryGB() -> (Double, Double) {
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let res = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard res == KERN_SUCCESS else { return (0, total) }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let usedPages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let usedGB = Double(usedPages * UInt64(pageSize)) / 1_073_741_824.0
        return (usedGB, total)
    }

    private func readAudioOutput(customLabel: String, now: Date) -> TopIndicatorSnapshot {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        guard status == noErr, deviceID != 0 else {
            return TopIndicatorSnapshot(visible: true, text: "No Audio", detail: "No default output device", symbol: "speaker.slash", tone: .gray, glow: false, updatedAt: now)
        }

        var nameRef: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let nameStatus = withUnsafeMutablePointer(to: &nameRef) { ptr in
            AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, ptr)
        }
        let fullName = (nameStatus == noErr ? (nameRef?.takeRetainedValue() as String?) : nil) ?? "Audio"

        var muted: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let hasMute = AudioObjectHasProperty(deviceID, &muteAddr)
        if hasMute {
            _ = AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muted)
        }
        let isMuted = (muted != 0)
        let shortName = fullName.count > 16 ? String(fullName.prefix(15)) + "…" : fullName
        let text = isMuted ? "Muted" : (customLabel.isEmpty ? shortName : customLabel)
        let detail = isMuted ? "\(fullName) (Muted)" : "Output: \(fullName)"
        return TopIndicatorSnapshot(
            visible: true,
            text: text,
            detail: detail,
            symbol: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
            tone: isMuted ? .red : .blue,
            glow: false,
            updatedAt: now
        )
    }
}
