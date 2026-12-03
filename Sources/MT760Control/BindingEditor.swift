import MT760Protocol
import SwiftUI

private enum BindingKind: String, CaseIterable {
    case original = "保留当前映射"
    case mouse = "鼠标按键"
    case key = "键盘单键"
    case combo = "组合快捷键"
    case media = "多媒体控制"
    case dpi = "DPI 控制"
    case scroll = "滚轮方向"
    case disabled = "禁用"
}

struct BindingEditor: View {
    @Environment(\.dismiss) private var dismiss
    let key: PhysicalKey
    let original: KeyBinding
    let model: ControlModel
    let session: UUID

    @State private var kind: BindingKind = .original
    @State private var mouseButton: UInt8 = 1
    @State private var doubleClick = false
    @State private var usageText = "0x04"
    @State private var modifiers: UInt8 = 8
    @State private var mediaUsage: UInt16 = 0x00CD
    @State private var dpiAction: UInt8 = 3
    @State private var scrollDirection = 0
    @State private var confirmingLeft = false
    @State private var saving = false
    @State private var saveError: String?

    private var usage: UInt8? {
        let text = usageText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("0x") { return UInt8(text.dropFirst(2), radix: 16) }
        return UInt8(text)
    }

    private var candidate: KeyBinding? {
        switch kind {
        case .original: original
        case .mouse: .mouse(buttons: mouseButton, doubleClick: doubleClick)
        case .key: usage.map(KeyBinding.key)
        case .combo: usage.map { .combo(modifiers: modifiers, usage: $0) }
        case .media: .media(mediaUsage)
        case .dpi: .dpi(dpiAction)
        case .scroll:
            scrollDirection < 2
                ? .verticalScroll(UInt8(scrollDirection + 1))
                : .horizontalScroll(UInt8(scrollDirection - 1))
        case .disabled: .disabled
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("编辑\(key.name)").font(.title3.weight(.semibold))
            Form {
                Picker("映射类型", selection: $kind) {
                    ForEach(BindingKind.allCases.filter { $0 != .original || isRaw }, id: \.self) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                fields
            }
            if let saveError {
                Label(saveError, systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    if key == .left, candidate?.isPrimaryClick == false {
                        confirmingLeft = true
                    } else {
                        save()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(candidate == original || candidate.flatMap { try? $0.encoding() } == nil)
            }
        }
        .padding(20)
        .frame(width: 465)
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .onAppear(perform: loadOriginal)
        .alert("更改主左键？", isPresented: $confirmingLeft) {
            Button("取消", role: .cancel) {}
            Button("确认更改", role: .destructive, action: save)
        } message: {
            Text("此设置会移除左键的普通单击功能。")
        }
    }

    @ViewBuilder
    private var fields: some View {
        switch kind {
        case .original:
            Text(BindingNames.description(original)).foregroundStyle(.secondary)
        case .mouse:
            Picker("鼠标按键", selection: $mouseButton) {
                choices(BindingNames.mouse, selected: mouseButton, fallback: "组合鼠标键（\(mouseButton)）")
            }
            Toggle("双击", isOn: $doubleClick)
        case .key:
            keyboardFields
        case .combo:
            comboPresets
            modifierFields
            keyboardFields
            if let usage, !KeyBinding.validComboUsage(usage) {
                Text("主键需使用有效的非修饰键键码。").foregroundStyle(.red)
            } else if modifiers == 0 {
                Text("请至少选择一个修饰键。").foregroundStyle(.red)
            }
        case .media:
            Picker("多媒体按键", selection: $mediaUsage) {
                choices(BindingNames.media, selected: mediaUsage, fallback: BindingNames.description(.media(mediaUsage)))
            }
        case .dpi:
            Picker("DPI 动作", selection: $dpiAction) {
                choices(BindingNames.dpi, selected: dpiAction, fallback: "DPI 动作 \(dpiAction)")
            }
        case .scroll:
            Picker("滚轮方向", selection: $scrollDirection) {
                Text("上滚").tag(0)
                Text("下滚").tag(1)
                Text("左滚").tag(2)
                Text("右滚").tag(3)
            }
        case .disabled:
            EmptyView()
        }
    }

    private var keyboardFields: some View {
        Group {
            Picker("常见键", selection: Binding<UInt8?>(
                get: { usage },
                set: { value in
                    if let value { usageText = String(format: "0x%02X", value) }
                }
            )) {
                if !BindingNames.keys.contains(where: { $0.value == usage }) {
                    Text("自定义键码").tag(usage)
                }
                ForEach(BindingNames.keys) { choice in
                    Text(choice.name).tag(Optional(choice.value))
                }
            }
            TextField("HID 键码", text: $usageText, prompt: Text("0x04 或 4"))
                .monospacedDigit()
            if usage == nil {
                Text("请输入 0–255 的十进制或十六进制键码。").foregroundStyle(.red)
            }
        }
    }

    private var modifierFields: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 7) {
            GridRow {
                ForEach(BindingNames.modifiers.prefix(4)) { modifier in
                    modifierToggle(modifier)
                }
            }
            GridRow {
                ForEach(BindingNames.modifiers.suffix(4)) { modifier in
                    modifierToggle(modifier)
                }
            }
        }
    }

    private func modifierToggle(_ modifier: BindingChoice<UInt8>) -> some View {
        Toggle(modifier.name, isOn: Binding(
            get: { modifiers & modifier.value != 0 },
            set: { enabled in
                if enabled {
                    modifiers |= modifier.value
                } else {
                    modifiers &= ~modifier.value
                }
            }
        ))
    }

    private var comboPresets: some View {
        let presets: [(String, UInt8, UInt8)] = [
            ("⌘C 复制", 8, 0x06), ("⌘V 粘贴", 8, 0x19), ("⌘X 剪切", 8, 0x1B),
            ("⌘Z 撤销", 8, 0x1D), ("⌘W 关闭标签", 8, 0x1A), ("⌃↑ 调度中心", 1, 0x52),
            ("⌃← 左切桌面", 1, 0x50), ("⌃→ 右切桌面", 1, 0x4F),
        ]
        return Menu("macOS 快捷键预设") {
            ForEach(presets, id: \.0) { name, mask, usage in
                Button(name) {
                    modifiers = mask
                    usageText = String(format: "0x%02X", usage)
                }
            }
        }
    }

    @ViewBuilder
    private func choices<Value: Hashable & Sendable>(_ choices: [BindingChoice<Value>], selected: Value, fallback: String) -> some View {
        ForEach(choices) { choice in Text(choice.name).tag(choice.value) }
        if !choices.contains(where: { $0.value == selected }) { Text(fallback).tag(selected) }
    }

    private var isRaw: Bool {
        if case .raw = original { return true }
        return false
    }

    private func loadOriginal() {
        switch original {
        case let .key(usage):
            kind = .key
            usageText = String(format: "0x%02X", usage)
        case let .combo(mask, usage):
            kind = .combo
            modifiers = mask
            usageText = String(format: "0x%02X", usage)
        case let .mouse(buttons, doubleClick):
            kind = .mouse
            mouseButton = buttons
            self.doubleClick = doubleClick
        case let .media(usage):
            kind = .media
            mediaUsage = usage
        case .disabled:
            kind = .disabled
        case let .dpi(action):
            kind = .dpi
            dpiAction = action
        case let .verticalScroll(direction):
            kind = .scroll
            scrollDirection = Int(direction) - 1
        case let .horizontalScroll(direction):
            kind = .scroll
            scrollDirection = Int(direction) + 1
        case .raw:
            kind = .original
        }
    }

    private func save() {
        guard let candidate, candidate != original, !saving else { return }
        saving = true
        saveError = nil
        Task {
            let saved = await model.save(candidate, for: key, session: session)
            saving = false
            if saved {
                dismiss()
            } else {
                saveError = model.error ?? "鼠标已断开连接。"
            }
        }
    }
}
