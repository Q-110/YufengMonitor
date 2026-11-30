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
    case idle
    case quickRead
    case riding
}

/**
 * 誉风土豆风扇 CoreBluetooth 管理器 负责读完即断 骑行长连与后台状态恢复
 */
final class BLEFanManager: NSObject {
    private enum StorageKey {
        static let boundUUID = "yufeng.boundPeripheralUUID"
        static let boundName = "yufeng.boundDeviceName"
        static let cachedTelemetry = "yufeng.cachedTelemetry"
        static let cachedUpdatedAt = "yufeng.cachedUpdatedAt"
        static let ridingActive = "yufeng.ridingSessionActive"
    }

    static let restoreIdentifier = "com.yufengmonitor.central"
    static let quickReadTimeoutSeconds: TimeInterval = 12
    static let autoReleaseAfterDisconnectSeconds: TimeInterval = 180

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
    private var quickReadTimeoutTimer: Timer?
    private var autoReleaseTimer: Timer?
    private var pendingScanAfterPowerOn = false
    private var pendingScanConnectAfterPowerOn = false

    private(set) var bluetoothState: CBManagerState = .unknown
    private(set) var operatingMode: BLEOperatingMode = .idle
    private(set) var connectionState: YufengConnectionState = .disconnected
    private(set) var boundPeripheralID: UUID?
    private(set) var boundDeviceName: String?
    private(set) var latestTelemetry: YufengTelemetry?
    private(set) var lastUpdatedAt: Date?
    private(set) var lockStatus: YufengLockAck?
    private(set) var isScanning = false
    private(set) var statusMessage = ""

    var onStateChanged: (() -> Void)?
    var onDevicesChanged: (([DiscoveredFanDevice]) -> Void)?
    var onTelemetryReceived: ((YufengTelemetry, Date) -> Void)?
    var onConnectionStateChanged: ((YufengConnectionState) -> Void)?
    var onAutoReleaseTriggered: (() -> Void)?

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

    var isRidingSessionPersisted: Bool {
        UserDefaults.standard.bool(forKey: StorageKey.ridingActive)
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
     * 绑定选中的风扇控制盒并立即快速读取一次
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
        triggerQuickRead()
    }

    /**
     * 清除已绑定的设备记录
     */
    func clearBoundDevice() {
        stopAndReleaseBluetooth()
        boundPeripheralID = nil
        boundDeviceName = nil
        activePeripheral = nil
        UserDefaults.standard.removeObject(forKey: StorageKey.boundUUID)
        UserDefaults.standard.removeObject(forKey: StorageKey.boundName)
        statusMessage = "已解除设备绑定"
        notifyStateChanged()
    }

    /**
     * 平时模式 连接并读取一帧有效数据后立即断开以防占用微信蓝牙
     */
    func triggerQuickRead() {
        guard hasBoundDevice else {
            statusMessage = "请先扫描并绑定誉风风扇"
            notifyStateChanged()
            return
        }
        if operatingMode == .riding && connectionState == .connected {
            sendKeepAlive()
            statusMessage = "已通过骑行长连刷新"
            notifyStateChanged()
            return
        }

        cancelAutoReleaseTimer()
        stopKeepAliveTimer()
        operatingMode = .quickRead
        UserDefaults.standard.set(false, forKey: StorageKey.ridingActive)
        updateConnectionState(.waiting)
        statusMessage = "正在连接读取参数"
        scheduleQuickReadTimeout()
        connectBoundPeripheral()
        notifyStateChanged()
    }

    /**
     * 骑行模式 挂起不超时回连请求并在靠近车辆后自动后台连接持续更新
     */
    func startRidingConnection() {
        guard hasBoundDevice else {
            statusMessage = "请先扫描并绑定誉风风扇"
            notifyStateChanged()
            return
        }
        cancelQuickReadTimeout()
        cancelAutoReleaseTimer()
        operatingMode = .riding
        UserDefaults.standard.set(true, forKey: StorageKey.ridingActive)

        if let peripheral = activePeripheral,
           peripheral.state == .connected,
           notifyCharacteristic?.isNotifying == true {
            updateConnectionState(.connected)
            startKeepAliveTimer()
            sendKeepAlive()
            statusMessage = "骑行监控已就绪"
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
    func stopAndReleaseBluetooth() {
        stopScanning()
        cancelQuickReadTimeout()
        cancelAutoReleaseTimer()
        stopKeepAliveTimer()
        operatingMode = .idle
        UserDefaults.standard.set(false, forKey: StorageKey.ridingActive)

        if let peripheral = activePeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        } else if let targetID = boundPeripheralID,
                  let retrieved = centralManager.retrievePeripherals(withIdentifiers: [targetID]).first {
            centralManager.cancelPeripheralConnection(retrieved)
        }

        notifyCharacteristic = nil
        writeCharacteristic = nil
        updateConnectionState(.disconnected)
        statusMessage = "已释放蓝牙连接，可打开微信调参"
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
    }

    private func persistTelemetry(_ telemetry: YufengTelemetry, at date: Date) {
        let defaults = UserDefaults.standard
        if let encoded = try? JSONEncoder().encode(telemetry) {
            defaults.set(encoded, forKey: StorageKey.cachedTelemetry)
        }
        defaults.set(date, forKey: StorageKey.cachedUpdatedAt)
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

    private func scheduleQuickReadTimeout() {
        cancelQuickReadTimeout()
        quickReadTimeoutTimer = Timer.scheduledTimer(
            withTimeInterval: Self.quickReadTimeoutSeconds,
            repeats: false
        ) { [weak self] _ in
            guard let self, self.operatingMode == .quickRead else {
                return
            }
            self.stopAndReleaseBluetooth()
            self.statusMessage = "未搜索到通电车辆，已自动释放蓝牙"
            self.notifyStateChanged()
        }
    }

    private func cancelQuickReadTimeout() {
        quickReadTimeoutTimer?.invalidate()
        quickReadTimeoutTimer = nil
    }

    private func scheduleAutoReleaseTimer() {
        cancelAutoReleaseTimer()
        autoReleaseTimer = Timer.scheduledTimer(
            withTimeInterval: Self.autoReleaseAfterDisconnectSeconds,
            repeats: false
        ) { [weak self] _ in
            guard let self, self.operatingMode == .riding, self.connectionState != .connected else {
                return
            }
            self.stopAndReleaseBluetooth()
            self.statusMessage = "断连超过 180 秒，已自动结束监控并释放蓝牙"
            self.onAutoReleaseTriggered?()
            self.notifyStateChanged()
        }
    }

    private func cancelAutoReleaseTimer() {
        autoReleaseTimer?.invalidate()
        autoReleaseTimer = nil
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
            } else if operatingMode == .riding || operatingMode == .quickRead {
                connectBoundPeripheral()
            }
        case .poweredOff:
            stopKeepAliveTimer()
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
        if isRidingSessionPersisted {
            operatingMode = .riding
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
        activePeripheral = peripheral
        peripheral.delegate = self
        cancelAutoReleaseTimer()
        updateConnectionState(.connected)
        statusMessage = "已连接，正在订阅遥测通道"
        notifyStateChanged()
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        stopKeepAliveTimer()
        if operatingMode == .riding {
            updateConnectionState(.waiting)
            statusMessage = "连接受阻，持续等待车辆靠近"
            central.connect(peripheral, options: nil)
        } else {
            cancelQuickReadTimeout()
            operatingMode = .idle
            updateConnectionState(.disconnected)
            statusMessage = "连接失败，请确认风扇盒已通电"
        }
        notifyStateChanged()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        stopKeepAliveTimer()
        notifyCharacteristic = nil
        writeCharacteristic = nil

        if operatingMode == .riding {
            updateConnectionState(.disconnected)
            statusMessage = "车辆已断连，180 秒内靠近自动恢复"
            scheduleAutoReleaseTimer()
            // 180 秒宽限期内保持挂起回连 以应对短暂停靠或信号遮挡
            central.connect(peripheral, options: nil)
        } else {
            cancelQuickReadTimeout()
            operatingMode = .idle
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
        if operatingMode == .riding {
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
            notifyStateChanged()
        case .telemetry(let telemetry):
            let now = Date()
            latestTelemetry = telemetry
            lastUpdatedAt = now
            persistTelemetry(telemetry, at: now)
            onTelemetryReceived?(telemetry, now)

            if operatingMode == .quickRead {
                cancelQuickReadTimeout()
                operatingMode = .idle
                statusMessage = "读取完成，已自动断开释放蓝牙"
                centralManager.cancelPeripheralConnection(peripheral)
            } else {
                statusMessage = "实时监控中"
            }
            notifyStateChanged()
        case .invalid:
            break
        }
    }
}
