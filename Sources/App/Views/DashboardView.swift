import SwiftUI

/**
 * 誉风监控主面板 使用温度优先的原生分组卡片布局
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
    @State private var didTriggerCustomLongPress = false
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
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        deviceHeaderBar
                        temperatureOverviewCard
                        workModeSection
                        fanChannelsCard
                        temperatureThresholdsSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }

                if let feedbackMessage {
                    Text(feedbackMessage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(feedbackIsError ? Color.red : Color.green)
                        )
                        .padding(.bottom, 18)
                        .transition(.opacity)
                }
            }
            .navigationTitle("誉风监控")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    deviceManagementMenu
                }
            }
        }
        .sheet(isPresented: $controller.isDevicePickerPresented) {
            DevicePickerSheet(controller: controller)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isCustomEditorPresented, onDismiss: {
            didTriggerCustomLongPress = false
        }) {
            CustomParametersSheet(
                draftConfig: $draftConfig,
                isSending: controller.isSendingCommand,
                errorMessage: customEditorErrorMessage,
                onApply: {
                    submitCustomConfigFromEditor()
                }
            )
            .presentationDragIndicator(.visible)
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
        Button {
            controller.isDevicePickerPresented = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "fanblades.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.blue)
                    .frame(width: 40, height: 40)
                    .background(Color.blue.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(controller.boundDeviceName ?? "选择设备")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 6, height: 6)
                        Text(controller.connectionState.displayLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                Text(timestampDisplay)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isAlertTimestamp ? Color.orange : Color.secondary)
                    .lineLimit(1)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(controller.boundDeviceName ?? "选择设备")
    }

    private var deviceManagementMenu: some View {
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
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 22))
        }
        .accessibilityLabel("设备管理")
    }

    private var temperatureOverviewCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("控制器温度")
                    .font(.subheadline)
                Spacer()
                Image(systemName: "thermometer.medium")
                    .font(.system(size: 18))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.top, 16)

            ZStack {
                Circle()
                    .stroke(Color(.tertiarySystemFill), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: YufengTheme.temperatureProgress(tempC: controller.latestTelemetry?.controllerTempC))
                    .stroke(
                        temperatureTint,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 4) {
                    Text(controller.latestTelemetry.map { String(format: "%.1f", $0.controllerTempC) } ?? "")
                        .font(.system(size: 38, weight: .semibold, design: .rounded))
                        .foregroundStyle(temperatureTint)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(minHeight: 44)
                    Text(controller.latestTelemetry == nil ? "" : "°C")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 20)
                }
                .padding(.horizontal, 14)
            }
            .frame(width: 132, height: 132)
            .padding(.vertical, 14)

            Divider()
                .padding(.horizontal, 16)

            HStack(spacing: 0) {
                metricReading(
                    title: "风速",
                    value: controller.latestTelemetry.map { "\($0.fanDutyPercent)" } ?? "",
                    unit: "%"
                )
                Divider()
                    .frame(height: 36)
                metricReading(
                    title: "最高转速",
                    value: controller.latestTelemetry.map { YufengFormatter.rpmText($0.peakFanRpm) } ?? "",
                    unit: "RPM"
                )
                Divider()
                    .frame(height: 36)
                metricReading(
                    title: "初始输出",
                    value: controller.latestTelemetry.map { "\($0.initialPowerPercent)" } ?? "",
                    unit: "%"
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func metricReading(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                if !value.isEmpty {
                    Text(unit)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 29)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }

    private var fanChannelsCard: some View {
        let rpms = controller.latestTelemetry?.fanRpms ?? [0, 0, 0]
        let hasTelemetry = controller.latestTelemetry != nil
        return VStack(alignment: .leading, spacing: 10) {
            Text("风扇转速")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 4)

            HStack(spacing: 0) {
                ForEach(0..<visibleFanChannelCount, id: \.self) { index in
                    let rpmValue = index < rpms.count ? rpms[index] : 0
                    if index > 0 {
                        Divider()
                            .frame(height: 54)
                    }
                    VStack(spacing: 7) {
                        HStack(spacing: 5) {
                            Image(systemName: "fanblades.fill")
                                .foregroundStyle(.blue)
                            Text("风扇 \(index + 1)")
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption)

                        Text(hasTelemetry ? "\(rpmValue)" : "")
                            .font(.system(size: 27, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(minHeight: 32)
                        Text(hasTelemetry ? "RPM" : "")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(minHeight: 13)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)
                }
            }
            .padding(.vertical, 14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    @ViewBuilder
    private var temperatureThresholdsSection: some View {
        if let telemetry = controller.latestTelemetry {
            VStack(alignment: .leading, spacing: 10) {
                Text("温控阈值")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        thresholdReading(title: "停止温度", value: "\(telemetry.stopTempC)°")
                        Divider()
                            .frame(height: 24)
                        thresholdReading(title: "启动温度", value: "\(telemetry.startTempC)°")
                    }
                    Divider()
                    HStack(spacing: 0) {
                        thresholdReading(title: "全速温度", value: "\(telemetry.fullTempC)°")
                        Divider()
                            .frame(height: 24)
                        thresholdReading(title: "报警温度", value: "\(telemetry.warnTempC)°", tint: .orange)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var workModeSection: some View {
        HStack(spacing: 3) {
            presetModeButton(.silent, title: "静音", icon: "speaker.slash.fill")
            presetModeButton(.balanced, title: "均衡", icon: "gauge.medium")
            presetModeButton(.performance, title: "暴力", icon: "flame.fill")
            customModeButton
        }
        .padding(5)
        .background(Color(.tertiarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func presetModeButton(_ mode: YufengPresetMode, title: String, icon: String) -> some View {
        let isSelected = controller.latestTelemetry?.presetMode == mode
        return Button {
            requestProtectedAction(.preset(mode))
        } label: {
            modeTileLabel(title: title, icon: icon, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .disabled(controller.isSendingCommand)
    }

    private var customModeButton: some View {
        let isSelected = controller.latestTelemetry?.presetMode == .custom
        return Button {
            if didTriggerCustomLongPress {
                didTriggerCustomLongPress = false
                return
            }
            if !isSelected, let savedConfig = controller.savedCustomConfig {
                requestProtectedAction(.customConfig(savedConfig))
            }
        } label: {
            modeTileLabel(title: "自定义", icon: "slider.horizontal.3", isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                guard !controller.isSendingCommand else {
                    return
                }
                didTriggerCustomLongPress = true
                openCustomParametersEditor()
            }
        )
        .disabled(controller.isSendingCommand)
    }

    private func modeTileLabel(title: String, icon: String, isSelected: Bool) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(isSelected ? Color.blue : Color.secondary)
        .frame(maxWidth: .infinity, minHeight: 62)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color(.secondarySystemGroupedBackground) : Color.clear)
        )
    }

    private func thresholdReading(title: String, value: String, tint: Color = .primary) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, minHeight: 55)
        .padding(.horizontal, 12)
    }

    private var temperatureTint: Color {
        switch YufengTheme.temperatureColor(
            tempC: controller.latestTelemetry?.controllerTempC,
            warnTempC: controller.latestTelemetry?.warnTempC ?? 75
        ) {
        case YufengTheme.tempLow:
            return .blue
        case YufengTheme.tempNormal:
            return .green
        case YufengTheme.tempWarm:
            return .orange
        case YufengTheme.tempHigh:
            return .red
        default:
            return .secondary
        }
    }

    private var statusDotColor: Color {
        switch controller.connectionState {
        case .connected:
            return .green
        case .waiting:
            return .blue
        case .disconnected:
            return .orange
        }
    }

    private var timestampDisplay: String {
        guard let lastUpdatedAt = controller.lastUpdatedAt else {
            return ""
        }
        return YufengFormatter.timestampText(lastUpdatedAt)
    }

    private func openCustomParametersEditor() {
        var nextConfig: YufengFanConfig
        if let telemetry = controller.latestTelemetry,
           telemetry.presetMode == .custom,
           !controller.isEmergencyStopActive {
            nextConfig = YufengFanConfig(from: telemetry)
        } else if let savedConfig = controller.savedCustomConfig {
            nextConfig = savedConfig
        } else if let telemetry = controller.latestTelemetry {
            nextConfig = YufengFanConfig(from: telemetry)
        } else {
            nextConfig = .balanced
        }
        nextConfig.controlMode = .tempControl
        nextConfig.isForwardDirection = true
        draftConfig = nextConfig
        customEditorErrorMessage = nil
        isCustomEditorPresented = true
    }

    private func submitCustomConfigFromEditor() {
        var config = draftConfig
        config.controlMode = .tempControl
        config.isForwardDirection = true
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
