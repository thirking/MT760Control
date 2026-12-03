import Foundation
import MT760Protocol
import SwiftUI

@main
enum Entry {
    @MainActor
    static func main() async {
        if CommandLine.arguments.contains("--probe") {
            await probe()
        } else {
            MT760App.main()
        }
    }

    private static func probe() async {
        do {
            let snapshot = try await HIDTransport().refresh()
            let wired = snapshot.polling.wired?.label ?? "未知（\(snapshot.polling.wiredCode)）"
            let wireless = snapshot.polling.wireless?.label ?? "未知（\(snapshot.polling.wirelessCode)）"
            let gears = snapshot.dpi.gears.enumerated().map { index, dpi in
                let inactive = index >= snapshot.dpi.enabledCount ? "（停用）" : ""
                return "\(index + 1) 档 \(dpi)\(inactive)"
            }.joined(separator: "，")
            let bindings = zip(PhysicalKey.allCases, snapshot.bindings).map { key, binding in
                "  \(key.name)　\(BindingNames.description(binding))"
            }
            let featureOffset = snapshot.featureHasID ? 1 : 0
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
                "IOKit　Output 0xBA 32 字节（含报告 ID），Feature 0x08 \(snapshot.featureLength) 字节（ACK 偏移 \(featureOffset)）",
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

struct MT760App: App {
    var body: some Scene {
        Window("MT760Control", id: "main") {
            ContentView()
        }
        .defaultSize(width: 560, height: 680)
        .windowResizability(.contentMinSize)
    }
}
