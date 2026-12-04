import Foundation
import IOKit.hid
import MT760Protocol

struct DeviceSnapshot: Sendable {
    let session: UUID
    let connection: Connection
    let mouseFirmware: String
    let receiverFirmware: String?
    var polling: PollingSettings
    var dpi: DPISettings
    var bindings: [KeyBinding]
}

enum DeviceDiscovery: Sendable {
    case hardware(DeviceSnapshot)
    case bluetooth(receiverPresent: Bool, usbProbeDenied: Bool)
    case idleReceiver
    case disconnected

    static let idleReceiverHint = "已检测到 2.4G 接收器，未收到鼠标响应。请确认鼠标已开启并拨至 2.4G 模式，再点击「重新检测」。"

    static func detect(bluetooth: Bool, receiverPresent: Bool,
                       probe: (Connection) throws -> DeviceSnapshot?) throws -> Self {
        var usbProbeDenied = false
        for connection in Connection.allCases {
            do {
                if let snapshot = try probe(connection) { return .hardware(snapshot) }
            } catch HIDError.access(.open, kIOReturnNotPermitted) where bluetooth {
                usbProbeDenied = true
            }
        }
        if bluetooth { return .bluetooth(receiverPresent: receiverPresent, usbProbeDenied: usbProbeDenied) }
        return receiverPresent ? .idleReceiver : .disconnected
    }
}

enum HIDDeviceKind: Equatable {
    case usb(Connection)
    case bluetooth

    init?(vendorID: Int?, productID: Int?, transport: String?, product: String?) {
        guard vendorID == Connection.vendorID else { return nil }
        if transport == "USB", let connection = Connection.allCases.first(where: { $0.productID == productID }) {
            self = .usb(connection)
        } else if productID == Connection.wired.productID,
                  transport?.localizedCaseInsensitiveContains("Bluetooth") == true || product == "Rapoo BT Mouse" {
            self = .bluetooth
        } else {
            return nil
        }
    }
}

enum HIDError: LocalizedError {
    enum Operation: String {
        case open = "打开 HID 控制接口"
        case send = "发送 Output Report 0xBA"
        case receive = "读取 Input Report 0xBA"
    }

    case disconnected
    case access(Operation, IOReturn)
    case timeout

    var errorDescription: String? {
        switch self {
        case .disconnected:
            "未找到 Rapoo MT760 控制接口，请检查 USB 连接。"
        case let .access(action, result):
            "\(action.rawValue)失败（\(String(format: "0x%08X", result))）。"
        case .timeout:
            "设备响应超时，请唤醒鼠标后重试。"
        }
    }
}

private final class HIDListener {
    let buffer: UnsafeMutablePointer<UInt8>
    let onStatus: @Sendable (UUID, LiveStatus) -> Void
    let onRemoval: @Sendable (UUID) -> Void
    let session: UUID

    init(capacity: Int, session: UUID, onStatus: @escaping @Sendable (UUID, LiveStatus) -> Void,
         onRemoval: @escaping @Sendable (UUID) -> Void) {
        buffer = .allocate(capacity: capacity)
        self.session = session
        self.onStatus = onStatus
        self.onRemoval = onRemoval
    }

    deinit { buffer.deallocate() }
}

// The queue owns the device and runs each complete transaction without interleaving.
final class HIDTransport: @unchecked Sendable {
    // kUSBHostReturnPipeStalled in IOUSBHostFamilyDefinitions.h is unavailable in Swift.
    static let usbHostPipeStalled = IOReturn(bitPattern: 0xE0005000)

    private let queue = DispatchQueue(label: "MT760Control.hid")
    private let events = DispatchQueue(label: "MT760Control.hid.events")
    private var device: IOHIDDevice?
    private var session: UUID?
    private var connection: Connection?
    private var listening = false

    deinit { close() }

    static var inputMonitoringGranted: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    func refresh(onStatus: (@Sendable (UUID, LiveStatus) -> Void)? = nil,
                 onRemoval: (@Sendable (UUID) -> Void)? = nil) async throws -> DeviceDiscovery {
        try await perform {
            self.close()
            let (interfaces, bluetooth, receiverPresent) = Self.findDevices()
            return try DeviceDiscovery.detect(bluetooth: bluetooth, receiverPresent: receiverPresent) { connection in
                guard let device = interfaces[connection] else { return nil }
                let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
                guard result == kIOReturnSuccess else { throw HIDError.access(.open, result) }
                let session = UUID()
                self.device = device
                self.connection = connection
                self.session = session

                do {
                    guard let mouse = try Self.queryMouseFirmware(for: connection, bluetooth: bluetooth, read: {
                        try Reply.firmware(self.exchange(.mouseFirmware))
                    }) else {
                        self.close()
                        return nil
                    }
                    let snapshot = try self.snapshot(session: session, connection: connection, mouse: mouse)
                    if let onStatus, let onRemoval {
                        self.listen(device, session: session, onStatus: onStatus, onRemoval: onRemoval)
                    }
                    return snapshot
                } catch {
                    self.close()
                    throw error
                }
            }
        }
    }

    static func queryMouseFirmware(for connection: Connection, bluetooth: Bool, read: () throws -> String) throws -> String? {
        let allowsNoResponse = connection == .wireless || bluetooth
        do {
            return try read()
        } catch let error as ProtocolError where allowsNoResponse &&
            [.invalidLength, .invalidData, .commandFailed].contains(error) {
            return nil
        } catch HIDError.timeout where allowsNoResponse {
            return nil
        } catch HIDError.access(.receive, usbHostPipeStalled) where connection == .wireless {
            return nil
        }
    }

    func setPolling(_ rate: PollingRate, session: UUID) async throws -> PollingSettings {
        try await perform {
            try self.checkSession(session)
            let address = PollingSettings.address
            let previous = try PollingSettings(bytes: self.read(address, PollingSettings.readCount))
            let bytes = previous.encoding(rate)
            try self.write(address, bytes)
            return try PollingSettings(bytes: bytes)
        }
    }

    func setDPI(_ draft: DPISettings, session: UUID) async throws -> DPISettings {
        try await perform {
            try self.checkSession(session)
            let address = DPISettings.listAddress
            var updated = try DPISettings(bytes: self.read(address, DPISettings.readCount))
            updated.gears = draft.gears
            updated.enabledCount = draft.enabledCount
            updated.activeGear = draft.activeGear
            let bytes = try updated.encoding()
            try self.write(address, bytes)
            return try DPISettings(bytes: bytes)
        }
    }

    func setActiveGear(_ index: Int, session: UUID) async throws -> DPISettings {
        try await perform {
            try self.checkSession(session)
            var dpi = try DPISettings(bytes: self.read(DPISettings.listAddress, DPISettings.readCount))
            guard dpi.activeGear != index else { return dpi }
            try self.write(DPISettings.activeAddress, dpi.activeEncoding(index))
            dpi.activeGear = index
            return dpi
        }
    }

    func setBinding(_ binding: KeyBinding, for key: PhysicalKey, session: UUID) async throws {
        try await perform {
            try self.checkSession(session)
            try self.write(key.address, binding.encoding())
        }
    }

    func reset(session: UUID) async throws {
        try await perform {
            try self.checkSession(session)
            _ = try self.exchange(.reset)
        }
    }

    private func perform<Value: Sendable>(_ operation: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result(catching: operation))
            }
        }
    }

    private static func findDevices() -> (interfaces: [Connection: IOHIDDevice], bluetooth: Bool, receiverPresent: Bool) {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        let matches = Connection.allCases.map { connection in
            [kIOHIDVendorIDKey: Connection.vendorID, kIOHIDProductIDKey: connection.productID]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        var interfaces: [Connection: IOHIDDevice] = [:]
        var bluetooth = false
        var receiverPresent = false
        for device in devices {
            let kind = HIDDeviceKind(
                vendorID: IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int,
                productID: IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int,
                transport: IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String,
                product: IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String
            )
            switch kind {
            case .bluetooth:
                bluetooth = true
            case .usb(let connection):
                if connection == .wireless { receiverPresent = true }
                let pairs = IOHIDDeviceGetProperty(device, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Int]] ?? []
                if pairs.contains(where: { $0[kIOHIDDeviceUsagePageKey] == 0xFF00 && $0[kIOHIDDeviceUsageKey] == 0x0E }) {
                    interfaces[connection] = device
                }
            case nil:
                break
            }
        }
        return (interfaces, bluetooth, receiverPresent)
    }

    private func listen(_ device: IOHIDDevice, session: UUID,
                        onStatus: @escaping @Sendable (UUID, LiveStatus) -> Void,
                        onRemoval: @escaping @Sendable (UUID) -> Void) {
        let maxSize = IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int ?? 64
        let capacity = max(7, maxSize)
        let listener = HIDListener(capacity: capacity, session: session, onStatus: onStatus, onRemoval: onRemoval)
        let context = Unmanaged.passUnretained(listener).toOpaque()
        IOHIDDeviceSetDispatchQueue(device, events)
        IOHIDDeviceSetCancelHandler(device) { withExtendedLifetime(listener) {} }
        IOHIDDeviceRegisterInputReportCallback(device, listener.buffer, capacity, { context, result, _, _, id, report, length in
            guard result == kIOReturnSuccess, id == LiveStatus.reportID, length >= 6, let context else { return }
            let listener = Unmanaged<HIDListener>.fromOpaque(context).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            if let status = LiveStatus(reportID: id, bytes: bytes) {
                listener.onStatus(listener.session, status)
            }
        }, context)
        IOHIDDeviceRegisterRemovalCallback(device, { context, _, _ in
            guard let context else { return }
            let listener = Unmanaged<HIDListener>.fromOpaque(context).takeUnretainedValue()
            listener.onRemoval(listener.session)
        }, context)
        IOHIDDeviceActivate(device)
        listening = true
    }

    private func close() {
        if let device {
            if listening { IOHIDDeviceCancel(device) }
            IOHIDDeviceClose(device, 0)
        }
        device = nil
        connection = nil
        session = nil
        listening = false
    }

    private func checkSession(_ expected: UUID) throws {
        guard session == expected else { throw HIDError.disconnected }
    }

    private func snapshot(session: UUID, connection: Connection, mouse: String) throws -> DeviceSnapshot {
        let receiver = connection == .wireless ? try Reply.firmware(exchange(.receiverFirmware)) : nil
        let polling = try PollingSettings(bytes: read(PollingSettings.address, PollingSettings.readCount))
        let dpi = try DPISettings(bytes: read(DPISettings.listAddress, DPISettings.readCount))
        let keys = try PhysicalKey.readAddresses.flatMap { try read($0, PhysicalKey.readBlockSize) }
        return try DeviceSnapshot(
            session: session, connection: connection, mouseFirmware: mouse, receiverFirmware: receiver,
            polling: polling, dpi: dpi, bindings: PhysicalKey.decodeBindings(keys)
        )
    }

    private func read(_ address: UInt32, _ count: Int) throws -> [UInt8] {
        try Reply.eeprom(exchange(.read(address: address, count: count)), count: count)
    }

    private func write(_ address: UInt32, _ bytes: [UInt8]) throws {
        _ = try exchange(.write(address: address, data: bytes))
    }

    private func exchange(_ command: Command) throws -> [UInt8] {
        guard let device, let connection else { throw HIDError.disconnected }
        let output = try command.outputReport(for: connection)
        let wireless = connection == .wireless
        let deadline = DispatchTime.now().uptimeNanoseconds + (wireless ? 2_500_000_000 : 1_000_000_000)

        func checkDeadline() throws {
            guard DispatchTime.now().uptimeNanoseconds < deadline else { throw HIDError.timeout }
        }

        func pause(_ milliseconds: Int) throws {
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline else { throw HIDError.timeout }
            let remaining = deadline - now
            Thread.sleep(forTimeInterval: min(Double(remaining) / 1_000_000_000, Double(milliseconds) / 1000))
            try checkDeadline()
        }

        var lastError: Error = HIDError.timeout
        for attempt in 0..<4 {
            do {
                try checkDeadline()
                let sent = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, Int(Command.outputID), output, output.count)
                guard sent == kIOReturnSuccess else { throw HIDError.access(.send, sent) }
                try pause(wireless ? 100 + 50 * attempt : 5)
                let busyRetries = wireless ? 1 : 8
                for poll in 0...busyRetries {
                    let reply = try readReply(device)
                    try checkDeadline()
                    do {
                        try Reply.checkACK(reply)
                        return reply
                    } catch ProtocolError.busy where poll < busyRetries {
                        try pause(wireless ? 150 : 20)
                    }
                }
            } catch HIDError.access(let action, let result) where result == kIOReturnNotPermitted || result == kIOReturnNoDevice {
                throw HIDError.access(action, result)
            } catch HIDError.timeout {
                throw HIDError.timeout
            } catch {
                lastError = error
            }
            if attempt < 3 { try pause(wireless ? 40 : 20) }
        }
        throw lastError
    }

    private func readReply(_ device: IOHIDDevice) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: Reply.bufferSize)
        var length = bytes.count
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeInput, Int(Reply.inputID), &bytes, &length)
        guard result == kIOReturnSuccess else { throw HIDError.access(.receive, result) }
        guard (1...bytes.count).contains(length) else { throw ProtocolError.invalidLength }
        return Array(bytes.prefix(length))
    }
}
