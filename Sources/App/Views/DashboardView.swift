import SwiftUI

/**
 * 誉风监控主面板 延续深蓝液态玻璃布局风格
 */
struct DashboardView: View {
    private enum PendingProtectedAction {
        case preset(YufengPresetMode)
        case customConfig(YufengFanConfig)
        case emergencyStop
        case rename
        case setPassword
    }

    @ObservedObject var controller: MonitorController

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

    private var isAlertTimestamp: Bool {
        controller.connectionState == .disconnected && controller.isAutoConnectEnabled
    }

    private var visibleFanChannelCount: Int {
        guard let rpms = controller.latestTelemetry?.fanRpms, rpms.count >= 3 else {
            return 2
        }
        return rpms[2] > 0 ? 3 : 2
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            YufengTheme.backgroundGradient
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    deviceHeaderBar
                    workModeSection
                    heroGlassCard
                    fanChannelsCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 28)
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
                    .padding(.bottom, 18)
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: $controller.isDevicePickerPresented) {
            DevicePickerSheet(controller: controller)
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
            TextField("0 清除，1-50000 设置", text: $newPasswordInput)
                .keyboardType(.numberPad)
            Button("取消", role: .cancel) {
                newPasswordInput = ""
            }
            Button("确认") {
                submitSetPassword()
            }
        }
    }

    private var deviceHeaderBar: some View {
        HStack(spacing: 12) {
            Button {
                controller.isDevicePickerPresented = true
            } label: {
                LiquidGlassTile(cornerRadius: 14) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 8, height: 8)
                        if let boundName = controller.boundDeviceName {
                            Text(boundName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(YufengTheme.textPrimary)
                                .lineLimit(1)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(YufengTheme.textPrimary)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(YufengTheme.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(controller.boundDeviceName ?? "选择设备")

            Spacer()

            HStack(spacing: 8) {
                LiquidGlassTile(cornerRadius: 14) {
                    Text(controller.connectionState.displayLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(statusDotColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }

                Menu {
                    if controller.isEmergencyStopActive {
                        Button {
                            requestProtectedAction(.emergencyStop)
                        } label: {
                            Label("恢复设置", systemImage: "arrow.uturn.backward.circle")
                        }
                        .disabled(controller.isSendingCommand)
                    } else {
                        Button(role: .destructive) {
                            requestProtectedAction(.emergencyStop)
                        } label: {
                            Label("一键关停", systemImage: "stop.circle")
                        }
                        .disabled(controller.isSendingCommand)
                    }

                    Button {
                        requestProtectedAction(.rename)
                    } label: {
                        Label("修改名称", systemImage: "pencil")
                    }
                    .disabled(controller.isSendingCommand)

                    Button {
                        requestProtectedAction(.setPassword)
                    } label: {
                        Label("设置密码", systemImage: "lock")
                    }
                    .disabled(controller.isSendingCommand)

                    Divider()

                    if controller.isAutoConnectEnabled {
                        Button(role: .destructive) {
                            controller.releaseBluetooth()
                            showFeedback("已断开蓝牙", isError: false)
                        } label: {
                            Label("断开蓝牙", systemImage: "power")
                        }
                    } else {
                        Button {
                            controller.enableAutoConnect()
                            showFeedback("已恢复连接", isError: false)
                        } label: {
                            Label("重新连接", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                } label: {
                    LiquidGlassTile(cornerRadius: 14) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(YufengTheme.textPrimary)
                            .frame(minWidth: 18, minHeight: 16)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                    }
                }
                .accessibilityLabel("设备管理")
            }
        }
    }

    private var heroGlassCard: some View {
        LiquidGlassTile(cornerRadius: 24) {
            HStack(spacing: 14) {
                VStack(spacing: 10) {
                    TemperatureGaugeRing(
                        tempC: controller.latestTelemetry?.controllerTempC,
                        warnTempC: controller.latestTelemetry?.warnTempC ?? 75,
                        subtitle: nil,
                        diameter: 126,
                        lineWidth: 11
                    )
                    Text(timestampDisplay)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            isAlertTimestamp ? YufengTheme.timestampAlert : YufengTheme.timestampNormal
                        )
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(minHeight: 20)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        metricTile(
                            icon: "wind",
                            value: controller.latestTelemetry.map { "\($0.fanDutyPercent)%" } ?? "",
                            tint: YufengTheme.tempLow
                        )
                        metricTile(
                            icon: "fanblades.fill",
                            value: controller.latestTelemetry.map { YufengFormatter.rpmText($0.peakFanRpm) } ?? "",
                            tint: YufengTheme.tempNormal
                        )
                    }
                    HStack(spacing: 10) {
                        metricTile(
                            icon: "bolt.fill",
                            value: controller.latestTelemetry.map { "\($0.initialPowerPercent)%" } ?? "",
                            tint: YufengTheme.tempLow
                        )
                        metricTile(
                            icon: (controller.latestTelemetry?.isForwardDirection ?? true) ? "arrow.clockwise" : "arrow.counterclockwise",
                            value: controller.latestTelemetry.map { $0.isForwardDirection ? "正向" : "反向" } ?? "",
                            tint: YufengTheme.textPrimary
                        )
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(18)
        }
    }

    private func metricTile(icon: String, value: String, tint: Color) -> some View {
        LiquidGlassTile(cornerRadius: 16) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                Text(value)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(YufengTheme.textPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .padding(.horizontal, 6)
        }
    }

    private var fanChannelsCard: some View {
        let rpms = controller.latestTelemetry?.fanRpms ?? [0, 0, 0]
        let hasTelemetry = controller.latestTelemetry != nil
        return LiquidGlassTile(cornerRadius: 20) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    ForEach(0..<visibleFanChannelCount, id: \.self) { index in
                        let rpmValue = index < rpms.count ? rpms[index] : 0
                        VStack(spacing: 4) {
                            Text("风扇 \(index + 1)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(YufengTheme.textSecondary)
                            Text(hasTelemetry ? "\(rpmValue)" : "")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(YufengTheme.textPrimary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(minHeight: 22)
                            Text(hasTelemetry ? "RPM" : "")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(YufengTheme.textSecondary.opacity(0.8))
                                .frame(minHeight: 13)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                        )
                    }
                }

                if let telemetry = controller.latestTelemetry {
                    HStack(spacing: 8) {
                        thresholdPill(label: "停", value: "\(telemetry.stopTempC)°")
                        thresholdPill(label: "启", value: "\(telemetry.startTempC)°")
                        thresholdPill(label: "全", value: "\(telemetry.fullTempC)°")
                        thresholdPill(label: "警", value: "\(telemetry.warnTempC)°")
                    }
                }
            }
            .padding(14)
        }
    }

    private var workModeSection: some View {
        LiquidGlassTile(cornerRadius: 20) {
            HStack(spacing: 10) {
                VStack(spacing: 10) {
                    presetModeButton(.silent, title: "静音", icon: "speaker.slash.fill")
                    presetModeButton(.performance, title: "暴力", icon: "flame.fill")
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    presetModeButton(.balanced, title: "均衡", icon: "gauge.medium")
                    presetModeButton(.turbo, title: "转把", icon: "speedometer")
                }
                .frame(maxWidth: .infinity)

                customModeButton
                    .frame(maxWidth: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
        }
    }

    private func presetModeButton(_ mode: YufengPresetMode, title: String, icon: String) -> some View {
        let isSelected = controller.latestTelemetry?.presetMode == mode
        return Button {
            requestProtectedAction(.preset(mode))
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? YufengTheme.backgroundBottom : YufengTheme.textPrimary)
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

    private var customModeButton: some View {
        let currentMode = controller.latestTelemetry?.presetMode
        let isSelected = currentMode == .custom || currentMode == .waterTurbo
        return Button {
            syncDraftFromTelemetry()
            customEditorErrorMessage = nil
            isCustomEditorPresented = true
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                Text("自定义")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? YufengTheme.backgroundBottom : YufengTheme.textPrimary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? YufengTheme.tempLow : Color.white.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
        .disabled(controller.isSendingCommand)
    }

    private func thresholdPill(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(YufengTheme.textSecondary)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(YufengTheme.textPrimary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }

    private var statusDotColor: Color {
        switch controller.connectionState {
        case .connected:
            return YufengTheme.tempNormal
        case .waiting:
            return YufengTheme.tempLow
        case .disconnected:
            return YufengTheme.timestampAlert
        }
    }

    private var timestampDisplay: String {
        guard let lastUpdatedAt = controller.lastUpdatedAt else {
            return ""
        }
        return YufengFormatter.timestampText(lastUpdatedAt)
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
        // 等待弹窗收起后再弹出系统密码框避免被 SwiftUI 丢弃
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
