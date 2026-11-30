import AppIntents

/**
 * 快捷指令 一键开启誉风骑行灵动岛监控
 */
struct StartRidingMonitorIntent: AppIntent {
    static var title: LocalizedStringResource = "开启誉风骑行监控"
    static var description = IntentDescription("启动灵动岛卡片并在靠近车辆时自动连接风扇蓝牙")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        MonitorController.shared.startRidingMonitor()
        return .result()
    }
}

/**
 * 快捷指令 一键断开并结束监控
 */
struct StopRidingMonitorIntent: AppIntent {
    static var title: LocalizedStringResource = "断开誉风蓝牙监控"
    static var description = IntentDescription("立即释放风扇蓝牙连接并关闭灵动岛")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        MonitorController.shared.stopRidingMonitor()
        return .result()
    }
}

/**
 * 快捷指令 快速读取一次参数后自动断开
 */
struct QuickReadFanIntent: AppIntent {
    static var title: LocalizedStringResource = "快速读取誉风温度"
    static var description = IntentDescription("连接读取一帧控制器温度与转速后立即释放蓝牙")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        MonitorController.shared.quickReadOnce()
        return .result()
    }
}

/**
 * 向系统快捷指令 App 注册誉风监控快捷动作
 */
struct YufengAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartRidingMonitorIntent(),
            phrases: [
                "在\(.applicationName)开启骑行监控",
                "使用\(.applicationName)看控制器温度"
            ],
            shortTitle: "开启骑行监控",
            systemImageName: "fanblades.fill"
        )
        AppShortcut(
            intent: StopRidingMonitorIntent(),
            phrases: [
                "在\(.applicationName)断开蓝牙监控"
            ],
            shortTitle: "断开监控",
            systemImageName: "power"
        )
        AppShortcut(
            intent: QuickReadFanIntent(),
            phrases: [
                "用\(.applicationName)快速读取温度"
            ],
            shortTitle: "快速读取",
            systemImageName: "thermometer.medium"
        )
    }
}
