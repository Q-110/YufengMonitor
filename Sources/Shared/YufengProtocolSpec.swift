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
    case silent
    case balanced
    case performance
    case custom

    public var displayName: String {
        switch self {
        case .turbo:
            return "转把模式"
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
    public static let telemetryFrameLength = 18
    public static let shortAckFrameLength = 2
    public static let telemetryHeaderByte: UInt8 = 0xA5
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
            return .turbo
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
}
