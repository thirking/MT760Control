import MT760Protocol
import XCTest

final class MT760ProtocolTests: XCTestCase {
    func testFirmwareCommandsUseConnectionPrefixAndPadding() throws {
        XCTAssertEqual(try Command.mouseFirmware.payload(for: .wireless), padded([0xA5, 0xA3]))
        XCTAssertEqual(try Command.mouseFirmware.payload(for: .wired), padded([0xFF, 0xA3]))
        XCTAssertEqual(try Command.receiverFirmware.payload(for: .wireless), padded([0xB0]))
        XCTAssertThrowsError(try Command.receiverFirmware.payload(for: .wired))
    }

    func testOutputReportIncludesIDBeforePaddedPayload() throws {
        XCTAssertEqual(try Command.mouseFirmware.outputReport(for: .wireless), [0xBA] + padded([0xA5, 0xA3]))
        XCTAssertEqual(try Command.receiverFirmware.outputReport(for: .wireless), [0xBA] + padded([0xB0]))
        XCTAssertEqual(try Command.mouseFirmware.outputReport(for: .wired), [0xBA] + padded([0xFF, 0xA3]))
    }

    func testEEPROMCommandsEncodeLittleEndianAddressAndLength() throws {
        let read = Command.read(address: 0x12_34_56_78, count: 8)
        let write = Command.write(address: 0x12_34_56_78, data: [0xFA, 0xCE])
        XCTAssertEqual(try read.payload(for: .wireless), padded([0xA5, 0xA4, 8, 0x78, 0x56, 0x34, 0x12]))
        XCTAssertEqual(try write.payload(for: .wired), padded([0xFF, 0xA5, 2, 0x78, 0x56, 0x34, 0x12, 0xFA, 0xCE]))
    }

    func testEEPROMCommandLengthLimits() throws {
        for count in [-1, 0, 25] {
            XCTAssertThrowsError(try Command.read(address: 0, count: count).payload(for: .wireless))
        }
        for count in [0, 25] {
            XCTAssertThrowsError(try Command.write(address: 0, data: Array(repeating: 1, count: count)).payload(for: .wired))
        }
        let wholePayload = try Command.write(address: 0, data: Array(repeating: 0xFF, count: 24)).payload(for: .wired)
        XCTAssertEqual(wholePayload.count, 31)
        XCTAssertEqual(wholePayload.suffix(24), ArraySlice(repeating: 0xFF, count: 24))
        XCTAssertEqual(try Command.read(address: 0, count: 1).payload(for: .wired)[2], 1)
    }

    func testFactoryResetCommand() throws {
        XCTAssertEqual(try Command.reset.payload(for: .wireless), padded([0xA5, 0xAD, 0x52, 0x3D]))
        XCTAssertEqual(try Command.reset.payload(for: .wired), padded([0xFF, 0xAD, 0x52, 0x3D]))
    }

    func testFirmwareIsReversedBCD() throws {
        XCTAssertEqual(try Reply.firmware([1, 0x04, 0x04, 0x01, 0x00]), "0.1.4.4")
        XCTAssertEqual(try Reply.firmware([1, 0x00, 0x00, 0x00, 0x01, 0xFF]), "1.0.0.0")
        XCTAssertEqual(try Reply.firmware([1, 0x99, 0x87, 0x65, 0x43]), "43.65.87.99")
    }

    func testFirmwareRejectsShortNonBCDAndNegativeACKReplies() {
        XCTAssertThrowsError(try Reply.firmware([1, 0, 0, 0]))
        XCTAssertThrowsError(try Reply.firmware([1, 0x0A, 0, 0, 0]))
        XCTAssertThrowsError(try Reply.firmware([1, 0, 0, 0, 0xF0]))
        XCTAssertThrowsError(try Reply.firmware([2, 0, 0, 0, 0])) {
            XCTAssertEqual($0 as? ProtocolError, .busy)
        }
        XCTAssertThrowsError(try Reply.firmware([0, 0, 0, 0, 0])) {
            XCTAssertEqual($0 as? ProtocolError, .commandFailed)
        }
    }

    func testEEPROMReplyStartsAtOffsetFour() throws {
        XCTAssertEqual(try Reply.eeprom([1, 0xFE, 0xCA, 0xDE, 0x12, 0x34, 0xAB], count: 2), [0x12, 0x34])
        XCTAssertThrowsError(try Reply.eeprom([1, 0, 0, 0, 1], count: 2))
        XCTAssertThrowsError(try Reply.eeprom([2, 0, 0, 0, 1], count: 1))
        XCTAssertThrowsError(try Reply.checkACK([0xFF]))
    }

    func testPollingRateDecodesRegularAndLegacyCodes() throws {
        let cases: [(UInt8, PollingRate)] = [
            (8, .hz125), (4, .hz250), (2, .hz500), (1, .hz1000),
            (132, .hz250), (130, .hz500), (129, .hz1000),
        ]
        for (code, rate) in cases {
            let settings = try PollingSettings(bytes: [code, 8, 0, 0])
            XCTAssertEqual(settings.rate(for: .wired), rate)
            XCTAssertEqual(settings.rate(for: .wireless), .hz125)
        }
        XCTAssertEqual(PollingRate.allCases.map(\.hz), [125, 250, 500, 1000])
        XCTAssertNil(try PollingSettings(bytes: [0, 255, 0, 0]).wireless)
    }

    func testPollingWritePreservesReservedBytes() throws {
        let settings = try PollingSettings(bytes: [132, 2, 0xAB, 0xCD, 7, 6, 5, 4])
        XCTAssertEqual(settings.encoding(.hz1000), [1, 1, 0xAB, 0xCD])
        XCTAssertThrowsError(try PollingSettings(bytes: [1, 2, 3]))
    }

    func testDPIReadDecodesSevenGearsCountAndActiveIndex() throws {
        let decoded = try DPISettings(bytes: dpiBytes)
        XCTAssertEqual(decoded.gears, [800, 1200, 1600, 2400, 3200, 4000, 50])
        XCTAssertEqual(decoded.enabledCount, 6)
        XCTAssertEqual(decoded.activeGear, 2)
        let wideRaw = try DPISettings(bytes: [0x01, 0x02] + Array(dpiBytes.dropFirst(2)))
        XCTAssertEqual(wideRaw.gears.first, 0x0201 * 50)
    }

    func testDPIWritesKeepTailAndFillDisabledGears() throws {
        var settings = try DPISettings(bytes: dpiBytes)
        XCTAssertEqual(try settings.activeEncoding(4), [4, 0xAA, 0xBB, 0xCC])
        settings.gears[0] = 4000
        settings.enabledCount = 2
        settings.activeGear = 1
        XCTAssertEqual(try settings.encoding(), [
            80, 0, 24, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0xAA, 0xBB, 0xCC,
        ])
        XCTAssertThrowsError(try settings.activeEncoding(2))
    }

    func testDPIRejectsInvalidLengthsGearsAndSelectionsForWrites() throws {
        XCTAssertThrowsError(try DPISettings(bytes: Array(dpiBytes.prefix(19))))
        var settings = try DPISettings(bytes: dpiBytes)
        settings.activeGear = 6
        XCTAssertThrowsError(try settings.encoding())
        settings.activeGear = 0
        settings.enabledCount = 0
        XCTAssertThrowsError(try settings.encoding())
        settings.enabledCount = 1
        for invalidDPI in [0, 51, 4050] {
            settings.gears[0] = invalidDPI
            XCTAssertThrowsError(try settings.encoding())
        }
    }

    func testAllElevenKeyBindingsRoundTripAndUseSequentialAddresses() throws {
        let bindings: [KeyBinding] = [
            .mouse(buttons: 1, doubleClick: false), .mouse(buttons: 4, doubleClick: true),
            .key(0xE1), .combo(modifiers: 0xA5, usage: 0x06), .dpi(3),
            .media(0x0234), .disabled, .horizontalScroll(1), .horizontalScroll(2),
            .verticalScroll(1), .verticalScroll(2),
        ]
        let records: [[UInt8]] = [
            [3, 0, 1, 0], [3, 0, 4, 1], [1, 0, 0xE1, 0], [2, 0, 0xA5, 6], [8, 0, 3, 0],
            [4, 0, 2, 0x34], [7, 0, 0, 0], [12, 0, 1, 0], [12, 0, 2, 0], [11, 0, 1, 0], [11, 0, 2, 0],
        ]
        XCTAssertEqual(try bindings.map { try $0.encoding() }, records)
        XCTAssertEqual(try PhysicalKey.decodeBindings(records.flatMap { $0 }), bindings)
        XCTAssertEqual(PhysicalKey.allCases.map(\.address), Array(stride(from: 1536, through: 1576, by: 4)))
        XCTAssertTrue(bindings[0].isPrimaryClick)
        XCTAssertFalse(KeyBinding.mouse(buttons: 1, doubleClick: true).isPrimaryClick)
    }

    func testLegacyKeyTypesAndUnknownBindings() throws {
        XCTAssertEqual(try KeyBinding(bytes: [0, 0, 4, 0]), .key(4))
        for action: UInt8 in 4...6 {
            let bytes: [UInt8] = [8, 0, action, 0]
            XCTAssertEqual(try KeyBinding(bytes: bytes), .dpi(action))
            XCTAssertEqual(try KeyBinding.dpi(action).encoding(), bytes)
        }
        for type: UInt8 in [5, 6, 9, 10, 255] {
            let bytes: [UInt8] = [type, 0xBE, 0xEF, 0x11]
            let binding = try KeyBinding(bytes: bytes)
            XCTAssertEqual(binding, .raw(bytes))
            XCTAssertEqual(try binding.encoding(), bytes)
        }
        XCTAssertThrowsError(try PhysicalKey.decodeBindings([7, 0, 0, 0]))
    }

    func testCapturedInputReportsDecodeElevenBindingsFromTwoEEPROMBlocks() throws {
        let first: [UInt8] = [
            1, 0, 0, 0, 3, 0, 1, 0, 3, 0, 4, 0, 3, 0, 2, 0,
            2, 0, 8, 0x0F, 8, 0, 3, 0, 3, 0, 0x10, 0,
        ]
        let second: [UInt8] = [
            1, 0, 0, 0, 3, 0, 8, 0, 12, 0, 1, 0, 12, 0, 2, 0,
            11, 0, 1, 0, 11, 0, 2, 0, 255, 255, 255, 255,
        ]
        XCTAssertEqual(PhysicalKey.readAddresses, [1536, 1560])
        XCTAssertEqual(PhysicalKey.readBlockSize, 24)
        let bytes = try [first, second].flatMap { try Reply.eeprom($0, count: PhysicalKey.readBlockSize) }
        let bindings = try PhysicalKey.decodeBindings(bytes)
        XCTAssertEqual(bindings, [
            .mouse(buttons: 1, doubleClick: false), .mouse(buttons: 4, doubleClick: false),
            .mouse(buttons: 2, doubleClick: false), .combo(modifiers: 8, usage: 0x0F),
            .dpi(3), .mouse(buttons: 16, doubleClick: false), .mouse(buttons: 8, doubleClick: false),
            .horizontalScroll(1), .horizontalScroll(2), .verticalScroll(1), .verticalScroll(2),
        ])
        XCTAssertThrowsError(try PhysicalKey.decodeBindings(Array(bytes.dropLast())))
    }

    func testComboRequiresModifierAndNonModifierPrimaryUsage() throws {
        XCTAssertEqual(try KeyBinding.combo(modifiers: 0x80, usage: 255).encoding(), [2, 0, 128, 255])
        for binding: KeyBinding in [
            .combo(modifiers: 0, usage: 4), .combo(modifiers: 8, usage: 0),
            .combo(modifiers: 8, usage: 0xE0), .combo(modifiers: 8, usage: 0xE7),
        ] {
            XCTAssertThrowsError(try binding.encoding())
        }
        let malformed: [UInt8] = [2, 0, 8, 0xE1]
        XCTAssertEqual(try KeyBinding(bytes: malformed), .raw(malformed))
    }

    func testLiveStatusParsesFramedAndUnframedReports() throws {
        let payload: [UInt8] = [0xB0, 2, 0x40, 0x06, 1, 100]
        let status = try XCTUnwrap(LiveStatus(reportID: 0xBB, bytes: payload))
        XCTAssertEqual(status.modeRaw, 2)
        XCTAssertEqual(status.dpi, 1600)
        XCTAssertEqual(status.batteryPercent, 100)
        XCTAssertEqual(LiveStatus(reportID: 0xBB, bytes: [0xBB] + payload + [0]), status)
        XCTAssertEqual(LiveStatus(reportID: 0xBB, bytes: [0xB0, 2, 0x40, 0x06, 1, 0])?.batteryPercent, 0)
    }

    func testLiveStatusRejectsWrongReportAndOmitsInvalidBattery() {
        XCTAssertNil(LiveStatus(reportID: 0xBA, bytes: [0xB0, 2, 0, 0, 1, 25]))
        XCTAssertNil(LiveStatus(reportID: 0xBB, bytes: [0xB1, 2, 0, 0, 1, 25]))
        XCTAssertNil(LiveStatus(reportID: 0xBB, bytes: [0xB0, 2, 0, 0, 1]))
        XCTAssertNil(LiveStatus(reportID: 0xBB, bytes: [0xB0, 2, 0, 0, 0, 25])?.batteryPercent)
        XCTAssertNil(LiveStatus(reportID: 0xBB, bytes: [0xB0, 2, 0, 0, 1, 101])?.batteryPercent)
    }

    private func padded(_ bytes: [UInt8]) -> [UInt8] {
        bytes + Array(repeating: 0, count: 31 - bytes.count)
    }

    private var dpiBytes: [UInt8] {
        [16, 0, 24, 0, 32, 0, 48, 0, 64, 0, 80, 0, 1, 0, 5, 0xF0, 2, 0xAA, 0xBB, 0xCC, 7, 6, 5, 4]
    }
}
