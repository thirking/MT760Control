import IOKit.hid
@testable import MT760Control
import MT760Protocol
import XCTest

final class DeviceDiscoveryTests: XCTestCase {
    func testSharedProductIDRequiresUSBTransportForWiredControl() {
        XCTAssertEqual(kind(transport: "USB"), .usb(.wired))
        XCTAssertEqual(kind(transport: "Bluetooth Low Energy"), .bluetooth)
        XCTAssertEqual(kind(transport: nil, product: "Rapoo BT Mouse"), .bluetooth)
        XCTAssertNil(kind(transport: nil))
        XCTAssertNil(kind(transport: "Other"))
        XCTAssertNil(HIDDeviceKind(vendorID: 1, productID: 0x4500, transport: "Bluetooth", product: "Rapoo BT Mouse"))
        XCTAssertEqual(HIDDeviceKind(vendorID: 0x24AE, productID: 0x1870, transport: "USB", product: nil), .usb(.wireless))
    }

    func testBluetoothWithIdleReceiver() throws {
        let discovery = try DeviceDiscovery.detect(bluetooth: true, receiverPresent: true, probe: idleReceiver)
        guard case .bluetooth(receiverPresent: true, usbProbeDenied: false) = discovery else {
            return XCTFail("预期为蓝牙已连接且接收器在位")
        }
    }

    func testBluetoothWithoutReceiver() throws {
        let discovery = try DeviceDiscovery.detect(bluetooth: true, receiverPresent: false) { _ in nil }
        guard case .bluetooth(receiverPresent: false, usbProbeDenied: false) = discovery else {
            return XCTFail("预期为蓝牙已连接")
        }
    }

    func testIdleReceiverWithoutBluetooth() throws {
        let discovery = try DeviceDiscovery.detect(bluetooth: false, receiverPresent: true, probe: idleReceiver)
        guard case .idleReceiver = discovery else { return XCTFail("预期为 2.4G 接收器待机") }
    }

    func testWiredAndWirelessTakePriorityOverBluetooth() throws {
        for available in [Connection.wired, .wireless] {
            var attempts: [Connection] = []
            let discovery = try DeviceDiscovery.detect(bluetooth: true, receiverPresent: true) { connection in
                attempts.append(connection)
                return connection == available ? try snapshot(connection) : nil
            }
            guard case .hardware(let device) = discovery else { return XCTFail("预期为硬件连接") }
            XCTAssertEqual(device.connection, available)
            XCTAssertEqual(attempts, available == .wired ? [.wired] : [.wired, .wireless])
        }
    }

    func testBluetoothRemainsConnectedWhenUSBOpenIsDenied() throws {
        let discovery = try DeviceDiscovery.detect(bluetooth: true, receiverPresent: true) { connection in
            guard connection == .wireless else { return nil }
            throw HIDError.access(.open, kIOReturnNotPermitted)
        }
        guard case .bluetooth(receiverPresent: true, usbProbeDenied: true) = discovery else {
            return XCTFail("预期保留蓝牙连接和 USB 权限状态")
        }
        XCTAssertThrowsError(try DeviceDiscovery.detect(bluetooth: false, receiverPresent: true) { _ in
            throw HIDError.access(.open, kIOReturnNotPermitted)
        })
    }

    func testWirelessFirmwareInputPipeStallMeansNoMouseResponse() throws {
        let stall = HIDError.access(.receive, HIDTransport.usbHostPipeStalled)
        let discovery = try DeviceDiscovery.detect(bluetooth: true, receiverPresent: true) { connection in
            guard connection == .wireless else { return nil }
            XCTAssertNil(try HIDTransport.queryMouseFirmware(for: connection, bluetooth: true) { throw stall })
            return nil
        }
        guard case .bluetooth(receiverPresent: true, usbProbeDenied: false) = discovery else {
            return XCTFail("预期为蓝牙已连接且接收器在位")
        }
        XCTAssertNil(try HIDTransport.queryMouseFirmware(for: .wireless, bluetooth: false) { throw stall })
        XCTAssertThrowsError(try HIDTransport.queryMouseFirmware(for: .wired, bluetooth: true) { throw stall })
    }

    func testUnexpectedTransportFailuresStillPropagate() {
        for error in [HIDError.access(.send, HIDTransport.usbHostPipeStalled),
                      HIDError.access(.receive, kIOReturnNotPermitted),
                      HIDError.access(.receive, kIOReturnError)] {
            XCTAssertThrowsError(try HIDTransport.queryMouseFirmware(for: .wireless, bluetooth: true) { throw error }) {
                XCTAssertEqual($0.localizedDescription, error.localizedDescription)
            }
        }
    }

    private func kind(transport: String?, product: String? = nil) -> HIDDeviceKind? {
        HIDDeviceKind(vendorID: 0x24AE, productID: 0x4500, transport: transport, product: product)
    }

    private func idleReceiver(_ connection: Connection) throws -> DeviceSnapshot? {
        guard connection == .wireless else { return nil }
        let firmware = try HIDTransport.queryMouseFirmware(for: connection, bluetooth: false) {
            try Reply.firmware([0xFF])
        }
        XCTAssertNil(firmware)
        return nil
    }

    private func snapshot(_ connection: Connection) throws -> DeviceSnapshot {
        try DeviceSnapshot(
            session: UUID(), connection: connection, mouseFirmware: "1.0.0.0", receiverFirmware: nil,
            polling: PollingSettings(bytes: [1, 1, 0, 0]),
            dpi: DPISettings(bytes: Array(repeating: 0, count: 20)), bindings: []
        )
    }
}
