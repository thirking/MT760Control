import Foundation

public enum ProtocolError: LocalizedError, Equatable {
    case invalidLength, invalidData, invalidValue, commandFailed, busy

    public var errorDescription: String? {
        switch self {
        case .invalidLength: "数据长度无效"
        case .invalidData: "设备返回的数据无效"
        case .invalidValue: "设置值超出有效范围"
        case .commandFailed: "设备拒绝了命令"
        case .busy: "设备忙"
        }
    }
}

public enum Connection: UInt8, CaseIterable, Sendable {
    case wired = 0xFF
    case wireless = 0xA5

    public static let vendorID = 0x24AE
    public var productID: Int { self == .wired ? 0x4500 : 0x1870 }
    public var name: String { self == .wired ? "有线 USB" : "2.4G 无线" }
}

public enum Command: Sendable {
    case mouseFirmware
    case receiverFirmware
    case read(address: UInt32, count: Int)
    case write(address: UInt32, data: [UInt8])
    case reset

    public static let outputID: UInt8 = 0xBA
    public static let payloadSize = 31

    public func outputReport(for connection: Connection) throws -> [UInt8] {
        [Self.outputID] + (try payload(for: connection))
    }

    public func payload(for connection: Connection) throws -> [UInt8] {
        let prefix = connection.rawValue
        let bytes: [UInt8]
        switch self {
        case .mouseFirmware:
            bytes = [prefix, 0xA3]
        case .receiverFirmware:
            guard connection == .wireless else { throw ProtocolError.invalidValue }
            bytes = [0xB0]
        case let .read(address, count):
            bytes = try Self.eepromHeader(prefix, 0xA4, address, count)
        case let .write(address, data):
            bytes = try Self.eepromHeader(prefix, 0xA5, address, data.count) + data
        case .reset:
            bytes = [prefix, 0xAD, 0x52, 0x3D]
        }
        return bytes + Array(repeating: 0, count: Self.payloadSize - bytes.count)
    }

    private static func eepromHeader(_ prefix: UInt8, _ opcode: UInt8, _ address: UInt32, _ count: Int) throws -> [UInt8] {
        guard (1...24).contains(count) else { throw ProtocolError.invalidLength }
        let addressBytes = [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: address >> $0) }
        return [prefix, opcode, UInt8(count)] + addressBytes
    }
}

public enum Reply {
    public static let inputID: UInt8 = 0xBA
    public static let bufferSize = 31

    public static func checkACK(_ bytes: [UInt8]) throws {
        switch bytes.first {
        case 0x01: return
        case 0x02: throw ProtocolError.busy
        case 0x00: throw ProtocolError.commandFailed
        default: throw ProtocolError.invalidData
        }
    }

    public static func firmware(_ bytes: [UInt8]) throws -> String {
        try checkACK(bytes)
        guard bytes.count >= 5 else { throw ProtocolError.invalidLength }
        return try bytes[1..<5].reversed().map { byte in
            let high = byte >> 4
            let low = byte & 0x0F
            guard high < 10, low < 10 else { throw ProtocolError.invalidData }
            return String(Int(high) * 10 + Int(low))
        }.joined(separator: ".")
    }

    public static func eeprom(_ bytes: [UInt8], count: Int) throws -> [UInt8] {
        try checkACK(bytes)
        guard (1...24).contains(count), bytes.count >= 4 + count else { throw ProtocolError.invalidLength }
        return Array(bytes[4..<(4 + count)])
    }
}

public enum PollingRate: UInt8, CaseIterable, Sendable {
    case hz125 = 8
    case hz250 = 4
    case hz500 = 2
    case hz1000 = 1

    public var hz: Int { 1000 / Int(rawValue) }
    public var label: String { "\(hz) Hz" }
}

public struct PollingSettings: Equatable, Sendable {
    public static let address: UInt32 = 1584
    public static let readCount = 8

    public var wired: PollingRate? { Self.decode(wiredCode) }
    public var wireless: PollingRate? { Self.decode(wirelessCode) }
    public let wiredCode: UInt8
    public let wirelessCode: UInt8
    private let reserved: [UInt8]

    public init(bytes: [UInt8]) throws {
        guard bytes.count >= 4 else { throw ProtocolError.invalidLength }
        wiredCode = bytes[0]
        wirelessCode = bytes[1]
        reserved = Array(bytes[2..<4])
    }

    public func rate(for connection: Connection) -> PollingRate? {
        connection == .wired ? wired : wireless
    }

    public func encoding(_ rate: PollingRate) -> [UInt8] {
        [rate.rawValue, rate.rawValue] + reserved
    }

    private static func decode(_ code: UInt8) -> PollingRate? {
        switch code {
        case 132, 130, 129: PollingRate(rawValue: code & 0x7F)
        default: PollingRate(rawValue: code)
        }
    }
}

public struct DPISettings: Equatable, Sendable {
    public static let listAddress: UInt32 = 1592
    public static let activeAddress: UInt32 = 1608
    public static let readCount = 24
    public static let gearCount = 7
    public static let range = 50...4000
    public static let step = 50

    public var gears: [Int]
    public var enabledCount: Int
    public var activeGear: Int
    private let tail: [UInt8]

    public init(bytes: [UInt8]) throws {
        guard bytes.count >= 20 else { throw ProtocolError.invalidLength }
        enabledCount = Int(bytes[14]) + 1
        activeGear = Int(bytes[16])
        guard (1...Self.gearCount).contains(enabledCount), (0..<Self.gearCount).contains(activeGear) else {
            throw ProtocolError.invalidData
        }
        gears = stride(from: 0, to: 14, by: 2).map { offset in
            (Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)) * Self.step
        }
        tail = Array(bytes[17..<20])
    }

    public func encoding() throws -> [UInt8] {
        guard gears.count == Self.gearCount, (1...Self.gearCount).contains(enabledCount),
              (0..<enabledCount).contains(activeGear) else { throw ProtocolError.invalidValue }

        var bytes: [UInt8] = []
        for (index, dpi) in gears.enumerated() {
            let value = index < enabledCount ? dpi : Self.step
            guard Self.range.contains(value), value.isMultiple(of: Self.step) else {
                throw ProtocolError.invalidValue
            }
            let raw = UInt16(value / Self.step)
            bytes += [UInt8(truncatingIfNeeded: raw), UInt8(raw >> 8)]
        }
        return bytes + [UInt8(enabledCount - 1), 0, UInt8(activeGear)] + tail
    }

    public func activeEncoding(_ index: Int) throws -> [UInt8] {
        guard (0..<enabledCount).contains(index), (0..<Self.gearCount).contains(index) else {
            throw ProtocolError.invalidValue
        }
        return [UInt8(index)] + tail
    }
}

public struct LiveStatus: Equatable, Sendable {
    public static let reportID: UInt8 = 0xBB
    public let modeRaw: UInt8
    public let dpi: Int
    public let batteryPercent: Int?

    public init?(reportID: UInt32, bytes: [UInt8]) {
        guard reportID == Self.reportID else { return nil }
        let payload = bytes.first == Self.reportID ? Array(bytes.dropFirst()) : bytes
        guard payload.count >= 6, payload[0] == 0xB0 else { return nil }
        modeRaw = payload[1]
        dpi = Int(payload[2]) | (Int(payload[3]) << 8)
        batteryPercent = payload[4] == 1 && payload[5] <= 100 ? Int(payload[5]) : nil
    }
}
