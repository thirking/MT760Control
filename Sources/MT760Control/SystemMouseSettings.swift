import Foundation
import IOKit.hid
import IOKit.hidsystem

struct SystemMouseSettings {
    static let trackingRange = 0.0...3.0
    static let scrollRange = 0.0...1.0
    static let trackingPresets = [0.0, 0.125, 0.5, 0.6875, 0.875, 1.0, 1.5, 2.0, 2.5, 3.0]
    static let defaultTracking = 0.6875
    static let defaultScroll = 0.3125

    let tracking: Double
    let pointerAcceleration: Bool
    let scroll: Double

    init(tracking: Any?, linear: Any?, scroll: Any?) {
        self.tracking = Self.speed(tracking, in: Self.trackingRange, fallback: Self.defaultTracking)
        self.scroll = Self.speed(scroll, in: Self.scrollRange, fallback: Self.defaultScroll)
        if let string = linear as? String {
            pointerAcceleration = !["1", "true", "yes"].contains(string.lowercased())
        } else {
            pointerAcceleration = !((linear as? NSNumber)?.boolValue ?? false)
        }
    }

    private static func speed(_ value: Any?, in range: ClosedRange<Double>, fallback: Double) -> Double {
        let number: Double?
        if let string = value as? String {
            number = Double(string)
        } else if let native = value as? NSNumber, CFGetTypeID(native) != CFBooleanGetTypeID() {
            number = native.doubleValue
        } else {
            number = nil
        }
        guard let number, number.isFinite else { return fallback }
        return min(max(number, range.lowerBound), range.upperBound)
    }
}

enum SystemMouseSetting: String {
    case tracking = "com.apple.mouse.scaling"
    case pointerAcceleration = "com.apple.mouse.linear"
    case scroll = "com.apple.scrollwheel.scaling"

    func preference(forSpeed value: Double) -> NSNumber? {
        let range: ClosedRange<Double>
        switch self {
        case .tracking: range = SystemMouseSettings.trackingRange
        case .scroll: range = SystemMouseSettings.scrollRange
        case .pointerAcceleration: return nil
        }
        guard value.isFinite, range.contains(value) else { return nil }
        return NSNumber(value: value)
    }

    static func linearPreference(acceleration: Bool) -> NSNumber {
        NSNumber(value: !acceleration)
    }

    var hidKey: CFString {
        switch self {
        case .tracking: kIOHIDMouseAccelerationType as CFString
        case .pointerAcceleration: kIOHIDUseLinearScalingMouseAccelerationKey as CFString
        // Mouse wheel services select this key ahead of the generic HIDScrollAcceleration.
        case .scroll: kIOHIDMouseScrollAccelerationKey as CFString
        }
    }
}

enum SystemMouseController {
    static func read() -> SystemMouseSettings {
        synchronize()
        return SystemMouseSettings(
            tracking: preference(.tracking),
            linear: preference(.pointerAcceleration),
            scroll: preference(.scroll)
        )
    }

    static func setSpeed(_ value: Double, for setting: SystemMouseSetting) throws {
        guard let stored = setting.preference(forSpeed: value) else { throw SettingsError.invalidSpeed }
        try apply(stored, to: setting)
    }

    static func setPointerAcceleration(_ enabled: Bool) throws {
        try apply(SystemMouseSetting.linearPreference(acceleration: enabled), to: .pointerAcceleration)
    }

    private static func preference(_ setting: SystemMouseSetting) -> CFPropertyList? {
        CFPreferencesCopyValue(setting.rawValue as CFString, kCFPreferencesAnyApplication,
                               kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private static func store(_ value: CFPropertyList?, for setting: SystemMouseSetting) {
        CFPreferencesSetValue(setting.rawValue as CFString, value, kCFPreferencesAnyApplication,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    @discardableResult
    private static func synchronize() -> Bool {
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private static func apply(_ value: NSNumber, to setting: SystemMouseSetting) throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { throw SettingsError.noHIDSystem }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        try check(IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection))
        defer { IOServiceClose(connection) }

        var original: Unmanaged<CFTypeRef>?
        _ = IOHIDCopyCFTypeParameter(connection, setting.hidKey, &original)
        let originalHID = original?.takeRetainedValue()
        if setting == .pointerAcceleration {
            // WindowServer expects a number for the live linear flag and retains the tracking multiplier.
            try check(IOHIDSetCFTypeParameter(connection, setting.hidKey, NSNumber(value: value.intValue)))
        } else {
            try check(IOHIDSetAccelerationWithKey(connection, setting.hidKey, value.doubleValue))
        }

        let originalPreference = preference(setting)
        store(value, for: setting)
        guard synchronize() else {
            store(originalPreference, for: setting)
            synchronize()
            if let originalHID { _ = IOHIDSetCFTypeParameter(connection, setting.hidKey, originalHID) }
            throw SettingsError.saveFailed
        }
    }

    private static func check(_ result: kern_return_t) throws {
        guard result == KERN_SUCCESS else { throw SettingsError.hid(result) }
    }

    private enum SettingsError: LocalizedError {
        case invalidSpeed
        case noHIDSystem
        case hid(kern_return_t)
        case saveFailed

        var errorDescription: String? {
            switch self {
            case .invalidSpeed: "鼠标速度超出允许范围。"
            case .noHIDSystem: "无法连接 macOS 输入服务。"
            case let .hid(result): "系统鼠标设置应用失败（\(String(format: "0x%08X", result))）。"
            case .saveFailed: "无法保存系统鼠标设置。"
            }
        }
    }
}

@MainActor
@Observable
final class SystemMouseModel {
    private(set) var settings = SystemMouseController.read()
    private(set) var error: String?

    func reload() {
        settings = SystemMouseController.read()
    }

    func setSpeed(_ value: Double, for setting: SystemMouseSetting) {
        update { try SystemMouseController.setSpeed(value, for: setting) }
    }

    func setPointerAcceleration(_ enabled: Bool) {
        update { try SystemMouseController.setPointerAcceleration(enabled) }
    }

    private func update(_ apply: () throws -> Void) {
        do {
            try apply()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        reload()
    }
}
