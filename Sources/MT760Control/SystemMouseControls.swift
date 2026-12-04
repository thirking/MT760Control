import SwiftUI

struct SystemMouseControls: View {
    let model: SystemMouseModel
    var showsPresets = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            speedSlider("跟踪速度", value: Binding(
                get: { model.settings.tracking },
                set: { model.setSpeed($0, for: .tracking) }
            ), in: SystemMouseSettings.trackingRange)

            if showsPresets {
                HStack {
                    Menu("系统档位") {
                        ForEach(SystemMouseSettings.trackingPresets, id: \.self) { speed in
                            Button(speed.formatted()) { model.setSpeed(speed, for: .tracking) }
                        }
                    }
                    .fixedSize()
                    Button("重置跟踪速度") {
                        model.setSpeed(SystemMouseSettings.defaultTracking, for: .tracking)
                    }
                }
            }

            Toggle(isOn: Binding(
                get: { model.settings.pointerAcceleration },
                set: { model.setPointerAcceleration($0) }
            )) {
                Text("指针加速")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .accessibilityLabel("指针加速")

            speedSlider("滚轮速度", value: Binding(
                get: { model.settings.scroll },
                set: { model.setSpeed($0, for: .scroll) }
            ), in: SystemMouseSettings.scrollRange)

            if let error = model.error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func speedSlider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(2...4))))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Slider(value: value, in: range) { Text(title) }
                .labelsHidden()
        }
    }
}
