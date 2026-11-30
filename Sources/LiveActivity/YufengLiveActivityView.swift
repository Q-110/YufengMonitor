import ActivityKit
import SwiftUI
import WidgetKit

/**
 * 誉风土豆控制器温度与转速的锁屏与灵动岛实时活动视图
 */
struct YufengLiveActivityWidget: Widget {
    private static let stopURL = URL(string: "yufengmonitor://stop")!
    private static let openURL = URL(string: "yufengmonitor://open")!

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: YufengFanAttributes.self) { context in
            LockScreenLiveCardView(
                deviceName: context.attributes.deviceName,
                state: context.state,
                isStale: context.isStale,
                stopURL: Self.stopURL
            )
            .activityBackgroundTint(YufengTheme.backgroundTop.opacity(0.92))
            .activitySystemActionForegroundColor(YufengTheme.textPrimary)
        } dynamicIsland: { context in
            let tempColor = YufengTheme.temperatureColor(
                tempC: context.state.controllerTempC,
                warnTempC: context.state.warnTempC
            )
            let isAlert = context.isStale || context.state.connectionState == .disconnected

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(YufengFormatter.temperatureText(context.state.controllerTempC))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(tempColor)
                        .monospacedDigit()
                        .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.controllerTempC == nil ? "" : "\(context.state.fanDutyPercent)%")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(YufengTheme.tempLow)
                            .monospacedDigit()
                        Text(context.state.workMode)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(YufengTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.center) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(connectionDotColor(state: context.state.connectionState, isStale: context.isStale))
                            .frame(width: 6, height: 6)
                        Text(context.attributes.deviceName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(YufengTheme.textPrimary)
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    let channelCount = (context.state.fanRpms.count >= 3 && context.state.fanRpms[2] > 0) ? 3 : 2
                    let hasTelemetry = context.state.controllerTempC != nil
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            ForEach(0..<channelCount, id: \.self) { index in
                                let rpm = index < context.state.fanRpms.count ? context.state.fanRpms[index] : 0
                                HStack(spacing: 3) {
                                    Text("F\(index + 1)")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(YufengTheme.textSecondary)
                                    Text(hasTelemetry ? YufengFormatter.rpmText(rpm) : "")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(YufengTheme.textPrimary)
                                        .monospacedDigit()
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                            }
                        }

                        HStack {
                            Text(hasTelemetry ? YufengFormatter.timestampText(context.state.updatedAt) : "")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(isAlert ? YufengTheme.timestampAlert : YufengTheme.timestampNormal)
                                .monospacedDigit()
                            Spacer()
                            Link(destination: Self.stopURL) {
                                Image(systemName: "power")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule()
                                            .fill(YufengTheme.tempHigh.opacity(0.85))
                                    )
                            }
                            .accessibilityLabel("释放蓝牙")
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(tempColor)
                    Text(YufengFormatter.temperatureText(context.state.controllerTempC))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(tempColor)
                        .monospacedDigit()
                }
            } compactTrailing: {
                if isAlert {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(YufengTheme.timestampAlert)
                } else if context.state.connectionState == .waiting {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(YufengTheme.tempLow)
                } else if context.state.controllerTempC != nil {
                    HStack(spacing: 3) {
                        Image(systemName: "fanblades.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(YufengTheme.tempLow)
                        Text("\(context.state.fanDutyPercent)%")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(YufengTheme.textPrimary)
                            .monospacedDigit()
                    }
                }
            } minimal: {
                Text(YufengFormatter.compactTemperatureText(context.state.controllerTempC))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(tempColor)
                    .monospacedDigit()
            }
            .widgetURL(Self.openURL)
            .keylineTint(tempColor)
        }
    }

    private func connectionDotColor(state: YufengConnectionState, isStale: Bool) -> Color {
        if isStale || state == .disconnected {
            return YufengTheme.timestampAlert
        }
        return state == .connected ? YufengTheme.tempNormal : YufengTheme.tempLow
    }
}

/**
 * 锁屏实时卡片 深蓝液态玻璃双栏结构
 */
private struct LockScreenLiveCardView: View {
    let deviceName: String
    let state: YufengFanAttributes.ContentState
    let isStale: Bool
    let stopURL: URL

    private var isAlert: Bool {
        isStale || state.connectionState == .disconnected
    }

    private var hasTelemetry: Bool {
        state.controllerTempC != nil
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 6) {
                TemperatureGaugeRing(
                    tempC: state.controllerTempC,
                    warnTempC: state.warnTempC,
                    subtitle: nil,
                    diameter: 82,
                    lineWidth: 8
                )
                Text(hasTelemetry ? YufengFormatter.timestampText(state.updatedAt) : "")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(isAlert ? YufengTheme.timestampAlert : YufengTheme.timestampNormal)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .frame(width: 108)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    compactTile(icon: "wind", value: hasTelemetry ? "\(state.fanDutyPercent)%" : "", tint: YufengTheme.tempLow)
                    compactTile(icon: "fanblades.fill", value: hasTelemetry ? YufengFormatter.rpmText(state.peakFanRpm) : "", tint: YufengTheme.tempNormal)
                }
                HStack(spacing: 8) {
                    compactTile(icon: "slider.horizontal.3", value: state.workMode, tint: YufengTheme.textPrimary)
                    Link(destination: stopURL) {
                        LiquidGlassTile(cornerRadius: 12) {
                            Image(systemName: "power")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(YufengTheme.timestampAlert)
                                .frame(maxWidth: .infinity, minHeight: 42)
                        }
                    }
                    .accessibilityLabel("释放蓝牙")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(YufengTheme.backgroundGradient)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(deviceName)
    }

    private func compactTile(icon: String, value: String, tint: Color) -> some View {
        LiquidGlassTile(cornerRadius: 12) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(YufengTheme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 42)
            .padding(.horizontal, 6)
        }
    }
}
