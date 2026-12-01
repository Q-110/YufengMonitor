import CoreBluetooth
import Foundation

/**
 * 扫描到的 BLE 候选设备信息
 */
struct DiscoveredFanDevice: Identifiable, Hashable {
    let id: UUID
    let name: String
    let rssi: Int
    let isPreferred: Bool
}

/**
 * BLE 管理器当前运行模式
 */
enum BLEOperatingMode: Equatable {
    case released
    case autoConnect
}

/**
 * BLE 写指令短应答结果
 */
enum BLECommandResponse: Equatable, Sendable {
    case unlocked
    case locked
    case timeout
    case notConnected
}

/**
 * 誉风土豆风扇 CoreBluetooth 管理器 负责常驻靠近自动回连 手动释放与后台状态恢复
 */
final class BLEFanManager: NSObject {
    private enum StorageKey {
        static let boundUUID = "yufeng.boundPeripheralUUID"
        static let boundName = "yufeng.boundDeviceName"
        static let cachedTelemetry = "yufeng.cachedTelemetry"
        static let cachedUpdatedAt = "yufeng.cachedUpdatedAt"
        static let autoConnectEnabled = "yufeng.autoConnectEnabled"
        static let emergencyOriginalConfig = "yufeng.emergencyOriginalConfig"
        static let savedCustomConfig = "yufeng.savedCustomConfig"
    }

    static let restoreIdentifier = "com.yufengmonitor.central"
    static let defaultCommandTimeoutSeconds: TimeInterval = 0.5

    private let serviceUUID = CBUUID(string: YufengProtocolSpec.serviceUUIDShort)
    private let notifyUUID = CBUUID(string: YufengProtocolSpec.notifyCharacteristicUUIDShort)
    private let writeUUID = CBUUID(string: YufengProtocolSpec.writeCharacteristicUUIDShort)

    private var centralManager: CBCentralManager!
    private var activePeripheral: CBPeripheral?
    private var notifyCharacteristic: CBCharacteristic?
    private var writeCharacteristic: CBCharacteristic?
    private var discoveredPeripheralMap: [UUID: CBPeripheral] = [:]
    private var discoveredDeviceMap: [UUID: DiscoveredFanDevice] = [:]

    private var keepAliveTimer: Timer?
    private var pendingScanAfterPowerOn = false
    private var pendingScanConnectAfterPowerOn = false
    private var pendingCommandContinuation: CheckedContinuation<BLECommandResponse, Never>?
    private var pendingCommandTimeoutTask: Task<Void, Never>?

    private(set) var bluetoothState: CBManagerState = .unknown
    private(set) var operatingMode: BLEOperatingMode = .released
    private(set) var connectionState: YufengConnectionState = .disconnected
    private(set) var boundPeripheralID: UUID?
    private(set) var boundDeviceName: String?
    private(set) var latestTelemetry: YufengTelemetry?
    private(set) var lastUpdatedAt: Date?
    private(set) var lockStatus: YufengLockAck?
    private(set) var emergencyOriginalConfig: YufengFanConfig?
    private(set) var savedCustomConfig: YufengFanConfig?
    private(set) var isScanning = false
    private(set) var statusMessage = ""

    var onStateChanged: (() -> Void)?
    var onDevicesChanged: (([DiscoveredFanDevice]) -> Void)?
    var onTelemetryReceived: ((YufengTelemetry, Date) -> Void)?
    var onConnectionStateChanged: ((YufengConnectionState) -> Void)?

    override init() {
        super.init()
        loadPersistedState()
        centralManager = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier,
                CBCentralManagerOptionShowPowerAlertKey: true
            ]
        )
    }

    var sortedDiscoveredDevices: [DiscoveredFanDevice] {
        discoveredDeviceMap.values.sorted { lhs, rhs in
            if lhs.isPreferred != rhs.isPreferred {
                return lhs.isPreferred
            }
            if lhs.rssi != rhs.rssi {
                return lhs.rssi > rhs.rssi
            }
            return lhs.name < rhs.name
        }
    }

    var hasBoundDevice: Bool {
        boundPeripheralID != nil
    }

    var isAutoConnectEnabled: Bool {
        operatingMode == .autoConnect
    }

    var isEmergencyStopActive: Bool {
        emergencyOriginalConfig != nil
    }

    /**
     * 开始前台扫描附近的 BLE 设备
     */
    func startScanning() {
        discoveredDeviceMap.removeAll()
        notifyDevicesChanged()
        guard centralManager.state == .poweredOn else {
            pendingScanAfterPowerOn = true
            statusMessage = "等待手机蓝牙开启"
            notifyStateChanged()
            return
        }
        pendingScanAfterPowerOn = false
        isScanning = true
        statusMessage = "正在扫描附近蓝牙设备"
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        notifyStateChanged()
    }

    /**
     * 停止前台扫描
     */
    func stopScanning() {
        pendingScanAfterPowerOn = false
        pendingScanConnectAfterPowerOn = false
        if isScanning {
            centralManager.stopScan()
            isScanning = false
            notifyStateChanged()
        }
    }

    /**
     * 绑定选中的风扇控制盒并立即进入常驻自动连接模式
     */
    func bindDevice(_ device: DiscoveredFanDevice) {
        stopScanning()
        if let previous = activePeripheral, previous.identifier != device.id {
            centralManager.cancelPeripheralConnection(previous)
        }
        boundPeripheralID = device.id
        boundDeviceName = device.name
        activePeripheral = discoveredPeripheralMap[device.id]
        UserDefaults.standard.set(device.id.uuidString, forKey: StorageKey.boundUUID)
        UserDefaults.standard.set(device.name, forKey: StorageKey.boundName)
        notifyStateChanged()
        enableAutoConnect()
    }

    /**
     * 清除已绑定的设备记录
     */
    func clearBoundDevice() {
        releaseBluetooth()
        boundPeripheralID = nil
        boundDeviceName = nil
        activePeripheral = nil
        lockStatus = nil
        emergencyOriginalConfig = nil
        savedCustomConfig = nil
        UserDefaults.standard.removeObject(forKey: StorageKey.boundUUID)
        UserDefaults.standard.removeObject(forKey: StorageKey.boundName)
        UserDefaults.standard.removeObject(forKey: StorageKey.autoConnectEnabled)
        UserDefaults.standard.removeObject(forKey: StorageKey.emergencyOriginalConfig)
        UserDefaults.standard.removeObject(forKey: StorageKey.savedCustomConfig)
        statusMessage = "已解除设备绑定"
        notifyStateChanged()
    }

    /**
     * 更新本地记录的绑定设备名称
     */
    func updateBoundDeviceName(_ name: String) {
        boundDeviceName = name
        UserDefaults.standard.set(name, forKey: StorageKey.boundName)
        notifyStateChanged()
    }

    /**
     * 持久化或清除一键关停前的原始配置
     */
    func saveEmergencyOriginalConfig(_ config: YufengFanConfig?) {
        emergencyOriginalConfig = config
        let defaults = UserDefaults.standard
        if let config, let encoded = try? JSONEncoder().encode(config) {
            defaults.set(encoded, forKey: StorageKey.emergencyOriginalConfig)
        } else {
            defaults.removeObject(forKey: StorageKey.emergencyOriginalConfig)
        }
        notifyStateChanged()
    }

    /**
     * 持久化或清除用户最近使用的自定义温控配置
     */
    func saveCustomConfig(_ config: YufengFanConfig?) {
        savedCustomConfig = config
        let defaults = UserDefaults.standard
        if let config, let encoded = try? JSONEncoder().encode(config) {
            defaults.set(encoded, forKey: StorageKey.savedCustomConfig)
        } else {
            defaults.removeObject(forKey: StorageKey.savedCustomConfig)
        }
        notifyStateChanged()
    }

    /**
     * 向 FFF2 写入指令并等待 FFF1 短应答 超时用于兼容旧版硬件
     */
    @MainActor
    func sendCommand(_ data: Data, timeout: TimeInterval = BLEFanManager.defaultCommandTimeoutSeconds) async -> BLECommandResponse {
        guard let peripheral = activePeripheral,
              peripheral.state == .connected,
              let writeChar = writeCharacteristic else {
            return .notConnected
        }
        finishPendingCommand(with: .timeout)

        let writeType: CBCharacteristicWriteType = writeChar.properties.contains(.write) ? .withResponse : .withoutResponse
        return await withCheckedContinuation { continuation in
            pendingCommandContinuation = continuation
            pendingCommandTimeoutTask = Task { @MainActor [weak self] in
                let nanoseconds = UInt64(max(0.05, timeout) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled else {
                    return
                }
                self?.finishPendingCommand(with: .timeout)
            }
            peripheral.writeValue(data, for: writeChar, type: writeType)
        }
    }

    /**
     * 开启或恢复常驻自动连接 靠近通电车辆后自动回连并持续更新
     */
    func enableAutoConnect() {
        guard hasBoundDevice else {
            statusMessage = "请先扫描并绑定誉风风扇"
            notifyStateChanged()
            return
        }
        operatingMode = .autoConnect
        UserDefaults.standard.set(true, forKey: StorageKey.autoConnectEnabled)

        if let peripheral = activePeripheral,
           peripheral.state == .connected,
           notifyCharacteristic?.isNotifying == true {
            updateConnectionState(.connected)
            startKeepAliveTimer()
            sendKeepAlive()
            statusMessage = "已连接，持续自动监控中"
            notifyStateChanged()
            return
        }

        updateConnectionState(.waiting)
        statusMessage = "等待靠近通电车辆自动连接"
        connectBoundPeripheral()
        notifyStateChanged()
    }

    /**
     * 立即断开蓝牙并取消挂起回连 方便切回微信誉风助手调参
     */
    func releaseBluetooth() {
        stopScanning()
        stopKeepAliveTimer()
        finishPendingCommand(with: .notConnected)
        operatingMode = .released
        UserDefaults.standard.set(false, forKey: StorageKey.autoConnectEnabled)

        if let peripheral = activePeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        } else if let targetID = boundPeripheralID,
                  let retrieved = centralManager.retrievePeripherals(withIdentifiers: [targetID]).first {
            centralManager.cancelPeripheralConnection(retrieved)
        }

        notifyCharacteristic = nil
        writeCharacteristic = nil
        lockStatus = nil
        updateConnectionState(.disconnected)
        statusMessage = "已释放蓝牙，可打开微信调参"
        notifyStateChanged()
    }

    private func loadPersistedState() {
        let defaults = UserDefaults.standard
        if let rawUUID = defaults.string(forKey: StorageKey.boundUUID),
           let uuid = UUID(uuidString: rawUUID) {
            boundPeripheralID = uuid
        }
        boundDeviceName = defaults.string(forKey: StorageKey.boundName)
        if let cachedData = defaults.data(forKey: StorageKey.cachedTelemetry),
           let telemetry = try? JSONDecoder().decode(YufengTelemetry.self, from: cachedData) {
            latestTelemetry = telemetry
        }
        if let cachedTime = defaults.object(forKey: StorageKey.cachedUpdatedAt) as? Date {
            lastUpdatedAt = cachedTime
        }
        if let savedEmergency = defaults.data(forKey: StorageKey.emergencyOriginalConfig),
           let config = try? JSONDecoder().decode(YufengFanConfig.self, from: savedEmergency) {
            emergencyOriginalConfig = config
        }
        if let savedCustom = defaults.data(forKey: StorageKey.savedCustomConfig),
           let config = try? JSONDecoder().decode(YufengFanConfig.self, from: savedCustom) {
            savedCustomConfig = config
        } else if let telemetry = latestTelemetry {
            captureCustomConfigIfNeeded(from: telemetry)
        }
        if boundPeripheralID != nil {
            // 升级兼容 已有绑定设备且未保存过该键时默认开启常驻自动连接
            if defaults.object(forKey: StorageKey.autoConnectEnabled) == nil {
                defaults.set(true, forKey: StorageKey.autoConnectEnabled)
                operatingMode = .autoConnect
            } else {
                operatingMode = defaults.bool(forKey: StorageKey.autoConnectEnabled) ? .autoConnect : .released
            }
            if operatingMode == .autoConnect {
                connectionState = .waiting
                statusMessage = "等待靠近通电车辆自动连接"
            }
        } else {
            operatingMode = .released
        }
    }

    private func persistTelemetry(_ telemetry: YufengTelemetry, at date: Date) {
        let defaults = UserDefaults.standard
        if let encoded = try? JSONEncoder().encode(telemetry) {
            defaults.set(encoded, forKey: StorageKey.cachedTelemetry)
        }
        defaults.set(date, forKey: StorageKey.cachedUpdatedAt)
    }

    private func captureCustomConfigIfNeeded(from telemetry: YufengTelemetry) {
        guard !isEmergencyStopActive else {
            return
        }
        let candidate = YufengFanConfig(from: telemetry)
        guard candidate.isCustomModeConfig,
              candidate != .emergencyStop,
              candidate != savedCustomConfig else {
            return
        }
        savedCustomConfig = candidate
        if let encoded = try? JSONEncoder().encode(candidate) {
            UserDefaults.standard.set(encoded, forKey: StorageKey.savedCustomConfig)
        }
    }

    private func resolveBoundPeripheral() -> CBPeripheral? {
        guard let targetID = boundPeripheralID else {
            return nil
        }
        if let active = activePeripheral, active.identifier == targetID {
            return active
        }
        if let scanned = discoveredPeripheralMap[targetID] {
            activePeripheral = scanned
            return scanned
        }
        if let retrieved = centralManager.retrievePeripherals(withIdentifiers: [targetID]).first {
            activePeripheral = retrieved
            return retrieved
        }
        return nil
    }

    private func connectBoundPeripheral() {
        guard centralManager.state == .poweredOn else {
            statusMessage = "请先开启手机蓝牙"
            notifyStateChanged()
            return
        }
        if let peripheral = resolveBoundPeripheral() {
            peripheral.delegate = self
            if peripheral.state == .connected {
                peripheral.discoverServices([serviceUUID])
            } else {
                centralManager.connect(peripheral, options: nil)
            }
            return
        }
        // iOS 偶尔清除缓存外设句柄时通过短扫定位目标 UUID
        pendingScanConnectAfterPowerOn = true
        isScanning = true
        centralManager.scanForPeripherals(withServices: [serviceUUID], options: nil)
    }

    private func sendKeepAlive() {
        guard let peripheral = activePeripheral,
              peripheral.state == .connected,
              let writeChar = writeCharacteristic else {
            return
        }
        let writeType: CBCharacteristicWriteType = writeChar.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(YufengProtocolSpec.keepAliveCommand, for: writeChar, type: writeType)
    }

    private func startKeepAliveTimer() {
        stopKeepAliveTimer()
        keepAliveTimer = Timer.scheduledTimer(
            withTimeInterval: YufengProtocolSpec.keepAliveIntervalSeconds,
            repeats: true
        ) { [weak self] _ in
            self?.sendKeepAlive()
        }
    }

    private func stopKeepAliveTimer() {
        keepAliveTimer?.invalidate()
        keepAliveTimer = nil
    }

    private func finishPendingCommand(with response: BLECommandResponse) {
        pendingCommandTimeoutTask?.cancel()
        pendingCommandTimeoutTask = nil
        guard let continuation = pendingCommandContinuation else {
            return
        }
        pendingCommandContinuation = nil
        continuation.resume(returning: response)
    }

    private func updateConnectionState(_ newState: YufengConnectionState) {
        guard connectionState != newState else {
            return
        }
        connectionState = newState
        onConnectionStateChanged?(newState)
    }

    private func notifyStateChanged() {
        onStateChanged?()
    }

    private func notifyDevicesChanged() {
        onDevicesChanged?(sortedDiscoveredDevices)
    }
}

extension BLEFanManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        switch central.state {
        case .poweredOn:
            if pendingScanAfterPowerOn {
                startScanning()
            } else if hasBoundDevice && isAutoConnectEnabled {
                if let peripheral = activePeripheral,
                   peripheral.state == .connected,
                   notifyCharacteristic?.isNotifying == true {
                    updateConnectionState(.connected)
                    startKeepAliveTimer()
                    sendKeepAlive()
                } else {
                    if activePeripheral?.state != .connected {
                        updateConnectionState(.waiting)
                        statusMessage = "等待靠近通电车辆自动连接"
                    }
                    connectBoundPeripheral()
                }
            } else if !isAutoConnectEnabled, let peripheral = activePeripheral, peripheral.state != .disconnected {
                central.cancelPeripheralConnection(peripheral)
            }
        case .poweredOff:
            stopKeepAliveTimer()
            finishPendingCommand(with: .notConnected)
            notifyCharacteristic = nil
            writeCharacteristic = nil
            lockStatus = nil
            updateConnectionState(.disconnected)
            statusMessage = "手机蓝牙已关闭"
        case .unauthorized:
            statusMessage = "未授权蓝牙权限，请在系统设置中开启"
        default:
            break
        }
        notifyStateChanged()
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
              let restored = peripherals.first(where: { $0.identifier == boundPeripheralID }) ?? peripherals.first else {
            return
        }
        activePeripheral = restored
        restored.delegate = self
        if hasBoundDevice && isAutoConnectEnabled {
            if restored.state == .connected {
                updateConnectionState(.connected)
                if let existingService = restored.services?.first(where: { $0.uuid == serviceUUID }),
                   let chars = existingService.characteristics {
                    notifyCharacteristic = chars.first(where: { $0.uuid == notifyUUID })
                    writeCharacteristic = chars.first(where: { $0.uuid == writeUUID })
                    if let notifyChar = notifyCharacteristic, !notifyChar.isNotifying {
                        restored.setNotifyValue(true, for: notifyChar)
                    } else {
                        startKeepAliveTimer()
                        sendKeepAlive()
                    }
                } else {
                    restored.discoverServices([serviceUUID])
                }
            } else {
                updateConnectionState(.waiting)
            }
        }
        notifyStateChanged()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advertisedName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
        let cleanedName = advertisedName.trimmingCharacters(in: .whitespacesAndNewlines)

        if pendingScanConnectAfterPowerOn, let targetID = boundPeripheralID, peripheral.identifier == targetID {
            pendingScanConnectAfterPowerOn = false
            stopScanning()
            activePeripheral = peripheral
            peripheral.delegate = self
            central.connect(peripheral, options: nil)
            return
        }

        guard !cleanedName.isEmpty else {
            return
        }

        discoveredPeripheralMap[peripheral.identifier] = peripheral
        let rssiValue = RSSI.intValue == 127 ? -99 : RSSI.intValue
        discoveredDeviceMap[peripheral.identifier] = DiscoveredFanDevice(
            id: peripheral.identifier,
            name: cleanedName,
            rssi: rssiValue,
            isPreferred: YufengProtocolSpec.isPreferredDeviceName(cleanedName)
        )
        notifyDevicesChanged()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isAutoConnectEnabled else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        activePeripheral = peripheral
        peripheral.delegate = self
        updateConnectionState(.connected)
        statusMessage = "已连接，正在订阅遥测通道"
        notifyStateChanged()
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        stopKeepAliveTimer()
        if hasBoundDevice && isAutoConnectEnabled {
            updateConnectionState(.waiting)
            statusMessage = "连接受阻，持续等待车辆靠近"
            central.connect(peripheral, options: nil)
        } else {
            updateConnectionState(.disconnected)
        }
        notifyStateChanged()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        stopKeepAliveTimer()
        finishPendingCommand(with: .notConnected)
        notifyCharacteristic = nil
        writeCharacteristic = nil
        lockStatus = nil

        if hasBoundDevice && isAutoConnectEnabled {
            updateConnectionState(.disconnected)
            statusMessage = "车辆已断连，靠近通电后自动回连"
            central.connect(peripheral, options: nil)
        } else {
            updateConnectionState(.disconnected)
        }
        notifyStateChanged()
    }
}

extension BLEFanManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            return
        }
        guard let targetService = services.first(where: { $0.uuid == serviceUUID }) else {
            statusMessage = "未找到 FFF0 服务，请确认设备型号"
            notifyStateChanged()
            return
        }
        peripheral.discoverCharacteristics([notifyUUID, writeUUID], for: targetService)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristics = service.characteristics else {
            return
        }
        for characteristic in characteristics {
            if characteristic.uuid == notifyUUID {
                notifyCharacteristic = characteristic
            } else if characteristic.uuid == writeUUID {
                writeCharacteristic = characteristic
            }
        }
        guard let notifyChar = notifyCharacteristic else {
            statusMessage = "未找到 FFF1 遥测特征"
            notifyStateChanged()
            return
        }
        peripheral.setNotifyValue(true, for: notifyChar)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.uuid == notifyUUID, characteristic.isNotifying else {
            return
        }
        statusMessage = "通道已就绪，等待遥测帧"
        sendKeepAlive()
        if isAutoConnectEnabled {
            startKeepAliveTimer()
        }
        notifyStateChanged()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.uuid == notifyUUID, let data = characteristic.value else {
            return
        }
        switch YufengProtocolSpec.decodeFrame(data) {
        case .shortAck(let ack):
            lockStatus = ack
            finishPendingCommand(with: ack == .unlocked ? .unlocked : .locked)
            notifyStateChanged()
        case .telemetry(let telemetry):
            let now = Date()
            latestTelemetry = telemetry
            lastUpdatedAt = now
            persistTelemetry(telemetry, at: now)
            captureCustomConfigIfNeeded(from: telemetry)
            onTelemetryReceived?(telemetry, now)
            statusMessage = "实时监控中"
            notifyStateChanged()
        case .invalid:
            break
        }
    }
}
