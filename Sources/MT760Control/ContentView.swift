import AppKit
import MT760Protocol
import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = ControlModel()
    @State private var editingKey: PhysicalKey?
    @State private var confirmingReset = false

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            if !model.hasInputMonitoring { permissionBanner }
            if let error = model.error { errorBanner(error) }

            if let snapshot = model.snapshot {
                TabView {
                    performance(snapshot)
                        .tabItem { Label("性能设置", systemImage: "speedometer") }
                    keyMappings(snapshot)
                        .tabItem { Label("按键映射", systemImage: "cursorarrow.click.2") }
                }
                .padding([.horizontal, .bottom], 14)
                .padding(.top, 10)
            } else {
                VStack(spacing: 12) {
                    if model.busy {
                        ProgressView("正在读取 MT760…")
                    } else {
                        Image(systemName: "computermouse")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("未连接 Rapoo MT760").font(.headline)
                        Text("连接鼠标或 2.4G 接收器后，点击「刷新」。")
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 540, minHeight: 600)
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.checkPermission() } }
        }
        .alert("恢复出厂设置？", isPresented: $confirmingReset) {
            Button("取消", role: .cancel) {}
            Button("恢复出厂设置", role: .destructive) { Task { await model.reset() } }
        } message: {
            Text("鼠标的回报率、DPI 和按键映射将恢复为出厂值。")
        }
        .sheet(item: $editingKey) { key in
            if let snapshot = model.snapshot {
                BindingEditor(key: key, original: snapshot.bindings[key.rawValue], model: model, session: snapshot.session)
            } else {
                VStack(spacing: 14) {
                    Text("鼠标已断开连接。")
                    Button("关闭") { editingKey = nil }
                }
                .padding(24)
            }
        }
    }

    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                let connection = model.snapshot?.connection
                Label(connection?.name ?? "未连接", systemImage: connection == .wireless ? "antenna.radiowaves.left.and.right" : "cable.connector")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(connection == nil ? Color.secondary.opacity(0.12) : Color.accentColor.opacity(0.15), in: Capsule())

                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button {
                    Task { await model.refresh() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .disabled(model.busy)
            }
            if let snapshot = model.snapshot {
                HStack(spacing: 12) {
                    Text("鼠标固件 \(snapshot.mouseFirmware)")
                    if let receiver = snapshot.receiverFirmware { Text("接收器固件 \(receiver)") }
                    Spacer(minLength: 0)
                    Label(batteryLabel, systemImage: "battery.75percent")
                        .accessibilityLabel("电量 \(batteryLabel)")
                    if let live = model.liveStatus {
                        Text("实时 DPI \(live.dpi)").monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var batteryLabel: String {
        guard let status = model.liveStatus else { return "等待上报" }
        return status.batteryPercent.map { "\($0)%" } ?? "电量不可用"
    }

    private var permissionBanner: some View {
        HStack(spacing: 8) {
            Label("请在「输入监控」中允许 MT760Control，以读取实时状态。", systemImage: "lock.shield")
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("打开系统设置") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .font(.caption)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.13))
    }

    private func errorBanner(_ error: String) -> some View {
        Label(error, systemImage: "exclamationmark.circle.fill")
            .font(.callout)
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.red.opacity(0.08))
    }

    private func performance(_ snapshot: DeviceSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                GroupBox("回报率") {
                    Picker("回报率", selection: Binding<PollingRate?>(
                        get: { model.snapshot?.polling.rate(for: snapshot.connection) },
                        set: { rate in
                            if let rate { Task { await model.setPolling(rate) } }
                        }
                    )) {
                        if snapshot.polling.rate(for: snapshot.connection) == nil {
                            Text("未知").tag(nil as PollingRate?)
                        }
                        ForEach(PollingRate.allCases, id: \.self) { rate in
                            Text(rate.label).tag(Optional(rate))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                if let draft = model.draft {
                    dpiSettings(draft, saved: snapshot.dpi)
                }
                Button("恢复出厂设置", role: .destructive) { confirmingReset = true }
                    .foregroundStyle(.red)
            }
            .padding(12)
            .disabled(model.busy)
        }
    }

    private func dpiSettings(_ draft: DPISettings, saved: DPISettings) -> some View {
        GroupBox("DPI 设置") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Stepper(value: Binding(
                        get: { draft.enabledCount },
                        set: { count in
                            model.draft?.enabledCount = count
                            if draft.activeGear >= count { model.draft?.activeGear = count - 1 }
                        }
                    ), in: 1...DPISettings.gearCount) {
                        Text("启用 \(draft.enabledCount) 档")
                            .monospacedDigit()
                    }
                    .fixedSize()
                    Spacer()
                    Text("当前第 \(saved.activeGear + 1) 档")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Divider()
                ForEach(draft.gears.indices, id: \.self) { gear in
                    gearRow(gear, draft: draft)
                }
                Divider()

                HStack {
                    Spacer()
                    Button("应用 DPI 设置") { Task { await model.applyDPI() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(draft == saved)
                }
            }
            .padding(.top, 4)
        }
    }

    private func gearRow(_ index: Int, draft: DPISettings) -> some View {
        let dpi = Binding(
            get: { model.draft?.gears[index] ?? draft.gears[index] },
            set: { model.draft?.gears[index] = $0 }
        )
        return HStack(spacing: 10) {
            Button {
                model.draft?.activeGear = index
            } label: {
                Image(systemName: draft.activeGear == index ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(draft.activeGear == index ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("将第 \(index + 1) 档设为当前档")
            .accessibilityAddTraits(draft.activeGear == index ? .isSelected : [])

            Text("第 \(index + 1) 档")
                .frame(width: 44, alignment: .leading)
            Slider(value: Binding(
                get: { Double(min(max(dpi.wrappedValue, DPISettings.range.lowerBound), DPISettings.range.upperBound)) },
                set: { dpi.wrappedValue = Int($0) }
            ), in: 50...4000, step: 50)
            .accessibilityLabel("第 \(index + 1) 档 DPI")

            Stepper(value: dpi, in: DPISettings.range, step: DPISettings.step) {
                Text("\(dpi.wrappedValue)")
                    .monospacedDigit()
                    .frame(width: 46, alignment: .trailing)
                    .accessibilityLabel("第 \(index + 1) 档 \(dpi.wrappedValue) DPI")
            }
            .fixedSize()

            Menu("预设") {
                ForEach([800, 1200, 1600, 2400, 3200], id: \.self) { value in
                    Button("\(value) DPI") { dpi.wrappedValue = value }
                }
            }
            .fixedSize()
            .accessibilityLabel("第 \(index + 1) 档 DPI 预设")
        }
        .frame(minHeight: 30)
        .disabled(index >= draft.enabledCount)
    }

    private func keyMappings(_ snapshot: DeviceSnapshot) -> some View {
        List(PhysicalKey.allCases) { key in
            HStack {
                Text(key.name)
                    .frame(width: 90, alignment: .leading)
                Text(BindingNames.description(snapshot.bindings[key.rawValue]))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Spacer()
                Button("编辑") { editingKey = key }
                    .accessibilityLabel("编辑\(key.name)")
                    .disabled(model.busy)
            }
            .padding(.vertical, 4)
        }
    }
}
