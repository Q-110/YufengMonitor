import SwiftUI

/**
 * 深蓝液态玻璃视觉主题与温度分级色板
 */
public enum YufengTheme {
    public static let backgroundTop = Color(hex: 0x0B162C)
    public static let backgroundMid = Color(hex: 0x102546)
    public static let backgroundBottom = Color(hex: 0x081224)

    public static let glassFill = Color.white.opacity(0.09)
    public static let glassBorder = Color.white.opacity(0.18)
    public static let trackStroke = Color.white.opacity(0.16)

    public static let textPrimary = Color(hex: 0xF2F7FF)
    public static let textSecondary = Color(hex: 0xB8CBE6)
    public static let timestampNormal = Color(hex: 0xDCEBFF)
    public static let timestampAlert = Color(hex: 0xFFB45D)

    public static let tempLow = Color(hex: 0x7EC8FF)
    public static let tempNormal = Color(hex: 0x4CE9A2)
    public static let tempWarm = Color(hex: 0xFFD166)
    public static let tempHigh = Color(hex: 0xFF6B6B)
    public static let tempIdle = Color(hex: 0x8BA3C7)

    public static let backgroundGradient = LinearGradient(
        colors: [backgroundTop, backgroundMid, backgroundBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /**
     * 按控制器温度返回分级颜色
     */
    public static func temperatureColor(tempC: Double?, warnTempC: Int = 75) -> Color {
        guard let tempC else {
            return tempIdle
        }
        let highThreshold = Double(max(65, warnTempC))
        if tempC >= highThreshold {
            return tempHigh
        }
        if tempC >= 55 {
            return tempWarm
        }
        if tempC >= 40 {
            return tempNormal
        }
        return tempLow
    }

    /**
     * 将温度映射到圆环进度 0 到 1
     */
    public static func temperatureProgress(tempC: Double?, maxScaleC: Double = 90) -> Double {
        guard let tempC else {
            return 0
        }
        return min(1.0, max(0.0, tempC / maxScaleC))
    }
}

/**
 * 液态玻璃圆环温度表盘
 */
public struct TemperatureGaugeRing: View {
    public let tempC: Double?
    public let warnTempC: Int
    public let subtitle: String?
    public let diameter: CGFloat
    public let lineWidth: CGFloat

    public init(
        tempC: Double?,
        warnTempC: Int = 75,
        subtitle: String? = nil,
        diameter: CGFloat = 112,
        lineWidth: CGFloat = 10
    ) {
        self.tempC = tempC
        self.warnTempC = warnTempC
        self.subtitle = subtitle
        self.diameter = diameter
        self.lineWidth = lineWidth
    }

    public var body: some View {
        let accent = YufengTheme.temperatureColor(tempC: tempC, warnTempC: warnTempC)
        let progress = YufengTheme.temperatureProgress(tempC: tempC)

        ZStack {
            Circle()
                .stroke(YufengTheme.trackStroke, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    accent,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(YufengFormatter.temperatureText(tempC))
                    .font(.system(size: diameter * 0.25, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: max(10, diameter * 0.115), weight: .semibold))
                        .foregroundStyle(YufengTheme.textPrimary.opacity(0.9))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, lineWidth + 4)
        }
        .frame(width: diameter, height: diameter)
    }
}

/**
 * 液态玻璃小卡片容器
 */
public struct LiquidGlassTile<Content: View>: View {
    private let cornerRadius: CGFloat
    private let content: Content

    public init(cornerRadius: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(YufengTheme.glassFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(YufengTheme.glassBorder, lineWidth: 1)
            )
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}
