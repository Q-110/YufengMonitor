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
    @Published private(set) var operatingMode: BLEOperatingMode = .idle
    @Published private(set) var latestTelemetry: YufengTelemetry?
    @Published private(set) var lastUpdatedAt: Date?
    @Published private(set) var isScanning = false
    @Published private(set) var discoveredDevices: [DiscoveredFanDevice] = []
    @Published private(set) var statusMessage = ""
    @Published private(set) var isRidingMonitorActive = false
    @Published var isDevicePickerPresented = false

    private let bleManager = BLEFanManager()
    private let liveActivity = LiveActivityCoordinator()

    private init() {
        bindCallbacks()
        liveActivity.restoreExistingIfNeeded()
        if liveActivity.isRunning && bleManager.hasBoundDevice && bleManager.operatingMode != .riding {
            bleManager.startRidingConnection()
        } else if !liveActivity.isRunning && bleManager.isRidingSessionPersisted && bleManager.operatingMode != .riding {
            bleManager.stopAndReleaseBluetooth()
        }
        syncFromBLE()
        isRidingMonitorActive = liveActivity.isRunning || bleManager.operatingMode == .riding
    }

    /**
     * 处理从灵动岛或快捷指令打开的自定义 URL 指令
     */
    func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "yufengmonitor" else {
            return
        }
        switch url.host?.lowercased() {
        case "stop":
            stopRidingMonitor()
        case "start":
            startRidingMonitor()
        case "read":
            quickReadOnce()
        default:
            break
        }
    }

    /**
     * 平时模式 连接读取一帧数据并立即释放蓝牙
     */
    func quickReadOnce() {
        guard bleManager.hasBoundDevice else {
            isDevicePickerPresented = true
            return
        }
        bleManager.triggerQuickRead()
        syncFromBLE()
    }

    /**
     * 骑行模式 前台开启灵动岛监控卡片并挂起靠近自动连接
     */
    func startRidingMonitor() {
        guard bleManager.hasBoundDevice else {
            isDevicePickerPresented = true
            return
        }
        let deviceName = bleManager.boundDeviceName ?? "誉风风扇"
        bleManager.startRidingConnection()
        syncFromBLE()

        let initialState = YufengFanAttributes.ContentState.from(
            telemetry: bleManager.latestTelemetry,
            connectionState: bleManager.connectionState,
            updatedAt: bleManager.lastUpdatedAt ?? Date()
        )
        Task {
            do {
                try await liveActivity.start(deviceName: deviceName, initialState: initialState)
                isRidingMonitorActive = true
            } catch {
                statusMessage = error.localizedDescription
                isRidingMonitorActive = liveActivity.isRunning
            }
        }
    }

    /**
     * 一键断开蓝牙并关闭灵动岛 释放连接给微信誉风助手
     */
    func stopRidingMonitor() {
        bleManager.stopAndReleaseBluetooth()
        syncFromBLE()
        isRidingMonitorActive = false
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
        isRidingMonitorActive = false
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
        bleManager.onAutoReleaseTriggered = { [weak self] in
            Task { @MainActor in
                guard let self else {
                    return
                }
                self.isRidingMonitorActive = false
                await self.liveActivity.endAll(finalState: nil)
            }
        }
    }

    private func syncFromBLE() {
        boundDeviceName = bleManager.boundDeviceName
        hasBoundDevice = bleManager.hasBoundDevice
        connectionState = bleManager.connectionState
        operatingMode = bleManager.operatingMode
        latestTelemetry = bleManager.latestTelemetry
        lastUpdatedAt = bleManager.lastUpdatedAt
        isScanning = bleManager.isScanning
        statusMessage = bleManager.statusMessage
        if bleManager.operatingMode == .riding {
            isRidingMonitorActive = true
        }
    }
}
