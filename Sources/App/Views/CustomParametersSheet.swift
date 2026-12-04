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
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 0) {
                        ForEach(ParameterField.allCases, id: \.self) { field in
                            if field != .stopTemp {
                                Divider()
                            }
                            parameterInputRow(for: field)
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 4)
                    }

                    Button {
                        commitAllFields()
                        focusedField = nil
                        onApply()
                    } label: {
                        Text("应用参数")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color.blue)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSending)
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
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
    }

    private func parameterInputRow(for field: ParameterField) -> some View {
        HStack(spacing: 10) {
            Text(field.title)
                .font(.system(size: 14))
                .foregroundStyle(.primary)

            Spacer(minLength: 8)

            HStack(spacing: 3) {
                TextField("", text: textBinding(for: field))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundStyle(.blue)
                    .monospacedDigit()
                    .focused($focusedField, equals: field)
                    .accessibilityLabel(field.title)
                    .frame(width: 40)

                Text(field.unit)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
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
        .frame(minHeight: 73)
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
