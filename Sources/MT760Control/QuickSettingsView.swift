import AppKit
import MT760Protocol
import SwiftUI

struct QuickSettingsView: View {
    let hardware: ControlModel
    let systemMouse: SystemMouseModel
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            status
            Divider()
            SystemMouseControls(model: systemMouse)
            if let snapshot = hardware.snapshot {
                Divider()
                shortcuts(snapshot)
                    .disabled(hardware.busy)
            } else if case .bluetooth = hardware.discovery {
                Text("如需修改板载 DPI 或回报率，请切至 2.4G 或有线 USB。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if case .idleReceiver = hardware.discovery {
                Text(DeviceDiscovery.idleReceiverHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let error = hardware.error {
                Label(hardware.hasInputMonitoring ? error : "在完整设置中授权输入监控后可读取 MT760 硬件。",
                      systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("打开完整设置", action: openSettings)
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 328)
        .fixedSize(horizontal: true, vertical: true)
        .controlSize(.small)
    }

    private var status: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                ConnectionBadge(discovery: hardware.discovery)
                if let snapshot = hardware.snapshot {
                    HStack(spacing: 10) {
                        Label(hardware.batteryLabel, systemImage: "battery.75percent")
                            .accessibilityLabel("电量 \(hardware.batteryLabel)")
                        if let live = hardware.liveStatus {
                            Text("实时 DPI \(live.dpi)")
                        } else {
                            Text("当前 DPI \(snapshot.dpi.gears[snapshot.dpi.activeGear])")
                        }
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if hardware.busy {
                ProgressView().controlSize(.mini)
            }
            Button {
                systemMouse.reload()
                Task { await hardware.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("重新检测")
            .accessibilityLabel("重新检测")
            .disabled(hardware.busy)
        }
    }

    private func shortcuts(_ snapshot: DeviceSnapshot) -> some View {
        let dpi = snapshot.dpi
        let enabledGears = 0..<dpi.enabledCount
        let active = hardware.liveStatus.flatMap { live in
            dpi.gears[dpi.activeGear] == live.dpi ? dpi.activeGear : dpi.gears[enabledGears].firstIndex(of: live.dpi)
        } ?? dpi.activeGear

        return VStack(alignment: .leading, spacing: 7) {
            Text("DPI 档位").font(.subheadline)
            HStack(spacing: 5) {
                ForEach(enabledGears, id: \.self) { index in
                    Button {
                        Task { await hardware.setActiveGear(index) }
                    } label: {
                        Text("\(index + 1)")
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(index == active ? Color.accentColor : Color.secondary.opacity(0.28))
                    .help("\(dpi.gears[index]) DPI")
                    .accessibilityLabel("第 \(index + 1) 档，\(dpi.gears[index]) DPI")
                    .accessibilityAddTraits(index == active ? .isSelected : [])
                }
            }
            Text("回报率").font(.subheadline)
            PollingRatePicker(model: hardware, snapshot: snapshot)
        }
    }
}
