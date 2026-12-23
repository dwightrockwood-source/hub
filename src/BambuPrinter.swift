import Foundation
import Network
import Security

// MARK: - Configuration

struct BambuPrinterConfig: Codable, Equatable {
    var enabled: Bool = false
    var onlyShowWhenPrinting: Bool = false
    var name: String = "Bambu Printer"
    var ip: String = ""
    var serial: String = ""
    var accessCode: String = ""

    var trimmedIP: String { ip.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedSerial: String { serial.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedAccessCode: String { accessCode.trimmingCharacters(in: .whitespacesAndNewlines) }
    var displayName: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Bambu Printer" : t
    }

    var isConfigured: Bool {
        !trimmedIP.isEmpty && !trimmedSerial.isEmpty && !trimmedAccessCode.isEmpty
    }

    /// Returns a copy with the LAN access code stripped so exported configs never leak credentials.
    func sanitizedForExport() -> BambuPrinterConfig {
        var copy = self
        copy.accessCode = ""
        return copy
    }
}

// MARK: - Live Snapshot & Delta State Merging

enum BambuConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

enum BambuPrintPhase: String, Equatable {
    case idle
    case prepare
    case running
    case pause
    case finish
    case failed
    case unknown

    init(gcodeState: String) {
        switch gcodeState.uppercased() {
        case "IDLE": self = .idle
        case "PREPARE": self = .prepare
        case "RUNNING": self = .running
        case "PAUSE": self = .pause
        case "FINISH": self = .finish
        case "FAILED": self = .failed
        default: self = .unknown
        }
    }
}

struct BambuPrinterSnapshot: Equatable {
    var connection: BambuConnectionState = .disconnected
    var phase: BambuPrintPhase = .idle
    var percent: Int = 0
    var remainingMinutes: Int? = nil
    var jobName: String = ""
    var layerNum: Int? = nil
    var totalLayerNum: Int? = nil
    var nozzleTemp: Double? = nil
    var bedTemp: Double? = nil
    var lastUpdated: Date? = nil

    var isActivelyPrintingOrPaused: Bool {
        phase == .running || phase == .pause || phase == .prepare
    }

    func shouldShowInPanel(config: BambuPrinterConfig) -> Bool {
        guard config.enabled else { return false }
        if !config.onlyShowWhenPrinting { return true }
        return phase == .running || phase == .pause || phase == .prepare || phase == .finish
    }

    var statusBadgeText: String {
        switch connection {
        case .connecting:
            return "Connecting…"
        case .disconnected, .failed:
            return "Offline"
        case .connected:
            switch phase {
            case .running: return "Printing"
            case .pause: return "Paused"
            case .finish: return "Finished"
            case .prepare: return "Preparing"
            case .failed: return "Failed"
            case .idle, .unknown: return "Idle"
            }
        }
    }

    var formattedRemainingTime: String? {
        guard let mins = remainingMinutes, mins >= 0 else { return nil }
        if mins == 0 { return "<1m left" }
        let h = mins / 60
        let m = mins % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m left" }
        if h > 0 { return "\(h)h left" }
        return "\(m)m left"
    }

    var formattedLayerText: String? {
        guard let total = totalLayerNum, total > 0 else { return nil }
        let cur = max(0, layerNum ?? 0)
        return "Layer \(cur)/\(total)"
    }

    var formattedTempsText: String? {
        var parts: [String] = []
        if let n = nozzleTemp { parts.append("Nozzle \(Int(n.rounded()))°") }
        if let b = bedTemp { parts.append("Bed \(Int(b.rounded()))°") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var summaryForTest: String {
        switch phase {
        case .running:
            var s = "Connected · Printing \(percent)%"
            if let t = formattedRemainingTime { s += " (\(t))" }
            return s
        case .pause:
            return "Connected · Paused at \(percent)%"
        case .finish:
            return "Connected · Finished (100%)"
        case .prepare:
            return "Connected · Preparing"
        case .failed:
            return "Connected · Print Failed"
        case .idle, .unknown:
            if let temps = formattedTempsText {
                return "Connected · Idle (\(temps))"
            }
            return "Connected · Idle"
        }
    }

    /// Incrementally merges a Bambu MQTT JSON report payload into the current snapshot.
    /// Returns true if the payload contained a valid `print` object.
    @discardableResult
    mutating func applyReportPayload(_ jsonData: Data, now: Date = Date()) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let printObj = root["print"] as? [String: Any] else {
            return false
        }

        if let pct = Self.parseInt(printObj["mc_percent"]) {
            percent = min(100, max(0, pct))
        }
        if let rem = Self.parseInt(printObj["mc_remaining_time"]) {
            remainingMinutes = max(0, rem)
        }
        if let stateStr = printObj["gcode_state"] as? String, !stateStr.isEmpty {
            let newPhase = BambuPrintPhase(gcodeState: stateStr)
            if newPhase != .unknown || phase == .unknown {
                phase = newPhase
            }
        }
        if let subtask = printObj["subtask_name"] as? String {
            let clean = subtask.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                jobName = clean
            } else if phase == .idle {
                jobName = ""
            }
        } else if jobName.isEmpty, let gcodeFile = printObj["gcode_file"] as? String {
            let cleaned = Self.cleanGcodeFilename(gcodeFile)
            if !cleaned.isEmpty {
                jobName = cleaned
            }
        }
        if let layer = Self.parseInt(printObj["layer_num"]) {
            layerNum = max(0, layer)
        }
        if let total = Self.parseInt(printObj["total_layer_num"]) {
            totalLayerNum = max(0, total)
        }
        if let nozzle = Self.parseDouble(printObj["nozzle_temper"]) {
            nozzleTemp = nozzle
        }
        if let bed = Self.parseDouble(printObj["bed_temper"]) {
            bedTemp = bed
        }

        lastUpdated = now
        return true
    }

    private static func parseInt(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d.rounded()) }
        if let n = value as? NSNumber { return n.intValue }
        if let s = value as? String { return Int(s) }
        return nil
    }

    private static func parseDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }

    static func cleanGcodeFilename(_ raw: String) -> String {
        let base = (raw as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return "" }
        var name = base
        for ext in [".gcode.3mf", ".gcode", ".3mf"] {
            if name.lowercased().hasSuffix(ext) {
                name = String(name.dropLast(ext.count))
                break
            }
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Pure MQTT 3.1.1 Packet Codec (Zero External Dependencies)

enum MQTTPacketCodec {
    enum DecodedPacket: Equatable {
        case connack(sessionPresent: Bool, returnCode: UInt8)
        case suback(packetId: UInt16, returnCodes: [UInt8])
        case publish(topic: String, payload: Data, qos: UInt8, packetId: UInt16?)
        case pingresp
        case other(packetType: UInt8)
    }

    static func encodeRemainingLength(_ length: Int) -> Data {
        var value = max(0, length)
        var out = Data()
        repeat {
            var encodedByte = UInt8(value % 128)
            value /= 128
            if value > 0 {
                encodedByte |= 0x80
            }
            out.append(encodedByte)
        } while value > 0
        return out
    }

    /// Decodes an MQTT variable-length integer starting at `offset`.
    /// Returns nil if more bytes are needed; returns (-1, 0) if malformed (>4 bytes).
    static func decodeRemainingLength(_ data: Data, offset: Int) -> (length: Int, bytesConsumed: Int)? {
        var multiplier = 1
        var value = 0
        var consumed = 0
        while true {
            let idx = offset + consumed
            guard idx < data.count else { return nil }
            let encodedByte = data[data.index(data.startIndex, offsetBy: idx)]
            consumed += 1
            value += Int(encodedByte & 0x7F) * multiplier
            if (encodedByte & 0x80) == 0 {
                return (value, consumed)
            }
            if consumed >= 4 {
                return (-1, consumed)
            }
            multiplier *= 128
        }
    }

    static func encodeUTF8String(_ string: String) -> Data {
        let utf8 = Data(string.utf8)
        let len = UInt16(min(utf8.count, Int(UInt16.max)))
        var out = Data(capacity: 2 + Int(len))
        out.append(UInt8((len >> 8) & 0xFF))
        out.append(UInt8(len & 0xFF))
        out.append(utf8.prefix(Int(len)))
        return out
    }

    static func encodeConnect(clientId: String, username: String, password: String, keepAlive: UInt16 = 30) -> Data {
        var variableHeader = Data()
        variableHeader.append(encodeUTF8String("MQTT"))
        variableHeader.append(0x04) // MQTT 3.1.1
        variableHeader.append(0xC2) // Username (0x80) | Password (0x40) | CleanSession (0x02)
        variableHeader.append(UInt8((keepAlive >> 8) & 0xFF))
        variableHeader.append(UInt8(keepAlive & 0xFF))

        var payload = Data()
        payload.append(encodeUTF8String(clientId))
        payload.append(encodeUTF8String(username))
        payload.append(encodeUTF8String(password))

        let body = variableHeader + payload
        var packet = Data([0x10])
        packet.append(encodeRemainingLength(body.count))
        packet.append(body)
        return packet
    }

    static func encodeSubscribe(packetId: UInt16, topic: String, qos: UInt8 = 0) -> Data {
        var body = Data()
        body.append(UInt8((packetId >> 8) & 0xFF))
        body.append(UInt8(packetId & 0xFF))
        body.append(encodeUTF8String(topic))
        body.append(qos & 0x03)

        var packet = Data([0x82])
        packet.append(encodeRemainingLength(body.count))
        packet.append(body)
        return packet
    }

    static func encodePublish(topic: String, payload: Data) -> Data {
        var body = encodeUTF8String(topic)
        body.append(payload)

        var packet = Data([0x30]) // PUBLISH QoS 0
        packet.append(encodeRemainingLength(body.count))
        packet.append(body)
        return packet
    }

    static func encodePubAck(packetId: UInt16) -> Data {
        Data([0x40, 0x02, UInt8((packetId >> 8) & 0xFF), UInt8(packetId & 0xFF)])
    }

    static func encodePingReq() -> Data {
        Data([0xC0, 0x00])
    }

    static func encodeDisconnect() -> Data {
        Data([0xE0, 0x00])
    }

    /// Consumes and decodes the next complete MQTT packet from `buffer`, or returns nil if incomplete.
    static func decodeNextPacket(from buffer: inout Data) -> DecodedPacket? {
        guard buffer.count >= 2 else { return nil }
        let start = buffer.startIndex
        let headerByte = buffer[start]
        let packetType = (headerByte >> 4) & 0x0F
        let flags = headerByte & 0x0F

        guard let (remainingLength, lenBytes) = decodeRemainingLength(buffer, offset: 1) else {
            return nil
        }
        if remainingLength < 0 {
            // Malformed remaining length — drop buffer to recover
            buffer.removeAll()
            return nil
        }

        let totalLength = 1 + lenBytes + remainingLength
        guard buffer.count >= totalLength else {
            return nil
        }

        let bodyStart = buffer.index(start, offsetBy: 1 + lenBytes)
        let bodyEnd = buffer.index(start, offsetBy: totalLength)
        let body = Data(buffer[bodyStart..<bodyEnd])
        buffer.removeFirst(totalLength)

        switch packetType {
        case 2: // CONNACK
            guard body.count >= 2 else { return .other(packetType: packetType) }
            let sessionPresent = (body[0] & 0x01) != 0
            let returnCode = body[1]
            return .connack(sessionPresent: sessionPresent, returnCode: returnCode)

        case 9: // SUBACK
            guard body.count >= 2 else { return .other(packetType: packetType) }
            let pid = (UInt16(body[0]) << 8) | UInt16(body[1])
            let codes = Array(body.dropFirst(2))
            return .suback(packetId: pid, returnCodes: codes)

        case 3: // PUBLISH
            guard body.count >= 2 else { return .other(packetType: packetType) }
            let topicLen = Int((UInt16(body[0]) << 8) | UInt16(body[1]))
            guard body.count >= 2 + topicLen else { return .other(packetType: packetType) }
            let topicData = body.subdata(in: 2..<(2 + topicLen))
            let topic = String(data: topicData, encoding: .utf8) ?? ""
            var cursor = 2 + topicLen
            let qos = (flags >> 1) & 0x03
            var pid: UInt16? = nil
            if qos > 0 {
                guard body.count >= cursor + 2 else { return .other(packetType: packetType) }
                pid = (UInt16(body[cursor]) << 8) | UInt16(body[cursor + 1])
                cursor += 2
            }
            let payload = cursor <= body.count ? body.subdata(in: cursor..<body.count) : Data()
            return .publish(topic: topic, payload: payload, qos: qos, packetId: pid)

        case 13: // PINGRESP
            return .pingresp

        default:
            return .other(packetType: packetType)
        }
    }

    static func connackErrorDescription(_ code: UInt8) -> String {
        switch code {
        case 1: return "Unsupported MQTT protocol version"
        case 2: return "Client identifier rejected"
        case 3: return "Printer MQTT service unavailable"
        case 4, 5: return "Bad access code or unauthorized"
        default: return "Broker refused connection (code \(code))"
        }
    }
}

// MARK: - Native TLS MQTT Client (Network.framework, Port 8883)

final class BambuMQTTClient {
    private let ip: String
    private let serial: String
    private let accessCode: String
    private let queue: DispatchQueue
    private var connection: NWConnection?
    private var receiveBuffer = Data()
    private var pingTimer: DispatchSourceTimer?
    private var awaitingPingResp = false
    private var stopped = false
    private var nextPacketId: UInt16 = 1

    var onConnected: (() -> Void)?
    var onReportPayload: ((Data) -> Void)?
    var onDisconnected: ((String?) -> Void)?

    init(ip: String, serial: String, accessCode: String, queue: DispatchQueue = DispatchQueue(label: "com.codie.quicklaunch.bambu.mqtt")) {
        self.ip = ip
        self.serial = serial
        self.accessCode = accessCode
        self.queue = queue
    }

    func start() {
        queue.async { [weak self] in
            self?.openConnection()
        }
    }

    func sendPushAll() {
        queue.async { [weak self] in
            guard let self = self, !self.stopped, let conn = self.connection else { return }
            let topic = "device/\(self.serial)/request"
            let payload = Data(#"{"pushing":{"sequence_id":"0","command":"pushall"}}"#.utf8)
            let packet = MQTTPacketCodec.encodePublish(topic: topic, payload: payload)
            conn.send(content: packet, completion: .idempotent)
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.teardown(notifyError: nil, sendDisconnect: true)
        }
    }

    private func openConnection() {
        guard !stopped else { return }
        let tlsOptions = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(
            tlsOptions.securityProtocolOptions,
            { _, _, complete in
                // Bambu Lab LAN Only Mode uses a self-signed certificate on port 8883.
                complete(true)
            },
            queue
        )

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.connectionTimeout = 8

        let params = NWParameters(tls: tlsOptions, tcp: tcpOptions)
        guard let port = NWEndpoint.Port(rawValue: 8883) else {
            teardown(notifyError: "Invalid port", sendDisconnect: false)
            return
        }

        let conn = NWConnection(host: NWEndpoint.Host(ip), port: port, using: params)
        self.connection = conn

        conn.stateUpdateHandler = { [weak self] state in
            guard let self = self, !self.stopped else { return }
            switch state {
            case .ready:
                self.sendConnect()
                self.receiveLoop()
            case .waiting(let err):
                self.teardown(notifyError: "Unreachable (\(err.localizedDescription))", sendDisconnect: false)
            case .failed(let err):
                self.teardown(notifyError: err.localizedDescription, sendDisconnect: false)
            case .cancelled:
                break
            default:
                break
            }
        }
        conn.start(queue: queue)
    }

    private func sendConnect() {
        guard let conn = connection, !stopped else { return }
        let clientId = "hub-\(UUID().uuidString.prefix(8).lowercased())"
        let packet = MQTTPacketCodec.encodeConnect(
            clientId: clientId,
            username: "bblp",
            password: accessCode,
            keepAlive: 30
        )
        conn.send(content: packet, completion: .contentProcessed { [weak self] err in
            if let err = err {
                self?.teardown(notifyError: err.localizedDescription, sendDisconnect: false)
            }
        })
    }

    private func receiveLoop() {
        guard let conn = connection, !stopped else { return }
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self, !self.stopped else { return }
            if let data = data, !data.isEmpty {
                self.receiveBuffer.append(data)
                self.processBuffer()
            }
            if let error = error {
                self.teardown(notifyError: error.localizedDescription, sendDisconnect: false)
                return
            }
            if isComplete {
                self.teardown(notifyError: "Connection closed by printer", sendDisconnect: false)
                return
            }
            self.receiveLoop()
        }
    }

    private func processBuffer() {
        while let packet = MQTTPacketCodec.decodeNextPacket(from: &receiveBuffer) {
            switch packet {
            case .connack(_, let returnCode):
                if returnCode == 0 {
                    subscribeAndPushAll()
                    startPingTimer()
                    onConnected?()
                } else {
                    teardown(notifyError: MQTTPacketCodec.connackErrorDescription(returnCode), sendDisconnect: false)
                    return
                }
            case .publish(_, let payload, let qos, let pid):
                if qos == 1, let pid = pid {
                    connection?.send(content: MQTTPacketCodec.encodePubAck(packetId: pid), completion: .idempotent)
                }
                onReportPayload?(payload)
            case .pingresp:
                awaitingPingResp = false
            case .suback, .other:
                break
            }
        }
    }

    private func subscribeAndPushAll() {
        guard let conn = connection, !stopped else { return }
        let pid = nextPacketId
        nextPacketId = nextPacketId == UInt16.max ? 1 : nextPacketId + 1
        let subTopic = "device/\(serial)/report"
        let subPacket = MQTTPacketCodec.encodeSubscribe(packetId: pid, topic: subTopic, qos: 0)
        conn.send(content: subPacket, completion: .contentProcessed { [weak self] err in
            guard let self = self, !self.stopped else { return }
            if let err = err {
                self.teardown(notifyError: err.localizedDescription, sendDisconnect: false)
                return
            }
            let reqTopic = "device/\(self.serial)/request"
            let payload = Data(#"{"pushing":{"sequence_id":"0","command":"pushall"}}"#.utf8)
            let pubPacket = MQTTPacketCodec.encodePublish(topic: reqTopic, payload: payload)
            conn.send(content: pubPacket, completion: .idempotent)
        })
    }

    private func startPingTimer() {
        pingTimer?.cancel()
        awaitingPingResp = false
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 25, repeating: 25)
        t.setEventHandler { [weak self] in
            guard let self = self, !self.stopped, let conn = self.connection else { return }
            if self.awaitingPingResp {
                self.teardown(notifyError: "Printer keepalive timed out", sendDisconnect: false)
                return
            }
            self.awaitingPingResp = true
            conn.send(content: MQTTPacketCodec.encodePingReq(), completion: .idempotent)
        }
        pingTimer = t
        t.resume()
    }

    private func teardown(notifyError: String?, sendDisconnect: Bool) {
        guard !stopped else { return }
        stopped = true
        pingTimer?.cancel()
        pingTimer = nil
        if let conn = connection {
            connection = nil
            if sendDisconnect {
                conn.send(content: MQTTPacketCodec.encodeDisconnect(), completion: .contentProcessed { _ in
                    conn.cancel()
                })
            } else {
                conn.cancel()
            }
        }
        if let err = notifyError {
            onDisconnected?(err)
        }
    }
}

// MARK: - Persistent Connection Manager + Settings Test Helper

final class BambuPrinterManager {
    private let queue = DispatchQueue(label: "com.codie.quicklaunch.bambu.manager")
    private var config = BambuPrinterConfig()
    private var snapshot = BambuPrinterSnapshot()
    private var client: BambuMQTTClient?
    private var reconnectWork: DispatchWorkItem?
    private var reconnectAttempts = 0

    var onSnapshot: ((BambuPrinterSnapshot) -> Void)?

    func configure(_ newConfig: BambuPrinterConfig) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let connectionChanged =
                self.config.enabled != newConfig.enabled ||
                self.config.trimmedIP != newConfig.trimmedIP ||
                self.config.trimmedSerial != newConfig.trimmedSerial ||
                self.config.trimmedAccessCode != newConfig.trimmedAccessCode
            self.config = newConfig

            if !newConfig.enabled || !newConfig.isConfigured {
                self.disconnectInternal(resetState: true)
                return
            }
            if connectionChanged || self.client == nil {
                self.reconnectAttempts = 0
                self.connectInternal(resetFields: connectionChanged)
            }
        }
    }

    func refreshNow() {
        queue.async { [weak self] in
            guard let self = self, self.config.enabled, self.config.isConfigured else { return }
            if let client = self.client, self.snapshot.connection.isConnected {
                client.sendPushAll()
            } else {
                self.reconnectAttempts = 0
                self.connectInternal(resetFields: false)
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.disconnectInternal(resetState: false)
        }
    }

    private func disconnectInternal(resetState: Bool) {
        reconnectWork?.cancel()
        reconnectWork = nil
        client?.stop()
        client = nil
        if resetState {
            snapshot = BambuPrinterSnapshot()
        } else {
            snapshot.connection = .disconnected
        }
        emitSnapshot()
    }

    private func connectInternal(resetFields: Bool) {
        reconnectWork?.cancel()
        reconnectWork = nil
        client?.stop()
        client = nil

        if resetFields {
            snapshot = BambuPrinterSnapshot()
        }
        snapshot.connection = .connecting
        emitSnapshot()

        let c = BambuMQTTClient(
            ip: config.trimmedIP,
            serial: config.trimmedSerial,
            accessCode: config.trimmedAccessCode
        )
        c.onConnected = { [weak self] in
            self?.queue.async {
                guard let self = self, self.client === c else { return }
                self.reconnectAttempts = 0
                self.snapshot.connection = .connected
                self.emitSnapshot()
            }
        }
        c.onReportPayload = { [weak self] payload in
            self?.queue.async {
                guard let self = self, self.client === c else { return }
                if self.snapshot.applyReportPayload(payload) {
                    self.snapshot.connection = .connected
                    self.emitSnapshot()
                }
            }
        }
        c.onDisconnected = { [weak self] reason in
            self?.queue.async {
                guard let self = self, self.client === c else { return }
                self.client = nil
                self.snapshot.connection = .failed(reason ?? "Offline")
                self.emitSnapshot()
                self.scheduleReconnect()
            }
        }
        client = c
        c.start()
    }

    private func scheduleReconnect() {
        guard config.enabled, config.isConfigured else { return }
        reconnectWork?.cancel()
        let delays: [TimeInterval] = [5, 10, 20, 30]
        let delay = delays[min(reconnectAttempts, delays.count - 1)]
        reconnectAttempts += 1
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.config.enabled, self.config.isConfigured else { return }
            self.connectInternal(resetFields: false)
        }
        reconnectWork = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func emitSnapshot() {
        let snap = snapshot
        onSnapshot?(snap)
    }

    /// One-shot connection test used by Settings ("Test Connection").
    static func testConnection(config: BambuPrinterConfig, completion: @escaping (Bool, String) -> Void) {
        guard config.isConfigured else {
            DispatchQueue.main.async {
                completion(false, "Enter IP address, serial number, and access code first.")
            }
            return
        }

        let testQueue = DispatchQueue(label: "com.codie.quicklaunch.bambu.test")
        let client = BambuMQTTClient(
            ip: config.trimmedIP,
            serial: config.trimmedSerial,
            accessCode: config.trimmedAccessCode,
            queue: testQueue
        )

        var finished = false
        var connected = false
        var snap = BambuPrinterSnapshot()

        let finish: (Bool, String) -> Void = { ok, msg in
            guard !finished else { return }
            finished = true
            client.stop()
            DispatchQueue.main.async {
                completion(ok, msg)
            }
        }

        client.onConnected = {
            connected = true
            snap.connection = .connected
            // Wait briefly for the pushall report so we can display live printer state.
            testQueue.asyncAfter(deadline: .now() + 2.5) {
                finish(true, snap.lastUpdated != nil ? snap.summaryForTest : "Connected")
            }
        }

        client.onReportPayload = { data in
            if snap.applyReportPayload(data) {
                // Once we have a report with phase or temps, return immediately.
                if snap.lastUpdated != nil {
                    finish(true, snap.summaryForTest)
                }
            }
        }

        client.onDisconnected = { reason in
            if !connected {
                finish(false, reason ?? "Could not reach printer")
            }
        }

        // Overall 8-second timeout
        testQueue.asyncAfter(deadline: .now() + 8.0) {
            if connected {
                finish(true, snap.lastUpdated != nil ? snap.summaryForTest : "Connected")
            } else {
                finish(false, "Timed out connecting to \(config.trimmedIP):8883")
            }
        }

        client.start()
    }
}
