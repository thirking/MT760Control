import Foundation

public enum PhysicalKey: Int, CaseIterable, Identifiable, Sendable {
    case left, middle, right, diy, dpi, forward, back, scrollLeft, scrollRight, scrollUp, scrollDown

    public static let readBlockSize = 24
    public static let readAddresses = [PhysicalKey.left.address, PhysicalKey.back.address]

    public var id: Int { rawValue }
    public var address: UInt32 { 1536 + UInt32(rawValue * 4) }

    public var name: String {
        switch self {
        case .left: "左键"
        case .middle: "中键"
        case .right: "右键"
        case .diy: "底部 DIY 键"
        case .dpi: "DPI 键"
        case .forward: "侧键前进"
        case .back: "侧键后退"
        case .scrollLeft: "侧滚轮左滚"
        case .scrollRight: "侧滚轮右滚"
        case .scrollUp: "主滚轮上滚"
        case .scrollDown: "主滚轮下滚"
        }
    }

    public static func decodeBindings(_ bytes: [UInt8]) throws -> [KeyBinding] {
        guard bytes.count == allCases.count * 4 || bytes.count == readAddresses.count * readBlockSize else {
            throw ProtocolError.invalidLength
        }
        return try allCases.map { key in
            let start = key.rawValue * 4
            return try KeyBinding(bytes: Array(bytes[start..<(start + 4)]))
        }
    }
}

public enum KeyBinding: Equatable, Sendable {
    case key(UInt8)
    case combo(modifiers: UInt8, usage: UInt8)
    case mouse(buttons: UInt8, doubleClick: Bool)
    case media(UInt16)
    case disabled
    case dpi(UInt8)
    case verticalScroll(UInt8)
    case horizontalScroll(UInt8)
    case raw([UInt8])

    public init(bytes: [UInt8]) throws {
        guard bytes.count == 4 else { throw ProtocolError.invalidLength }
        let b2 = bytes[2]
        let b3 = bytes[3]
        switch bytes[0] {
        case 0, 1: self = .key(b2)
        case 2 where b2 != 0 && Self.validComboUsage(b3): self = .combo(modifiers: b2, usage: b3)
        case 3 where (1...31).contains(b2) && b3 <= 1: self = .mouse(buttons: b2, doubleClick: b3 == 1)
        case 4: self = .media(UInt16(b2) << 8 | UInt16(b3))
        case 7: self = .disabled
        case 8 where (1...6).contains(b2): self = .dpi(b2)
        case 11 where (1...2).contains(b2): self = .verticalScroll(b2)
        case 12 where (1...2).contains(b2): self = .horizontalScroll(b2)
        default: self = .raw(bytes)
        }
    }

    public func encoding() throws -> [UInt8] {
        switch self {
        case let .key(usage):
            return [1, 0, usage, 0]
        case let .combo(modifiers, usage) where modifiers != 0 && Self.validComboUsage(usage):
            return [2, 0, modifiers, usage]
        case let .mouse(buttons, doubleClick) where (1...31).contains(buttons):
            return [3, 0, buttons, doubleClick ? 1 : 0]
        case let .media(usage):
            return [4, 0, UInt8(usage >> 8), UInt8(truncatingIfNeeded: usage)]
        case .disabled:
            return [7, 0, 0, 0]
        case let .dpi(action) where (1...6).contains(action):
            return [8, 0, action, 0]
        case let .verticalScroll(direction) where (1...2).contains(direction):
            return [11, 0, direction, 0]
        case let .horizontalScroll(direction) where (1...2).contains(direction):
            return [12, 0, direction, 0]
        case let .raw(bytes) where bytes.count == 4:
            return bytes
        default:
            throw ProtocolError.invalidValue
        }
    }

    public static func validComboUsage(_ usage: UInt8) -> Bool {
        usage != 0 && !(0xE0...0xE7).contains(usage)
    }

    public var isPrimaryClick: Bool { self == .mouse(buttons: 1, doubleClick: false) }
}
