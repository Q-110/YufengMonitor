import CoreBluetooth
import Foundation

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
    @Published private(set) var isScanning = false
    @Published private(set) var discoveredDevices: [DiscoveredFanDevice] = []
    @Published private(set) var statusMessage = ""
    @Published private(set) var isLiveActivityActive = false
    @Published var isDevicePickerPresented = false

    private let bleManager = BLEFanManager()
    private let liveActivity = LiveActivityCoordinator()

    private init() {
        bindCallbacks()
        liveActivity.restoreExistingIfNeeded()
        syncFromBLE()
        isLiveActivityActive = liveActivity.isRunning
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
        case "live-start":
            startLiveActivity()
        case "live-stop":
            stopLiveActivity()
        default:
            break
        }
    }

    /**
     * 恢复常驻靠近自动连接
     */
    func enableAutoConnect() {
        guard bleManager.hasBoundDevice else {
            isDevicePickerPresented = true
            return
        }
        bleManager.enableAutoConnect()
        syncFromBLE()
    }

    /**
     * 手动释放蓝牙并同步关闭灵动岛 方便切回微信誉风助手调参
     */
    func releaseBluetooth() {
        bleManager.releaseBluetooth()
        syncFromBLE()
        isLiveActivityActive = false
        Task {
            await liveActivity.endAll(finalState: nil)
        }
    }

    /**
     * 在前台手动开启灵动岛监控卡片 若蓝牙已释放则顺带恢复自动连接
     */
    func startLiveActivity() {
        guard bleManager.hasBoundDevice else {
            isDevicePickerPresented = true
            return
        }
        let deviceName = bleManager.boundDeviceName ?? "誉风风扇"
        if !bleManager.isAutoConnectEnabled {
            bleManager.enableAutoConnect()
        }
        syncFromBLE()

        let initialState = YufengFanAttributes.ContentState.from(
            telemetry: bleManager.latestTelemetry,
            connectionState: bleManager.connectionState,
            updatedAt: bleManager.lastUpdatedAt ?? Date()
        )
        Task {
            do {
                try await liveActivity.start(deviceName: deviceName, initialState: initialState)
                isLiveActivityActive = true
            } catch {
                statusMessage = error.localizedDescription
                isLiveActivityActive = liveActivity.isRunning
            }
        }
    }

    /**
     * 仅关闭灵动岛卡片 蓝牙继续保持后台自动连接
     */
    func stopLiveActivity() {
        isLiveActivityActive = false
        Task {
            await liveActivity.endAll(finalState: nil)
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
    }

    func unbindDevice() {
        bleManager.clearBoundDevice()
        isLiveActivityActive = false
        syncFromBLE()
        Task {
            await liveActivity.endAll(finalState: nil)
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
                self.isLiveActivityActive = self.liveActivity.isRunning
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
                self.isLiveActivityActive = self.liveActivity.isRunning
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
        isScanning = bleManager.isScanning
        statusMessage = bleManager.statusMessage
        isLiveActivityActive = liveActivity.isRunning
    }
}
