import CoreBluetooth
import Foundation

/**
 * 调参指令执行结果
 */
enum TuningCommandResult: Equatable {
    case success(String)
    case locked
    case unsupported
    case failed(String)
}

/**
 * 协调蓝牙管理器与灵动岛实时活动的主状态控制器
 */
@MainActor
final class MonitorController: ObservableObject {
    static let shared = MonitorController()

    @Published private(set) var boundDeviceName: String?
    @Published private(set) var hasBoundDevice = false
    @Published private(set) var connectionState: YufengConnectionState = .disconnected
    @Published private(set) var operatingMode: BLEOperatingMode = .released
    @Published private(set) var isAutoConnectEnabled = false
    @Published private(set) var latestTelemetry: YufengTelemetry?
    @Published private(set) var lastUpdatedAt: Date?
    @Published private(set) var lockStatus: YufengLockAck?
    @Published private(set) var isEmergencyStopActive = false
    @Published private(set) var savedCustomConfig: YufengFanConfig?
    @Published private(set) var isScanning = false
    @Published private(set) var discoveredDevices: [DiscoveredFanDevice] = []
    @Published private(set) var isSendingCommand = false
    @Published var isDevicePickerPresented = false

    private let bleManager = BLEFanManager()
    private let liveActivity = LiveActivityCoordinator()

    var isDeviceLocked: Bool {
        lockStatus == .locked
    }

    private init() {
        bindCallbacks()
        liveActivity.restoreExistingIfNeeded()
        syncFromBLE()
        ensureLiveActivityRunning()
    }

    /**
     * 前台激活时自动补起或同步灵动岛
     */
    func handleAppDidBecomeActive() {
        liveActivity.restoreExistingIfNeeded()
        ensureLiveActivityRunning()
    }

    /**
     * 处理从灵动岛或快捷指令打开的自定义 URL 指令
     */
    func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "yufengmonitor" else {
            return
        }
        switch url.host?.lowercased() {
        case "release", "stop":
            releaseBluetooth()
        case "connect", "start":
            enableAutoConnect()
        case "open":
            ensureLiveActivityRunning()
        default:
            break
        }
    }

    /**
     * 恢复常驻靠近自动连接并自动开启灵动岛
     */
    func enableAutoConnect() {
        guard bleManager.hasBoundDevice else {
            isDevicePickerPresented = true
            return
        }
        bleManager.enableAutoConnect()
        syncFromBLE()
        ensureLiveActivityRunning()
    }

    /**
     * 手动释放蓝牙并同步关闭灵动岛 方便切回微信誉风助手调参
     */
    func releaseBluetooth() {
        bleManager.releaseBluetooth()
        syncFromBLE()
        Task {
            await liveActivity.endAll(finalState: nil)
        }
    }

    /**
     * 在已绑定且处于常驻连接模式时自动维持灵动岛开启
     */
    func ensureLiveActivityRunning() {
        guard bleManager.hasBoundDevice && bleManager.isAutoConnectEnabled else {
            return
        }
        let deviceName = bleManager.boundDeviceName ?? YufengProtocolSpec.defaultNamePrefix
        let initialState = YufengFanAttributes.ContentState.from(
            telemetry: bleManager.latestTelemetry,
            connectionState: bleManager.connectionState,
            updatedAt: bleManager.lastUpdatedAt ?? Date()
        )
        Task {
            try? await liveActivity.start(deviceName: deviceName, initialState: initialState)
        }
    }

    /**
     * 切换官方预设档位
     */
    func applyPreset(_ preset: YufengPresetMode) async -> TuningCommandResult {
        guard let config = YufengFanConfig.preset(preset) else {
            return .failed("无效预设")
        }
        return await sendConfigCommand(config, clearEmergency: true, successLabel: preset.displayName)
    }

    /**
     * 下发自定义温控参数
     */
    func applyCustomConfig(_ config: YufengFanConfig) async -> TuningCommandResult {
        let targetMode = config.inferredPresetMode
        let successLabel: String
        if config.isCustomModeConfig {
            successLabel = config == .emergencyStop ? "参数已下发" : "自定义已应用"
        } else {
            successLabel = "参数已下发（匹配\(targetMode.displayName)）"
        }
        let result = await sendConfigCommand(config, clearEmergency: true, successLabel: successLabel)
        if case .success = result, config.isCustomModeConfig, config != .emergencyStop {
            bleManager.saveCustomConfig(config)
            syncFromBLE()
        }
        return result
    }

    /**
     * 切换一键关停或恢复关停前配置
     */
    func toggleEmergencyStop() async -> TuningCommandResult {
        if let original = bleManager.emergencyOriginalConfig {
            return await sendConfigCommand(original, clearEmergency: true, successLabel: "已恢复设置")
        }
        guard connectionState == .connected, let telemetry = latestTelemetry else {
            return .failed("设备未连接")
        }
        let snapshot = YufengFanConfig(from: telemetry)
        let result = await sendConfigCommand(.emergencyStop, clearEmergency: false, successLabel: "已关停")
        if case .success = result {
            bleManager.saveEmergencyOriginalConfig(snapshot)
        }
        return result
    }

    /**
     * 发送密码解锁设备
     */
    func unlockDevice(password: Int) async -> TuningCommandResult {
        guard !isSendingCommand else {
            return .failed("指令发送中")
        }
        let payload: Data
        do {
            payload = try YufengProtocolSpec.encodeUnlockCommand(password)
        } catch {
            return .failed(error.localizedDescription)
        }
        isSendingCommand = true
        defer { isSendingCommand = false }

        switch await bleManager.sendCommand(payload) {
        case .unlocked:
            syncFromBLE()
            return .success("已解锁")
        case .locked:
            syncFromBLE()
            return .failed("密码错误")
        case .timeout:
            return .unsupported
        case .notConnected:
            return .failed("设备未连接")
        }
    }

    /**
     * 修改控制盒蓝牙广播名称后缀
     */
    func renameDevice(suffix: String) async -> TuningCommandResult {
        guard !isSendingCommand else {
            return .failed("指令发送中")
        }
        let payload: Data
        do {
            payload = try YufengProtocolSpec.encodeRenameCommand(suffix: suffix)
        } catch {
            return .failed(error.localizedDescription)
        }
        isSendingCommand = true
        defer { isSendingCommand = false }

        switch await bleManager.sendCommand(payload) {
        case .unlocked:
            let updatedName = (YufengProtocolSpec.defaultNamePrefix + suffix).trimmingCharacters(in: .whitespaces)
            bleManager.updateBoundDeviceName(updatedName)
            syncFromBLE()
            ensureLiveActivityRunning()
            return .success("改名成功")
        case .locked:
            syncFromBLE()
            return .locked
        case .timeout:
            return .unsupported
        case .notConnected:
            return .failed("设备未连接")
        }
    }

    /**
     * 设置或清除设备访问密码
     */
    func setPassword(_ password: Int) async -> TuningCommandResult {
        guard !isSendingCommand else {
            return .failed("指令发送中")
        }
        let payload: Data
        do {
            payload = try YufengProtocolSpec.encodeSetPasswordCommand(password)
        } catch {
            return .failed(error.localizedDescription)
        }
        isSendingCommand = true
        defer { isSendingCommand = false }

        switch await bleManager.sendCommand(payload) {
        case .unlocked:
            syncFromBLE()
            return .success(password == 0 ? "已取消密码" : "密码已更新")
        case .locked:
            syncFromBLE()
            return .locked
        case .timeout:
            return .unsupported
        case .notConnected:
            return .failed("设备未连接")
        }
    }

    func startDeviceScan() {
        bleManager.startScanning()
        syncFromBLE()
    }

    func stopDeviceScan() {
        bleManager.stopScanning()
        syncFromBLE()
    }

    func selectDevice(_ device: DiscoveredFanDevice) {
        bleManager.bindDevice(device)
        isDevicePickerPresented = false
        syncFromBLE()
        ensureLiveActivityRunning()
    }

    func unbindDevice() {
        bleManager.clearBoundDevice()
        syncFromBLE()
        Task {
            await liveActivity.endAll(finalState: nil)
        }
    }

    private func sendConfigCommand(
        _ config: YufengFanConfig,
        clearEmergency: Bool,
        successLabel: String
    ) async -> TuningCommandResult {
        guard !isSendingCommand else {
            return .failed("指令发送中")
        }
        let payload: Data
        do {
            payload = try YufengProtocolSpec.encodeConfigCommand(config)
        } catch {
            return .failed(error.localizedDescription)
        }
        isSendingCommand = true
        defer { isSendingCommand = false }

        switch await bleManager.sendCommand(payload) {
        case .unlocked, .timeout:
            if clearEmergency && bleManager.isEmergencyStopActive {
                bleManager.saveEmergencyOriginalConfig(nil)
            }
            syncFromBLE()
            return .success(successLabel)
        case .locked:
            syncFromBLE()
            return .locked
        case .notConnected:
            return .failed("设备未连接")
        }
    }

    private func bindCallbacks() {
        bleManager.onStateChanged = { [weak self] in
            Task { @MainActor in
                self?.syncFromBLE()
            }
        }
        bleManager.onDevicesChanged = { [weak self] devices in
            Task { @MainActor in
                self?.discoveredDevices = devices
            }
        }
        bleManager.onTelemetryReceived = { [weak self] telemetry, timestamp in
            Task { @MainActor in
                guard let self else {
                    return
                }
                self.latestTelemetry = telemetry
                self.lastUpdatedAt = timestamp
                if self.liveActivity.isRunning {
                    let contentState = YufengFanAttributes.ContentState.from(
                        telemetry: telemetry,
                        connectionState: .connected,
                        updatedAt: timestamp
                    )
                    self.liveActivity.update(state: contentState)
                }
            }
        }
        bleManager.onConnectionStateChanged = { [weak self] newState in
            Task { @MainActor in
                guard let self else {
                    return
                }
                self.connectionState = newState
                if self.liveActivity.isRunning {
                    let contentState = YufengFanAttributes.ContentState.from(
                        telemetry: self.bleManager.latestTelemetry,
                        connectionState: newState,
                        updatedAt: self.bleManager.lastUpdatedAt ?? Date()
                    )
                    self.liveActivity.update(state: contentState, force: true)
                }
            }
        }
    }

    private func syncFromBLE() {
        boundDeviceName = bleManager.boundDeviceName
        hasBoundDevice = bleManager.hasBoundDevice
        connectionState = bleManager.connectionState
        operatingMode = bleManager.operatingMode
        isAutoConnectEnabled = bleManager.isAutoConnectEnabled
        latestTelemetry = bleManager.latestTelemetry
        lastUpdatedAt = bleManager.lastUpdatedAt
        lockStatus = bleManager.lockStatus
        isEmergencyStopActive = bleManager.isEmergencyStopActive
        savedCustomConfig = bleManager.savedCustomConfig
        isScanning = bleManager.isScanning
    }
}
