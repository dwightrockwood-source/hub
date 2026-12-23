import Foundation
import Darwin

// MARK: - Local network status checker (is another computer on your network online?)

enum NetworkDeviceCheck {
    static func defaultGateway() -> String? {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/sbin/route")
        p.arguments = ["-n", "get", "default"]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") where line.contains("gateway:") {
            let g = line.split(separator: ":").last!.trimmingCharacters(in: .whitespaces)
            if g.split(separator: ".").count == 4 { return g }
        }
        return nil
    }

    static func isIPv4(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil }
    }

    static func dnsA(_ name: String, server: String, timeout: TimeInterval = 2) -> String? {
        var q = Data([0x4d, 0x21, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0])
        for label in name.split(separator: ".") {
            let b = Array(label.utf8); q.append(UInt8(b.count)); q.append(contentsOf: b)
        }
        q.append(0); q.append(contentsOf: [0, 1, 0, 1])
        let fd = socket(AF_INET, SOCK_DGRAM, 0); guard fd >= 0 else { return nil }
        defer { close(fd) }
        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var addr = sockaddr_in(); addr.sin_family = sa_family_t(AF_INET); addr.sin_port = UInt16(53).bigEndian
        guard inet_pton(AF_INET, server, &addr.sin_addr) == 1 else { return nil }
        let sent = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                q.withUnsafeBytes { sendto(fd, $0.baseAddress, q.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
        }
        guard sent > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: 1500)
        let n = recv(fd, &buf, buf.count, 0)
        guard n > 12, buf[0] == 0x4d, buf[1] == 0x21 else { return nil }
        let qd = Int(buf[4]) << 8 | Int(buf[5]), an = Int(buf[6]) << 8 | Int(buf[7])
        var i = 12
        func skipName() {
            while i < n {
                let l = Int(buf[i])
                if l == 0 { i += 1; return }
                if l & 0xc0 == 0xc0 { i += 2; return }
                i += 1 + l
            }
        }
        for _ in 0..<qd { skipName(); i += 4 }
        for _ in 0..<an {
            skipName()
            guard i + 10 <= n else { return nil }
            let type = Int(buf[i]) << 8 | Int(buf[i+1])
            let rdlen = Int(buf[i+8]) << 8 | Int(buf[i+9])
            i += 10
            if type == 1 && rdlen == 4 && i + 4 <= n {
                return "\(buf[i]).\(buf[i+1]).\(buf[i+2]).\(buf[i+3])"
            }
            i += rdlen
        }
        return nil
    }

    static func systemResolve(_ name: String) -> String? {
        var hints = addrinfo(); hints.ai_family = AF_INET; hints.ai_socktype = SOCK_STREAM
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(name, nil, &hints, &res) == 0, let r = res else { return nil }
        defer { freeaddrinfo(res) }
        var sin = r.pointee.ai_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        inet_ntop(AF_INET, &sin.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN))
        return String(cString: buf)
    }

    static func nudgeARP(_ ip: String) {
        let fd = socket(AF_INET, SOCK_DGRAM, 0); guard fd >= 0 else { return }
        defer { close(fd) }
        var addr = sockaddr_in(); addr.sin_family = sa_family_t(AF_INET); addr.sin_port = UInt16(9).bigEndian
        inet_pton(AF_INET, ip, &addr.sin_addr)
        var byte: UInt8 = 0
        _ = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                sendto(fd, &byte, 1, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }

    static func arpMAC(_ ip: String) -> String? {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        p.arguments = ["-n", ip]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        let out = String(decoding: data, as: UTF8.self)
        if out.contains("incomplete") || out.contains("no entry") { return nil }
        guard let r = out.range(of: " at ") else { return nil }
        let mac = out[r.upperBound...].split(separator: " ").first.map(String.init) ?? ""
        return mac.contains(":") ? mac : nil
    }

    static func pingOK(_ ip: String) -> Bool {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/sbin/ping")
        p.arguments = ["-c", "1", "-t", "1", ip]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    static func check(host: String) -> (StatusDotState, String) {
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return (.offline, "No computer name set") }
        let ip: String?
        if isIPv4(host) {
            ip = host
        } else {
            let gw = defaultGateway()
            ip = (gw.flatMap { dnsA(host, server: $0) }) ?? systemResolve(host) ?? systemResolve(host + ".local")
        }
        guard let ip = ip else {
            return (.offline, "Couldn't find \(host) on this Wi-Fi")
        }
        for _ in 0..<2 {
            nudgeARP(ip)
            usleep(700_000)
            if arpMAC(ip) != nil { return (.online, "\(host) is on the network at \(ip)") }
        }
        if pingOK(ip) { return (.online, "\(host) is on the network at \(ip)") }
        return (.offline, "\(host) (\(ip)) didn't answer")
    }
}
