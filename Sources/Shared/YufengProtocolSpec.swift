import Foundation

/**
 * 誉风土豆风扇 BLE 工作模式枚举
 */
public enum YufengControlMode: String, Codable, Hashable, Sendable {
    case tempControl = "tempCtrlMode"
    case turbo = "turboMode"

    public var displayName: String {
        switch self {
        case .tempControl:
            return "自动温控"
        case .turbo:
            return "转把模式"
        }
    }
}

/**
 * 誉风助手预设档位推断结果
 */
public enum YufengPresetMode: String, Codable, Hashable, Sendable {
    case turbo
    case waterTurbo
    case silent
    case balanced
    case performance
    case custom

    public static let selectablePresets: [YufengPresetMode] = [
        .silent,
        .balanced,
        .performance,
        .turbo,
        .waterTurbo
    ]

    public static let allGridModes: [YufengPresetMode] = [
        .silent,
        .balanced,
        .performance,
        .turbo,
        .waterTurbo,
        .custom
    ]

    public var displayName: String {
        switch self {
        case .turbo:
            return "转把模式"
        case .waterTurbo:
            return "水冷转把"
        case .silent:
            return "静音模式"
        case .balanced:
            return "均衡模式"
        case .performance:
            return "暴力模式"
        case .custom:
            return "自定义"
        }
    }
}

/**
 * 新版硬件 2 字节短应答状态
 */
public enum YufengLockAck: String, Codable, Hashable, Sendable {
    case unlocked
    case locked
}

/**
 * 誉风土豆温控写入配置模型
 */
public struct YufengFanConfig: Codable, Hashable, Sendable {
    public var stopTempC: Int
    public var startTempC: Int
    public var fullTempC: Int
    public var warnTempC: Int
    public var initialPowerPercent: Int
    public var isForwardDirection: Bool
    public var controlMode: YufengControlMode

    public static let silent = YufengFanConfig(
        stopTempC: 35,
        startTempC: 37,
        fullTempC: 68,
        warnTempC: 80,
        initialPowerPercent: 20,
        isForwardDirection: true,
        controlMode: .tempControl
    )

    public static let balanced = YufengFanConfig(
        stopTempC: 35,
        startTempC: 37,
        fullTempC: 58,
        warnTempC: 80,
        initialPowerPercent: 40,
        isForwardDirection: true,
        controlMode: .tempControl
    )

    public static let performance = YufengFanConfig(
        stopTempC: 0,
        startTempC: 5,
        fullTempC: 10,
        warnTempC: 80,
        initialPowerPercent: 100,
        isForwardDirection: true,
        controlMode: .tempControl
    )

    public static let turbo = YufengFanConfig(
        stopTempC: 35,
        startTempC: 37,
        fullTempC: 58,
        warnTempC: 80,
        initialPowerPercent: 1,
        isForwardDirection: true,
        controlMode: .turbo
    )

    public static let waterTurbo = YufengFanConfig(
        stopTempC: 35,
        startTempC: 37,
        fullTempC: 58,
        warnTempC: 80,
        initialPowerPercent: 20,
        isForwardDirection: true,
        controlMode: .turbo
    )

    public static let emergencyStop = YufengFanConfig(
        stopTempC: 68,
        startTempC: 70,
        fullTempC: 80,
        warnTempC: 85,
        initialPowerPercent: 50,
        isForwardDirection: true,
        controlMode: .tempControl
    )

    public init(
        stopTempC: Int,
        startTempC: Int,
        fullTempC: Int,
        warnTempC: Int,
        initialPowerPercent: Int,
        isForwardDirection: Bool,
        controlMode: YufengControlMode
    ) {
        self.stopTempC = stopTempC
        self.startTempC = startTempC
        self.fullTempC = fullTempC
        self.warnTempC = warnTempC
        self.initialPowerPercent = initialPowerPercent
        self.isForwardDirection = isForwardDirection
        self.controlMode = controlMode
    }

    public init(from telemetry: YufengTelemetry) {
        self.stopTempC = telemetry.stopTempC
        self.startTempC = telemetry.startTempC
        self.fullTempC = telemetry.fullTempC
        self.warnTempC = telemetry.warnTempC
        self.initialPowerPercent = telemetry.initialPowerPercent
        self.isForwardDirection = telemetry.isForwardDirection
        self.controlMode = telemetry.controlMode
    }

    public var inferredPresetMode: YufengPresetMode {
        YufengProtocolSpec.inferPresetMode(
            startTemp: startTempC,
            fullTemp: fullTempC,
            stopTemp: stopTempC,
            initialPower: initialPowerPercent,
            isForward: isForwardDirection,
            controlMode: controlMode
        )
    }

    public var isCustomModeConfig: Bool {
        inferredPresetMode == .custom
    }

    /**
     * 返回官方预设档位对应的写入配置
     */
    public static func preset(_ mode: YufengPresetMode) -> YufengFanConfig? {
        switch mode {
        case .silent:
            return .silent
        case .balanced:
            return .balanced
        case .performance:
            return .performance
        case .turbo:
            return .turbo
        case .waterTurbo:
            return .waterTurbo
        case .custom:
            return nil
        }
    }

    /**
     * 按官方协议规则校验温度范围 输出范围及温差约束
     */
    public func validate() throws {
        guard (0...99).contains(stopTempC) else {
            throw YufengConfigValidationError.stopTempOutOfRange
        }
        guard (0...99).contains(startTempC) else {
            throw YufengConfigValidationError.startTempOutOfRange
        }
        guard (0...99).contains(fullTempC) else {
            throw YufengConfigValidationError.fullTempOutOfRange
        }
        guard (0...99).contains(warnTempC) else {
            throw YufengConfigValidationError.warnTempOutOfRange
        }
        guard (0...100).contains(initialPowerPercent) else {
            throw YufengConfigValidationError.initialPowerOutOfRange
        }
        guard startTempC - stopTempC >= 2 else {
            throw YufengConfigValidationError.startMustExceedStopBy2
        }
        guard fullTempC - startTempC >= 5 else {
            throw YufengConfigValidationError.fullMustExceedStartBy5
        }
    }
}

/**
 * 写入指令参数校验异常
 */
public enum YufengConfigValidationError: LocalizedError, Equatable, Sendable {
    case stopTempOutOfRange
    case startTempOutOfRange
    case fullTempOutOfRange
    case warnTempOutOfRange
    case initialPowerOutOfRange
    case startMustExceedStopBy2
    case fullMustExceedStartBy5
    case invalidDeviceName
    case invalidPassword
    case invalidUnlockPassword

    public var errorDescription: String? {
        switch self {
        case .stopTempOutOfRange:
            return "停止温度应在 0-99°C 范围内"
        case .startTempOutOfRange:
            return "启动温度应在 0-99°C 范围内"
        case .fullTempOutOfRange:
            return "全速温度应在 0-99°C 范围内"
        case .warnTempOutOfRange:
            return "报警温度应在 0-99°C 范围内"
        case .initialPowerOutOfRange:
            return "初始输出应在 0-100% 范围内"
        case .startMustExceedStopBy2:
            return "启动温度应至少高于停止温度 2°C"
        case .fullMustExceedStartBy5:
            return "全速温度应至少高于启动温度 5°C"
        case .invalidDeviceName:
            return "名称后缀仅支持最多 13 位可见英文字符"
        case .invalidPassword:
            return "密码范围为 0-50000"
        case .invalidUnlockPassword:
            return "解锁密码范围为 1-50000"
        }
    }
}

/**
 * 誉风土豆 18 字节实时遥测帧解码结果
 */
public struct YufengTelemetry: Codable, Hashable, Sendable {
    public let controllerTempC: Double
    public let fanDutyPercent: Int
    public let fanRpms: [Int]
    public let stopTempC: Int
    public let startTempC: Int
    public let fullTempC: Int
    public let warnTempC: Int
    public let initialPowerPercent: Int
    public let isForwardDirection: Bool
    public let controlMode: YufengControlMode
    public let presetMode: YufengPresetMode
    public let rawHex: String

    public var peakFanRpm: Int {
        fanRpms.max() ?? 0
    }

    public var calibratedPeakFanRpm: Int {
        Int((Double(peakFanRpm) * 1.05).rounded())
    }

    public init(
        controllerTempC: Double,
        fanDutyPercent: Int,
        fanRpms: [Int],
        stopTempC: Int,
        startTempC: Int,
        fullTempC: Int,
        warnTempC: Int,
        initialPowerPercent: Int,
        isForwardDirection: Bool,
        controlMode: YufengControlMode,
        presetMode: YufengPresetMode,
        rawHex: String = ""
    ) {
        self.controllerTempC = controllerTempC
        self.fanDutyPercent = fanDutyPercent
        self.fanRpms = fanRpms
        self.stopTempC = stopTempC
        self.startTempC = startTempC
        self.fullTempC = fullTempC
        self.warnTempC = warnTempC
        self.initialPowerPercent = initialPowerPercent
        self.isForwardDirection = isForwardDirection
        self.controlMode = controlMode
        self.presetMode = presetMode
        self.rawHex = rawHex
    }
}

/**
 * BLE 通知帧解析输出
 */
public enum YufengFrameParseResult: Equatable, Sendable {
    case telemetry(YufengTelemetry)
    case shortAck(YufengLockAck)
    case invalid(reason: String)
}

/**
 * 誉风土豆控制器散热风扇 BLE 协议定义与帧解码器
 */
public enum YufengProtocolSpec {
    public static let serviceUUIDShort = "FFF0"
    public static let serviceUUIDFull = "0000FFF0-0000-1000-8000-00805F9B34FB"

    public static let notifyCharacteristicUUIDShort = "FFF1"
    public static let notifyCharacteristicUUIDFull = "0000FFF1-0000-1000-8000-00805F9B34FB"

    public static let writeCharacteristicUUIDShort = "FFF2"
    public static let writeCharacteristicUUIDFull = "0000FFF2-0000-1000-8000-00805F9B34FB"

    public static let defaultNamePrefix = "YuF"
    public static let maxNameLength = 16
    public static let maxNameSuffixLength = 13
    public static let maxPasswordValue = 50000
    public static let telemetryFrameLength = 18
    public static let shortAckFrameLength = 2
    public static let telemetryHeaderByte: UInt8 = 0xA5
    public static let writeHeaderByte: UInt8 = 0x5A
    public static let keepAliveIntervalSeconds: TimeInterval = 60
    public static let keepAliveCommand = Data([0xAA])

    /**
     * 判断设备名是否匹配誉风默认前缀或关键字
     */
    public static func isPreferredDeviceName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()
        return lowered.hasPrefix("yuf") || lowered.contains("yufeng") || trimmed.contains("誉风") || trimmed.contains("御风")
    }

    /**
     * 计算字节区间的 8 位累加校验和
     */
    public static func checksum(bytes: [UInt8], range: Range<Int>) -> UInt8 {
        var total = 0
        for index in range {
            total += Int(bytes[index])
        }
        return UInt8(total & 0xFF)
    }

    /**
     * 解析从 FFF1 特征收到的原始字节帧
     */
    public static func decodeFrame(_ data: Data) -> YufengFrameParseResult {
        let bytes = [UInt8](data)
        if bytes.count == shortAckFrameLength && bytes[0] == telemetryHeaderByte {
            if bytes[1] == 0xAA {
                return .shortAck(.unlocked)
            }
            if bytes[1] == 0xA5 {
                return .shortAck(.locked)
            }
            return .invalid(reason: "未知短应答字节")
        }

        guard bytes.count == telemetryFrameLength else {
            return .invalid(reason: "帧长度非 18 字节: \(bytes.count)")
        }
        guard bytes[0] == telemetryHeaderByte else {
            return .invalid(reason: "帧头非 0xA5")
        }

        // 校验范围仅覆盖字节 1 到 16 不含帧头字节 0
        let expectedChecksum = checksum(bytes: bytes, range: 1..<17)
        guard expectedChecksum == bytes[17] else {
            return .invalid(reason: "校验和不匹配")
        }

        let stopTemp = Int(bytes[1])
        let startTemp = Int(bytes[2])
        let fullTemp = Int(bytes[3])
        let warnTemp = Int(bytes[4])
        let initialPower = Int(bytes[5])

        let flagsByte = bytes[6]
        let isForward = ((flagsByte >> 4) & 0x0F) == 0
        let controlMode: YufengControlMode = (flagsByte & 0x0F) == 0 ? .tempControl : .turbo

        // 温度与 3 路风扇转速均采用小端 16 位无符号整型编码
        let rawTemp = Int(UInt16(bytes[7]) | (UInt16(bytes[8]) << 8))
        let controllerTemp = Double(rawTemp - 99) / 10.0
        let dutyPercent = Int(bytes[9])

        let fan1 = Int(UInt16(bytes[11]) | (UInt16(bytes[12]) << 8)) * 10
        let fan2 = Int(UInt16(bytes[13]) | (UInt16(bytes[14]) << 8)) * 10
        let fan3 = Int(UInt16(bytes[15]) | (UInt16(bytes[16]) << 8)) * 10

        let preset = inferPresetMode(
            startTemp: startTemp,
            fullTemp: fullTemp,
            stopTemp: stopTemp,
            initialPower: initialPower,
            isForward: isForward,
            controlMode: controlMode
        )

        let hexString = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        let telemetry = YufengTelemetry(
            controllerTempC: controllerTemp,
            fanDutyPercent: dutyPercent,
            fanRpms: [fan1, fan2, fan3],
            stopTempC: stopTemp,
            startTempC: startTemp,
            fullTempC: fullTemp,
            warnTempC: warnTemp,
            initialPowerPercent: initialPower,
            isForwardDirection: isForward,
            controlMode: controlMode,
            presetMode: preset,
            rawHex: hexString
        )
        return .telemetry(telemetry)
    }

    /**
     * 解析十六进制字符串帧用于测试和诊断
     */
    public static func decodeHexFrame(_ hexString: String) -> YufengFrameParseResult {
        let cleaned = hexString.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
        guard !cleaned.isEmpty, cleaned.count % 2 == 0 else {
            return .invalid(reason: "十六进制字符串长度非法")
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(cleaned.count / 2)
        var cursor = cleaned.startIndex
        while cursor < cleaned.endIndex {
            let next = cleaned.index(cursor, offsetBy: 2)
            guard let value = UInt8(cleaned[cursor..<next], radix: 16) else {
                return .invalid(reason: "包含非法十六进制字符")
            }
            bytes.append(value)
            cursor = next
        }
        return decodeFrame(Data(bytes))
    }

    /**
     * 根据温控阈值和模式推断誉风助手对应档位名称
     */
    public static func inferPresetMode(
        startTemp: Int,
        fullTemp: Int,
        stopTemp: Int,
        initialPower: Int,
        isForward: Bool,
        controlMode: YufengControlMode
    ) -> YufengPresetMode {
        if controlMode == .turbo {
            return initialPower == 20 ? .waterTurbo : .turbo
        }
        if isForward && startTemp == 37 && fullTemp == 68 && stopTemp == 35 && initialPower == 20 {
            return .silent
        }
        if isForward && startTemp == 37 && fullTemp == 58 && stopTemp == 35 && initialPower == 40 {
            return .balanced
        }
        if isForward && startTemp == 5 && fullTemp == 10 && stopTemp == 0 && initialPower == 100 {
            return .performance
        }
        return .custom
    }

    /**
     * 编码 8 字节温控参数写入指令
     */
    public static func encodeConfigCommand(_ config: YufengFanConfig) throws -> Data {
        try config.validate()
        let directionNibble: UInt8 = config.isForwardDirection ? 0x00 : 0x10
        let modeNibble: UInt8 = config.controlMode == .tempControl ? 0x00 : 0x01
        let flags = directionNibble | modeNibble
        var bytes: [UInt8] = [
            writeHeaderByte,
            UInt8(config.stopTempC),
            UInt8(config.startTempC),
            UInt8(config.fullTempC),
            UInt8(config.warnTempC),
            UInt8(config.initialPowerPercent),
            flags
        ]
        bytes.append(checksum(bytes: bytes, range: 1..<7))
        return Data(bytes)
    }

    /**
     * 编码 18 字节设备改名指令 固定 YuF 前缀右侧空格补齐至 16 字节
     */
    public static func encodeRenameCommand(suffix: String) throws -> Data {
        let scalars = Array(suffix.unicodeScalars)
        guard scalars.count <= maxNameSuffixLength,
              scalars.allSatisfy({ $0.value >= 0x20 && $0.value <= 0x7E }) else {
            throw YufengConfigValidationError.invalidDeviceName
        }
        let fullName = defaultNamePrefix + suffix
        var nameBytes = Array(fullName.utf8)
        while nameBytes.count < maxNameLength {
            nameBytes.append(0x20)
        }
        var bytes: [UInt8] = [writeHeaderByte, 0xC9]
        bytes.append(contentsOf: nameBytes)
        return Data(bytes)
    }

    /**
     * 编码 4 字节设置或清除密码指令 0 表示清除密码
     */
    public static func encodeSetPasswordCommand(_ password: Int) throws -> Data {
        guard (0...maxPasswordValue).contains(password) else {
            throw YufengConfigValidationError.invalidPassword
        }
        let high = UInt8((password >> 8) & 0xFF)
        let low = UInt8(password & 0xFF)
        return Data([writeHeaderByte, 0xCA, high, low])
    }

    /**
     * 编码 4 字节设备解锁指令
     */
    public static func encodeUnlockCommand(_ password: Int) throws -> Data {
        guard (1...maxPasswordValue).contains(password) else {
            throw YufengConfigValidationError.invalidUnlockPassword
        }
        let high = UInt8((password >> 8) & 0xFF)
        let low = UInt8(password & 0xFF)
        return Data([writeHeaderByte, 0xCB, high, low])
    }
}
