import ActivityKit
import Foundation

/**
 * 蓝牙连接阶段状态
 */
public enum YufengConnectionState: String, Codable, Hashable, Sendable {
    case waiting
    case connected
    case disconnected

    public var displayLabel: String {
        switch self {
        case .waiting:
            return "等待靠近"
        case .connected:
            return "已连接"
        case .disconnected:
            return "已断开"
        }
    }
}

/**
 * 主 App 与灵动岛实时活动共享的数据契约
 */
public struct YufengFanAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var controllerTempC: Double?
        public var fanRpms: [Int]
        public var fanDutyPercent: Int
        public var warnTempC: Int
        public var workMode: String
        public var connectionState: YufengConnectionState
        public var updatedAt: Date

        public var peakFanRpm: Int {
            fanRpms.max() ?? 0
        }

        public init(
            controllerTempC: Double?,
            fanRpms: [Int],
            fanDutyPercent: Int,
            warnTempC: Int,
            workMode: String,
            connectionState: YufengConnectionState,
            updatedAt: Date
        ) {
            self.controllerTempC = controllerTempC
            self.fanRpms = fanRpms
            self.fanDutyPercent = fanDutyPercent
            self.warnTempC = warnTempC
            self.workMode = workMode
            self.connectionState = connectionState
            self.updatedAt = updatedAt
        }

        public static func from(
            telemetry: YufengTelemetry?,
            connectionState: YufengConnectionState,
            updatedAt: Date
        ) -> ContentState {
            ContentState(
                controllerTempC: telemetry?.controllerTempC,
                fanRpms: telemetry?.fanRpms ?? [0, 0, 0],
                fanDutyPercent: telemetry?.fanDutyPercent ?? 0,
                warnTempC: telemetry?.warnTempC ?? 75,
                workMode: telemetry?.presetMode.displayName ?? "--",
                connectionState: connectionState,
                updatedAt: updatedAt
            )
        }
    }

    public var deviceName: String

    public init(deviceName: String) {
        self.deviceName = deviceName
    }
}

/**
 * 温度转速与时间戳的统一格式化工具
 */
public enum YufengFormatter {
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    private static let shortTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    public static func temperatureText(_ tempC: Double?) -> String {
        guard let tempC else {
            return "--.-°"
        }
        return String(format: "%.1f°", tempC)
    }

    public static func compactTemperatureText(_ tempC: Double?) -> String {
        guard let tempC else {
            return "--°"
        }
        return String(format: "%.0f°", tempC)
    }

    public static func rpmText(_ rpm: Int) -> String {
        if rpm >= 10000 {
            return String(format: "%.1fk", Double(rpm) / 1000.0)
        }
        return "\(rpm)"
    }

    public static func timestampText(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    public static func detailTimeText(_ date: Date) -> String {
        shortTimeFormatter.string(from: date)
    }
}
