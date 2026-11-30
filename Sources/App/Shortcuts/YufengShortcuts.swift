import AppIntents

/**
 * 快捷指令 一键释放誉风风扇蓝牙连接
 */
struct ReleaseBluetoothIntent: AppIntent {
    static var title: LocalizedStringResource = "释放誉风蓝牙"
    static var description = IntentDescription("立即断开风扇蓝牙并关闭灵动岛，方便切回微信誉风助手调参")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        MonitorController.shared.releaseBluetooth()
        return .result()
    }
}

/**
 * 快捷指令 恢复靠近车辆自动连接风扇蓝牙
 */
struct ConnectBluetoothIntent: AppIntent {
    static var title: LocalizedStringResource = "连接誉风蓝牙"
    static var description = IntentDescription("恢复靠近通电车辆自动连接蓝牙并持续同步温度与转速")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        MonitorController.shared.enableAutoConnect()
        return .result()
    }
}

/**
 * 快捷指令 手动开启誉风灵动岛卡片
 */
struct StartLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "开启誉风灵动岛"
    static var description = IntentDescription("在前台手动开启锁屏与灵动岛温度转速监控卡片")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        MonitorController.shared.startLiveActivity()
        return .result()
    }
}

/**
 * 向系统快捷指令 App 注册誉风监控快捷动作
 */
struct YufengAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ReleaseBluetoothIntent(),
            phrases: [
                "在\(.applicationName)释放蓝牙",
                "断开\(.applicationName)蓝牙"
            ],
            shortTitle: "释放誉风蓝牙",
            systemImageName: "power"
        )
        AppShortcut(
            intent: ConnectBluetoothIntent(),
            phrases: [
                "在\(.applicationName)连接风扇蓝牙",
                "用\(.applicationName)重新连接蓝牙"
            ],
            shortTitle: "连接誉风蓝牙",
            systemImageName: "dot.radiowaves.left.and.right"
        )
        AppShortcut(
            intent: StartLiveActivityIntent(),
            phrases: [
                "在\(.applicationName)开启灵动岛",
                "使用\(.applicationName)看控制器温度"
            ],
            shortTitle: "开启誉风灵动岛",
            systemImageName: "rectangle.topthird.inset.filled"
        )
    }
}
