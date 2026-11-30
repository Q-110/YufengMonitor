import SwiftUI

/**
 * 自定义温控参数编辑弹窗
 */
struct CustomParametersSheet: View {
    @Binding var draftConfig: YufengFanConfig
    let isSending: Bool
    let errorMessage: String?
    let onApply: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                YufengTheme.backgroundGradient
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        LiquidGlassTile(cornerRadius: 20) {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(spacing: 12) {
                                    Text("控制方式")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(YufengTheme.textPrimary)
                                    Spacer()
                                    Picker("控制方式", selection: $draftConfig.controlMode) {
                                        Text("自动温控").tag(YufengControlMode.tempControl)
                                        Text("转把模式").tag(YufengControlMode.turbo)
                                    }
                                    .pickerStyle(.segmented)
                                    .frame(maxWidth: 190)
                                }

                                HStack(spacing: 12) {
                                    Text("时序方向")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(YufengTheme.textPrimary)
                                    Spacer()
                                    Picker("时序方向", selection: $draftConfig.isForwardDirection) {
                                        Text("正向").tag(true)
                                        Text("反向").tag(false)
                                    }
                                    .pickerStyle(.segmented)
                                    .frame(maxWidth: 190)
                                }

                                parameterStepperRow(title: "停止温度", value: $draftConfig.stopTempC, range: 0...99, unit: "°C")
                                parameterStepperRow(title: "启动温度", value: $draftConfig.startTempC, range: 0...99, unit: "°C")
                                parameterStepperRow(title: "全速温度", value: $draftConfig.fullTempC, range: 0...99, unit: "°C")
                                parameterStepperRow(title: "报警温度", value: $draftConfig.warnTempC, range: 0...99, unit: "°C")
                                parameterStepperRow(title: "初始输出", value: $draftConfig.initialPowerPercent, range: 0...100, unit: "%")

                                if let errorMessage {
                                    Text(errorMessage)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(YufengTheme.timestampAlert)
                                }

                                Button {
                                    onApply()
                                } label: {
                                    Text("应用参数")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(YufengTheme.backgroundBottom)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 13)
                                        .background(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .fill(YufengTheme.tempLow)
                                        )
                                }
                                .buttonStyle(.plain)
                                .disabled(isSending)
                            }
                            .padding(16)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("自定义参数")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func parameterStepperRow(
        title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        unit: String
    ) -> some View {
        Stepper(value: value, in: range) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(YufengTheme.textPrimary)
                Spacer()
                Text("\(value.wrappedValue)\(unit)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(YufengTheme.tempLow)
                    .monospacedDigit()
            }
        }
    }
}
