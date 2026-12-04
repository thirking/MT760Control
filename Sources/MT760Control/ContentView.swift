import AppKit
import MT760Protocol
import SwiftUI

struct ContentView: View {
    private enum Tab { case systemMouse, performance, keyMappings }

    let model: ControlModel
    let systemMouse: SystemMouseModel
    @State private var tab = Tab.systemMouse
    @State private var editingKey: PhysicalKey?
    @State private var confirmingReset = false

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            if !model.hasInputMonitoring, model.snapshot != nil || model.error != nil { permissionBanner }
            if let error = model.error { errorBanner(error) }

            TabView(selection: $tab) {
                ScrollView {
                    GroupBox {
                        SystemMouseControls(model: systemMouse, showsPresets: true)
                            .padding(12)
                    }
                    .padding(16)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                }
                .tabItem { Label("系统鼠标", systemImage: "computermouse") }
                .tag(Tab.systemMouse)
                hardwareTab { performance($0) }
                    .tabItem { Label("性能设置", systemImage: "speedometer") }
                    .tag(Tab.performance)
                hardwareTab { keyMappings($0) }
                    .tabItem { Label("按键映射", systemImage: "cursorarrow.click.2") }
                    .tag(Tab.keyMappings)
            }
            .padding(14)
        }
        .frame(minWidth: 540, minHeight: 600)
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

    @ViewBuilder
    private func hardwareTab<Content: View>(content: (DeviceSnapshot) -> Content) -> some View {
        if let snapshot = model.snapshot {
            content(snapshot)
        } else if case .bluetooth(let receiverPresent, let usbProbeDenied) = model.discovery {
            bluetoothCard(receiverPresent: receiverPresent, usbProbeDenied: usbProbeDenied)
        } else {
            VStack(spacing: 12) {
                if model.busy {
                    ProgressView("正在读取 MT760…")
                } else if case .disconnected = model.discovery {
                    Image(systemName: "computermouse")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text("硬件设置需要 2.4G 或有线 USB").font(.headline)
                    Text("接入后点击「重新检测」。")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func bluetoothCard(receiverPresent: Bool, usbProbeDenied: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("当前正通过蓝牙连接 MT760", systemImage: "antenna.radiowaves.left.and.right")
                .font(.headline)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.blue)
            Text("回报率、板载 DPI 档位与 11 键映射需通过 2.4G 接收器或有线 USB 读写。已保存到鼠标板载内存的配置在蓝牙模式下依然生效。")
                .foregroundStyle(.secondary)
            if receiverPresent {
                Text("检测到 2.4G 接收器已接入。如需修改硬件参数，将鼠标底部拨至 2.4G 后点击「重新检测」。")
                    .foregroundStyle(.secondary)
            }
            if usbProbeDenied {
                Text("读取硬件设置前，请在系统设置的「输入监控」中允许 MT760Control。")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button("前往系统鼠标设置") { tab = .systemMouse }
                    .buttonStyle(.borderedProminent)
                Button("重新检测") { Task { await model.refresh() } }
                    .buttonStyle(.bordered)
                    .disabled(model.busy)
            }
            .padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440, alignment: .leading)
        .padding(20)
        .background(.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                ConnectionBadge(discovery: model.discovery)

                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button {
                    Task { await model.refresh() }
                } label: {
                    Label("重新检测", systemImage: "arrow.clockwise")
                }
                .disabled(model.busy)
            }
            if let snapshot = model.snapshot {
                HStack(spacing: 12) {
                    Text("鼠标固件 \(snapshot.mouseFirmware)")
                    if let receiver = snapshot.receiverFirmware { Text("接收器固件 \(receiver)") }
                    Spacer(minLength: 0)
                    Label(model.batteryLabel, systemImage: "battery.75percent")
                        .accessibilityLabel("电量 \(model.batteryLabel)")
                    if let live = model.liveStatus {
                        Text("实时 DPI \(live.dpi)").monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else if case .bluetooth = model.discovery {
                Text("Rapoo BT Mouse · 可直接调节系统鼠标")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if case .idleReceiver = model.discovery {
                Text(DeviceDiscovery.idleReceiverHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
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
                    PollingRatePicker(model: model, snapshot: snapshot)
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

struct ConnectionBadge: View {
    let discovery: DeviceDiscovery

    var body: some View {
        let title: String
        let icon: String
        let color: Color
        switch discovery {
        case .hardware(let snapshot):
            title = snapshot.connection.name
            icon = snapshot.connection == .wireless ? "antenna.radiowaves.left.and.right" : "cable.connector"
            color = .accentColor
        case .bluetooth:
            title = "蓝牙已连接"
            icon = "antenna.radiowaves.left.and.right"
            color = .blue
        case .idleReceiver:
            title = "2.4G 接收器待机"
            icon = "antenna.radiowaves.left.and.right"
            color = .secondary
        case .disconnected:
            title = "未连接"
            icon = "computermouse"
            color = .secondary
        }
        return Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.13), in: Capsule())
    }
}

struct PollingRatePicker: View {
    let model: ControlModel
    let snapshot: DeviceSnapshot

    var body: some View {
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
}
