import Foundation
import MT760Protocol

struct BindingChoice<Value: Hashable & Sendable>: Identifiable, Sendable {
    let value: Value
    let name: String
    var id: Value { value }

    init(_ value: Value, _ name: String) {
        self.value = value
        self.name = name
    }
}

enum BindingNames {
    static let mouse: [BindingChoice<UInt8>] = [
        .init(1, "左键"), .init(2, "右键"), .init(4, "中键"), .init(16, "前进"), .init(8, "后退"),
    ]
    static let media: [BindingChoice<UInt16>] = [
        .init(0x00CD, "播放/暂停"), .init(0x00B6, "上一曲"), .init(0x00B5, "下一曲"),
        .init(0x00E9, "音量+"), .init(0x00EA, "音量−"), .init(0x00E2, "静音"),
    ]
    static let dpi: [BindingChoice<UInt8>] = [
        .init(1, "DPI+"), .init(2, "DPI−"), .init(3, "DPI 循环"),
    ]
    static let keys: [BindingChoice<UInt8>] = {
        let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated().map {
            BindingChoice(UInt8(4 + $0.offset), String($0.element))
        }
        let digits = "1234567890".enumerated().map {
            BindingChoice(UInt8(30 + $0.offset), String($0.element))
        }
        let specialKeys: [BindingChoice<UInt8>] = [
            .init(40, "回车"), .init(41, "Esc"), .init(42, "退格"), .init(43, "Tab"), .init(44, "空格"),
            .init(73, "Insert"), .init(74, "Home"), .init(75, "Page Up"), .init(76, "Delete"),
            .init(77, "End"), .init(78, "Page Down"), .init(79, "→"), .init(80, "←"),
            .init(81, "↓"), .init(82, "↑"),
        ]
        let functionKeys = (1...12).map { BindingChoice(UInt8(57 + $0), "F\($0)") }
        return letters + digits + specialKeys + functionKeys
    }()

    static let modifiers: [BindingChoice<UInt8>] = [
        .init(1, "Control"), .init(2, "Shift"), .init(4, "Option"), .init(8, "Command"),
        .init(16, "右 Control"), .init(32, "右 Shift"), .init(64, "右 Option"), .init(128, "右 Command"),
    ]

    static func key(_ usage: UInt8) -> String {
        keys.first { $0.value == usage }?.name ?? String(format: "HID 0x%02X", usage)
    }

    static func description(_ binding: KeyBinding) -> String {
        switch binding {
        case let .key(usage):
            return key(usage)
        case let .combo(mask, usage):
            let names = modifiers.filter { mask & $0.value != 0 }.map(\.name)
            return (names + [key(usage)]).joined(separator: " + ")
        case let .mouse(mask, doubleClick):
            let buttons = mouse.filter { mask & $0.value != 0 }.map(\.name).joined(separator: " + ")
            return doubleClick ? "\(buttons)双击" : buttons
        case let .media(usage):
            return media.first { $0.value == usage }?.name ?? String(format: "多媒体 0x%04X", usage)
        case .disabled:
            return "禁用"
        case let .dpi(action):
            return dpi.first { $0.value == action }?.name ?? "DPI 动作 \(action)"
        case let .verticalScroll(direction):
            return direction == 1 ? "上滚" : "下滚"
        case let .horizontalScroll(direction):
            return direction == 1 ? "左滚" : "右滚"
        case let .raw(bytes):
            let type = String(format: "0x%02X", bytes.first ?? 0)
            let raw = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            return "类型 \(type) [\(raw)]"
        }
    }
}
