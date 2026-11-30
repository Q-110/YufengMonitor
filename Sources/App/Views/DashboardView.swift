import SwiftUI

/**
 * 誉风监控主面板 延续深蓝液态玻璃布局风格
 */
struct DashboardView: View {
    @ObservedObject var controller: MonitorController

    private var isAlertTimestamp: Bool {
        controller.connectionState == .disconnected && controller.isRidingMonitorActive
    }

    private var ringSubtitle: String? {
        switch controller.connectionState {
        case .connected:
            return nil
        case .waiting:
            return "连接中"
        case .disconnected:
            return controller.hasBoundDevice ? nil : "未绑定"
        }
    }

    var body: some View {
        ZStack {
            YufengTheme.backgroundGradient
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    deviceHeaderBar
                    heroGlassCard
                    fanChannelsCard
                    actionControlsSection
                    if !controller.statusMessage.isEmpty {
                        Text(controller.statusMessage)
                            .font(.footnote)
                            .foregroundStyle(YufengTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
        }
        .sheet(isPresented: $controller.isDevicePickerPresented) {
            DevicePickerSheet(controller: controller)
        }
    }

    private var deviceHeaderBar: some View {
        HStack(spacing: 12) {
            Button {
                controller.isDevicePickerPresented = true
            } label: {
                LiquidGlassTile(cornerRadius: 14) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 8, height: 8)
                        Text(controller.boundDeviceName ?? "点击绑定誉风风扇")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(YufengTheme.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(YufengTheme.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            LiquidGlassTile(cornerRadius: 14) {
                Text(controller.connectionState.displayLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(statusDotColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
        }
    }

    private var heroGlassCard: some View {
        LiquidGlassTile(cornerRadius: 24) {
            HStack(spacing: 14) {
                VStack(spacing: 10) {
                    TemperatureGaugeRing(
                        tempC: controller.latestTelemetry?.controllerTempC,
                        warnTempC: controller.latestTelemetry?.warnTempC ?? 75,
                        subtitle: ringSubtitle,
                        diameter: 126,
                        lineWidth: 11
                    )
                    Text(timestampDisplay)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            isAlertTimestamp ? YufengTheme.timestampAlert : YufengTheme.timestampNormal
                        )
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        metricTile(
                            icon: "wind",
                            value: controller.latestTelemetry.map { "\($0.fanDutyPercent)%" } ?? "--%",
                            tint: YufengTheme.tempLow
                        )
                        metricTile(
                            icon: "fanblades.fill",
                            value: controller.latestTelemetry.map { YufengFormatter.rpmText($0.peakFanRpm) } ?? "--",
                            tint: YufengTheme.tempNormal
                        )
                    }
                    HStack(spacing: 10) {
                        metricTile(
                            icon: "slider.horizontal.3",
                            value: controller.latestTelemetry?.presetMode.displayName ?? "--",
                            tint: YufengTheme.textPrimary
                        )
                        quickReadTileButton
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(18)
        }
    }

    private func metricTile(icon: String, value: String, tint: Color) -> some View {
        LiquidGlassTile(cornerRadius: 16) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                Text(value)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(YufengTheme.textPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .padding(.horizontal, 6)
        }
    }

    private var quickReadTileButton: some View {
        Button {
            controller.quickReadOnce()
        } label: {
            LiquidGlassTile(cornerRadius: 16) {
                VStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
                .frame(maxWidth: .infinity, minHeight: 68)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("快速读取并断开蓝牙")
    }

    private var fanChannelsCard: some View {
        let rpms = controller.latestTelemetry?.fanRpms ?? [0, 0, 0]
        return LiquidGlassTile(cornerRadius: 20) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { index in
                        let rpmValue = index < rpms.count ? rpms[index] : 0
                        VStack(spacing: 4) {
                            Text("风扇 \(index + 1)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(YufengTheme.textSecondary)
                            Text(controller.latestTelemetry == nil ? "--" : "\(rpmValue)")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(YufengTheme.textPrimary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("RPM")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(YufengTheme.textSecondary.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                        )
                    }
                }

                if let telemetry = controller.latestTelemetry {
                    HStack(spacing: 8) {
                        thresholdPill(label: "停", value: "\(telemetry.stopTempC)°")
                        thresholdPill(label: "启", value: "\(telemetry.startTempC)°")
                        thresholdPill(label: "全", value: "\(telemetry.fullTempC)°")
                        thresholdPill(label: "警", value: "\(telemetry.warnTempC)°")
                    }
                }
            }
            .padding(14)
        }
    }

    private func thresholdPill(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(YufengTheme.textSecondary)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(YufengTheme.textPrimary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }

    private var actionControlsSection: some View {
        VStack(spacing: 10) {
            if controller.isRidingMonitorActive {
                Button {
                    controller.stopRidingMonitor()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                        Text("断开并结束监控")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(YufengTheme.tempHigh.opacity(0.85))
                    )
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    controller.startRidingMonitor()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                        Text("开启骑行灵动岛")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundStyle(YufengTheme.backgroundBottom)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(YufengTheme.tempLow)
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    controller.quickReadOnce()
                } label: {
                    LiquidGlassTile(cornerRadius: 14) {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 14, weight: .semibold))
                            Text("快速读取")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(YufengTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    controller.stopRidingMonitor()
                } label: {
                    LiquidGlassTile(cornerRadius: 14) {
                        HStack(spacing: 6) {
                            Image(systemName: "power")
                                .font(.system(size: 14, weight: .semibold))
                            Text("释放蓝牙")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(YufengTheme.timestampAlert)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var statusDotColor: Color {
        switch controller.connectionState {
        case .connected:
            return YufengTheme.tempNormal
        case .waiting:
            return YufengTheme.tempLow
        case .disconnected:
            return YufengTheme.timestampAlert
        }
    }

    private var timestampDisplay: String {
        guard let lastUpdatedAt = controller.lastUpdatedAt else {
            return "--:--"
        }
        return YufengFormatter.timestampText(lastUpdatedAt)
    }
}
