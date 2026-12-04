import AppKit
import MT760Protocol

@main
enum Entry {
    @MainActor
    static func main() async {
        if CommandLine.arguments.contains("--probe") {
            await probe()
        } else {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
        }
    }

    private static func probe() async {
        do {
            let snapshot: DeviceSnapshot
            switch try await HIDTransport().refresh() {
            case .hardware(let device):
                snapshot = device
            case .bluetooth(let receiverPresent, let usbProbeDenied):
                print("Rapoo BT Mouse · 蓝牙已连接")
                if receiverPresent {
                    print(usbProbeDenied ? "2.4G 接收器已接入。" : "2.4G 接收器已接入，未收到鼠标响应。")
                }
                if usbProbeDenied { print("读取硬件设置前，请授予「输入监控」权限。") }
                print("可直接调节系统鼠标。板载设置需通过 2.4G 接收器或有线 USB 读写。")
                return
            case .idleReceiver:
                print(DeviceDiscovery.idleReceiverHint)
                return
            case .disconnected:
                throw HIDError.disconnected
            }
            let wired = snapshot.polling.wired?.label ?? "未知（\(snapshot.polling.wiredCode)）"
            let wireless = snapshot.polling.wireless?.label ?? "未知（\(snapshot.polling.wirelessCode)）"
            let gears = snapshot.dpi.gears.enumerated().map { index, dpi in
                let inactive = index >= snapshot.dpi.enabledCount ? "（停用）" : ""
                return "\(index + 1) 档 \(dpi)\(inactive)"
            }.joined(separator: "，")
            let bindings = zip(PhysicalKey.allCases, snapshot.bindings).map { key, binding in
                "  \(key.name)　\(BindingNames.description(binding))"
            }
            var lines = [
                "Rapoo MT760 · \(snapshot.connection.name)",
                "鼠标固件　\(snapshot.mouseFirmware)",
            ]
            if let receiver = snapshot.receiverFirmware { lines.append("接收器固件　\(receiver)") }
            lines += [
                "回报率　有线 \(wired)，无线 \(wireless)",
                "DPI　已启用 \(snapshot.dpi.enabledCount) 档，当前第 \(snapshot.dpi.activeGear + 1) 档",
                "  \(gears)",
                "按键映射",
            ] + bindings + [
                "IOKit　Output 0xBA 32 字节（含报告 ID），Input 0xBA（ACK 偏移 0）",
            ]
            print(lines.joined(separator: "\n"))
        } catch {
            var message = "探测失败。\(error.localizedDescription)\n"
            if !HIDTransport.inputMonitoringGranted {
                message += "当前进程缺少「输入监控」权限。请在系统设置的「隐私与安全性 → 输入监控」中授权启动探测的应用后重试。\n"
            }
            FileHandle.standardError.write(Data(message.utf8))
            exit(EXIT_FAILURE)
        }
    }
}
