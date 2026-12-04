import Foundation
import XCTest

@testable import MT760Control

final class SystemMouseSettingsTests: XCTestCase {
    func testMissingAndInvalidPreferencesUseDefaults() {
        let missing = SystemMouseSettings(tracking: nil, linear: nil, scroll: nil)
        XCTAssertEqual(missing.tracking, 0.6875)
        XCTAssertTrue(missing.pointerAcceleration)
        XCTAssertEqual(missing.scroll, 0.3125)

        let invalid = SystemMouseSettings(tracking: true, linear: "other", scroll: Double.nan)
        XCTAssertEqual(invalid.tracking, missing.tracking)
        XCTAssertTrue(invalid.pointerAcceleration)
        XCTAssertEqual(invalid.scroll, missing.scroll)
    }

    func testNumericAndLegacyStringPreferences() {
        let settings = SystemMouseSettings(tracking: 0.875, linear: "YES", scroll: "1")
        XCTAssertEqual(settings.tracking, 0.875)
        XCTAssertFalse(settings.pointerAcceleration)
        XCTAssertEqual(settings.scroll, 1)

        let outOfRange = SystemMouseSettings(tracking: -1, linear: false, scroll: "3.5")
        XCTAssertEqual(outOfRange.tracking, 0)
        XCTAssertTrue(outOfRange.pointerAcceleration)
        XCTAssertEqual(outOfRange.scroll, 1)
    }

    func testAccelerationPreferenceHasInverseSemantics() {
        for enabled in [true, false] {
            let linear = SystemMouseSetting.linearPreference(acceleration: enabled)
            XCTAssertEqual(linear.boolValue, !enabled)
            XCTAssertEqual(SystemMouseSetting.pointerAcceleration.rawValue, "com.apple.mouse.linear")
            let settings = SystemMouseSettings(tracking: 0.875, linear: linear, scroll: "1")
            XCTAssertEqual(settings.pointerAcceleration, enabled)
            XCTAssertEqual(settings.tracking, 0.875)
        }
    }

    func testSpeedWritesValidateRangesAndPreserveContinuousValues() {
        XCTAssertEqual(SystemMouseSetting.tracking.preference(forSpeed: 0.876)?.doubleValue, 0.876)
        XCTAssertEqual(SystemMouseSetting.tracking.preference(forSpeed: 3)?.doubleValue, 3)
        XCTAssertEqual(SystemMouseSetting.scroll.preference(forSpeed: 0)?.doubleValue, 0)
        XCTAssertEqual(SystemMouseSetting.scroll.preference(forSpeed: 1)?.doubleValue, 1)
        XCTAssertNil(SystemMouseSetting.tracking.preference(forSpeed: -0.1))
        XCTAssertNil(SystemMouseSetting.tracking.preference(forSpeed: 3.01))
        XCTAssertNil(SystemMouseSetting.scroll.preference(forSpeed: 1.01))
        XCTAssertNil(SystemMouseSetting.scroll.preference(forSpeed: .infinity))
        XCTAssertNil(SystemMouseSetting.tracking.preference(forSpeed: .nan))
        XCTAssertNil(SystemMouseSetting.pointerAcceleration.preference(forSpeed: 1))
    }
}
