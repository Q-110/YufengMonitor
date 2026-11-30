import SwiftUI

/**
 * 誉风土豆蓝牙调参与设备管理弹窗
 */
struct FanTuningSheet: View {
    private enum PendingProtectedAction {
        case preset(YufengPresetMode)
        case customConfig(YufengFanConfig)
        case emergencyStop
        case rename
        case setPassword
    }

    @ObservedObject var controller: MonitorController
    @Environment(\.dismiss) private var dismiss

    @State private var draftConfig: YufengFanConfig = .balanced
    @State private var isCustomEditorPresented = false
    @State private var customEditorErrorMessage: String?
    @State private var isUnlockAlertPresented = false
    @State private var isRenameAlertPresented = false
    @State private var isPasswordAlertPresented = false
    @State private var unlockPasswordInput = ""
    @State private var renameSuffixInput = ""
    @State private var newPasswordInput = ""
    @State private var pendingAction: PendingProtectedAction?
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false
    @State private var feedbackDismissTask: Task<Void, Never>?

    private let presetColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                YufengTheme.backgroundGradient
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        presetSection
                        deviceControlSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 36)
                }

                if let feedbackMessage {
                    Text(feedbackMessage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(feedbackIsError ? YufengTheme.tempHigh.opacity(0.92) : YufengTheme.tempNormal.opacity(0.92))
                        )
                        .padding(.bottom, 16)
                        .transition(.opacity)
                }
            }
            .navigationTitle("参数设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                syncDraftFromTelemetry()
            }
            .sheet(isPresented: $isCustomEditorPresented) {
                CustomParametersSheet(
                    draftConfig: $draftConfig,
                    isSending: controller.isSendingCommand,
                    errorMessage: customEditorErrorMessage,
                    onApply: {
                        submitCustomConfigFromEditor()
                    }
                )
            }
            .alert("解锁设备", isPresented: $isUnlockAlertPresented) {
                TextField("1-50000", text: $unlockPasswordInput)
                    .keyboardType(.numberPad)
                Button("取消", role: .cancel) {
                    pendingAction = nil
                    unlockPasswordInput = ""
                }
                Button("解锁") {
                    submitUnlock()
                }
            }
            .alert("修改名称", isPresented: $isRenameAlertPresented) {
                TextField("YuF 后缀", text: $renameSuffixInput)
                    .autocorrectionDisabled()
                Button("取消", role: .cancel) {
                    renameSuffixInput = ""
                }
                Button("确认") {
                    submitRename()
                }
            }
            .alert("设置密码", isPresented: $isPasswordAlertPresented) {
                TextField("0-50000", text: $newPasswordInput)
                    .keyboardType(.numberPad)
                Button("取消", role: .cancel) {
                    newPasswordInput = ""
                }
                Button("确认") {
                    submitSetPassword()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var presetSection: some View {
        LiquidGlassTile(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text("工作模式")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(YufengTheme.textSecondary)

                LazyVGrid(columns: presetColumns, spacing: 10) {
                    ForEach(YufengPresetMode.allGridModes, id: \.self) { mode in
                        let isSelected = controller.latestTelemetry?.presetMode == mode
                        Button {
                            if mode == .custom {
                                syncDraftFromTelemetry()
                                customEditorErrorMessage = nil
                                isCustomEditorPresented = true
                            } else {
                                requestProtectedAction(.preset(mode))
                            }
                        } label: {
                            Text(mode.displayName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(isSelected ? YufengTheme.backgroundBottom : YufengTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? YufengTheme.tempLow : Color.white.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(controller.isSendingCommand)
                    }
                }
            }
            .padding(16)
        }
    }

    private var deviceControlSection: some View {
        LiquidGlassTile(cornerRadius: 20) {
            VStack(spacing: 12) {
                Button {
                    requestProtectedAction(.emergencyStop)
                } label: {
                    Text(controller.isEmergencyStopActive ? "恢复设置" : "一键关停")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(controller.isEmergencyStopActive ? YufengTheme.tempNormal.opacity(0.85) : YufengTheme.tempHigh.opacity(0.85))
                        )
                }
                .buttonStyle(.plain)
                .disabled(controller.isSendingCommand)

                if let lockStatus = controller.lockStatus {
                    HStack(spacing: 8) {
                        Image(systemName: lockStatus == .locked ? "lock.fill" : "lock.open.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(lockStatus == .locked ? YufengTheme.timestampAlert : YufengTheme.tempNormal)
                        Text(lockStatus == .locked ? "已锁定" : "已解锁")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YufengTheme.textPrimary)
                        Spacer()
                        if lockStatus == .locked {
                            Button("解锁") {
                                pendingAction = nil
                                unlockPasswordInput = ""
                                isUnlockAlertPresented = true
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YufengTheme.tempLow)
                        }
                    }
                    .padding(.vertical, 4)
                }

                HStack(spacing: 10) {
                    Button {
                        requestProtectedAction(.rename)
                    } label: {
                        Text("修改名称")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YufengTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.isSendingCommand)

                    Button {
                        requestProtectedAction(.setPassword)
                    } label: {
                        Text("设置密码")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YufengTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.isSendingCommand)
                }

                Button {
                    if controller.isAutoConnectEnabled {
                        controller.releaseBluetooth()
                    } else {
                        controller.enableAutoConnect()
                    }
                } label: {
                    Text(controller.isAutoConnectEnabled ? "断开蓝牙" : "重新连接")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(controller.isAutoConnectEnabled ? YufengTheme.textSecondary : YufengTheme.tempLow)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
    }

    private func syncDraftFromTelemetry() {
        if let telemetry = controller.latestTelemetry {
            draftConfig = YufengFanConfig(from: telemetry)
        }
    }

    private func submitCustomConfigFromEditor() {
        let config = draftConfig
        if controller.isDeviceLocked {
            dismissCustomEditorAndRequestUnlock(for: .customConfig(config))
            return
        }
        customEditorErrorMessage = nil
        Task {
            let result = await controller.applyCustomConfig(config)
            switch result {
            case .success(let message):
                isCustomEditorPresented = false
                showFeedback(message, isError: false)
            case .locked:
                dismissCustomEditorAndRequestUnlock(for: .customConfig(config))
            case .unsupported:
                customEditorErrorMessage = "当前硬件不支持"
            case .failed(let message):
                customEditorErrorMessage = message
            }
        }
    }

    private func dismissCustomEditorAndRequestUnlock(for action: PendingProtectedAction) {
        pendingAction = action
        unlockPasswordInput = ""
        isCustomEditorPresented = false
        // 等待二级弹窗收起后再弹出系统密码框避免被 SwiftUI 丢弃
        Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            isUnlockAlertPresented = true
        }
    }

    private func requestProtectedAction(_ action: PendingProtectedAction) {
        if controller.isDeviceLocked {
            pendingAction = action
            unlockPasswordInput = ""
            isUnlockAlertPresented = true
            return
        }
        executeProtectedAction(action)
    }

    private func executeProtectedAction(_ action: PendingProtectedAction) {
        switch action {
        case .preset(let preset):
            Task {
                let result = await controller.applyPreset(preset)
                if case .success = result, let presetConfig = YufengFanConfig.preset(preset) {
                    draftConfig = presetConfig
                }
                handleCommandResult(result, retryAction: action)
            }
        case .customConfig(let config):
            Task {
                let result = await controller.applyCustomConfig(config)
                handleCommandResult(result, retryAction: action)
            }
        case .emergencyStop:
            Task {
                let result = await controller.toggleEmergencyStop()
                handleCommandResult(result, retryAction: action)
            }
        case .rename:
            if let currentName = controller.boundDeviceName,
               currentName.hasPrefix(YufengProtocolSpec.defaultNamePrefix) {
                renameSuffixInput = String(currentName.dropFirst(YufengProtocolSpec.defaultNamePrefix.count))
                    .trimmingCharacters(in: .whitespaces)
            } else {
                renameSuffixInput = ""
            }
            isRenameAlertPresented = true
        case .setPassword:
            newPasswordInput = ""
            isPasswordAlertPresented = true
        }
    }

    private func submitUnlock() {
        let trimmed = unlockPasswordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        unlockPasswordInput = ""
        guard let password = Int(trimmed) else {
            showFeedback("解锁密码范围为 1-50000", isError: true)
            return
        }
        let followUp = pendingAction
        pendingAction = nil
        Task {
            let result = await controller.unlockDevice(password: password)
            switch result {
            case .success(let message):
                showFeedback(message, isError: false)
                if let followUp {
                    executeProtectedAction(followUp)
                }
            case .unsupported:
                showFeedback("当前硬件不支持", isError: true)
            case .locked:
                showFeedback("密码错误", isError: true)
            case .failed(let message):
                showFeedback(message, isError: true)
            }
        }
    }

    private func submitRename() {
        let suffix = renameSuffixInput
        renameSuffixInput = ""
        Task {
            let result = await controller.renameDevice(suffix: suffix)
            handleCommandResult(result, retryAction: .rename)
        }
    }

    private func submitSetPassword() {
        let trimmed = newPasswordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        newPasswordInput = ""
        guard let password = Int(trimmed) else {
            showFeedback("密码范围为 0-50000", isError: true)
            return
        }
        Task {
            let result = await controller.setPassword(password)
            handleCommandResult(result, retryAction: .setPassword)
        }
    }

    private func handleCommandResult(_ result: TuningCommandResult, retryAction: PendingProtectedAction) {
        switch result {
        case .success(let message):
            showFeedback(message, isError: false)
        case .locked:
            pendingAction = retryAction
            unlockPasswordInput = ""
            isUnlockAlertPresented = true
        case .unsupported:
            showFeedback("当前硬件不支持", isError: true)
        case .failed(let message):
            showFeedback(message, isError: true)
        }
    }

    private func showFeedback(_ message: String, isError: Bool) {
        feedbackDismissTask?.cancel()
        feedbackIsError = isError
        withAnimation(.easeInOut(duration: 0.2)) {
            feedbackMessage = message
        }
        feedbackDismissTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else {
                return
            }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    feedbackMessage = nil
                }
            }
        }
    }
}

/**
 * 自定义温控参数编辑弹窗
 */
private struct CustomParametersSheet: View {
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
