import SwiftUI

/**
 * 自定义温控参数编辑弹窗
 */
struct CustomParametersSheet: View {
    private enum ParameterField: Hashable, CaseIterable {
        case stopTemp
        case startTemp
        case fullTemp
        case warnTemp
        case initialPower

        var title: String {
            switch self {
            case .stopTemp:
                return "停止温度"
            case .startTemp:
                return "启动温度"
            case .fullTemp:
                return "全速温度"
            case .warnTemp:
                return "报警温度"
            case .initialPower:
                return "初始输出"
            }
        }

        var unit: String {
            self == .initialPower ? "%" : "°C"
        }

        var range: ClosedRange<Int> {
            self == .initialPower ? 0...100 : 0...99
        }
    }

    @Binding var draftConfig: YufengFanConfig
    let isSending: Bool
    let errorMessage: String?
    let onApply: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var fieldTexts: [ParameterField: String]
    @FocusState private var focusedField: ParameterField?

    init(
        draftConfig: Binding<YufengFanConfig>,
        isSending: Bool,
        errorMessage: String?,
        onApply: @escaping () -> Void
    ) {
        self._draftConfig = draftConfig
        self.isSending = isSending
        self.errorMessage = errorMessage
        self.onApply = onApply
        let initial = draftConfig.wrappedValue
        self._fieldTexts = State(initialValue: [
            .stopTemp: "\(initial.stopTempC)",
            .startTemp: "\(initial.startTempC)",
            .fullTemp: "\(initial.fullTempC)",
            .warnTemp: "\(initial.warnTempC)",
            .initialPower: "\(initial.initialPowerPercent)"
        ])
    }

    var body: some View {
        NavigationStack {
            ZStack {
                YufengTheme.backgroundGradient
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        LiquidGlassTile(cornerRadius: 20) {
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(ParameterField.allCases, id: \.self) { field in
                                    parameterInputRow(for: field)
                                }

                                if let errorMessage {
                                    Text(errorMessage)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(YufengTheme.timestampAlert)
                                }

                                Button {
                                    commitAllFields()
                                    focusedField = nil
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
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("自定义参数")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        commitAllFields()
                        focusedField = nil
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                syncAllFieldTextsFromConfig()
            }
            .onChange(of: focusedField) { oldField, _ in
                if let oldField {
                    commitField(oldField)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func parameterInputRow(for field: ParameterField) -> some View {
        let isFocused = focusedField == field
        return HStack(spacing: 10) {
            Text(field.title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(YufengTheme.textPrimary)

            Spacer(minLength: 8)

            HStack(spacing: 3) {
                TextField("", text: textBinding(for: field))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(YufengTheme.tempLow)
                    .monospacedDigit()
                    .focused($focusedField, equals: field)
                    .accessibilityLabel(field.title)
                    .frame(width: 40)

                Text(field.unit)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(YufengTheme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(isFocused ? 0.14 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isFocused ? YufengTheme.tempLow.opacity(0.85) : Color.white.opacity(0.10),
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = field
            }

            Stepper(
                field.title,
                value: stepperBinding(for: field),
                in: field.range
            )
            .labelsHidden()
        }
    }

    private func textBinding(for field: ParameterField) -> Binding<String> {
        Binding(
            get: { fieldTexts[field] ?? "\(configValue(for: field))" },
            set: { newValue in
                let digitsOnly = newValue.filter { $0.isASCII && $0.isNumber }
                let limited = String(digitsOnly.prefix(3))
                fieldTexts[field] = limited
                if let parsed = Int(limited), field.range.contains(parsed) {
                    setConfigValue(parsed, for: field)
                }
            }
        )
    }

    private func stepperBinding(for field: ParameterField) -> Binding<Int> {
        Binding(
            get: { configValue(for: field) },
            set: { newValue in
                commitAllFields()
                focusedField = nil
                setConfigValue(newValue, for: field)
                fieldTexts[field] = "\(configValue(for: field))"
            }
        )
    }

    private func configValue(for field: ParameterField) -> Int {
        switch field {
        case .stopTemp:
            return draftConfig.stopTempC
        case .startTemp:
            return draftConfig.startTempC
        case .fullTemp:
            return draftConfig.fullTempC
        case .warnTemp:
            return draftConfig.warnTempC
        case .initialPower:
            return draftConfig.initialPowerPercent
        }
    }

    private func setConfigValue(_ value: Int, for field: ParameterField) {
        let clamped = min(max(value, field.range.lowerBound), field.range.upperBound)
        switch field {
        case .stopTemp:
            draftConfig.stopTempC = clamped
        case .startTemp:
            draftConfig.startTempC = clamped
        case .fullTemp:
            draftConfig.fullTempC = clamped
        case .warnTemp:
            draftConfig.warnTempC = clamped
        case .initialPower:
            draftConfig.initialPowerPercent = clamped
        }
    }

    private func commitField(_ field: ParameterField) {
        let text = fieldTexts[field] ?? ""
        if let parsed = Int(text) {
            setConfigValue(parsed, for: field)
        }
        fieldTexts[field] = "\(configValue(for: field))"
    }

    private func commitAllFields() {
        for field in ParameterField.allCases {
            commitField(field)
        }
    }

    private func syncAllFieldTextsFromConfig() {
        for field in ParameterField.allCases {
            fieldTexts[field] = "\(configValue(for: field))"
        }
    }
}
