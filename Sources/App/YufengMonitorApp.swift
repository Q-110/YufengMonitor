import SwiftUI

/**
 * 誉风监控 iOS 主应用入口
 */
@main
struct YufengMonitorApp: App {
    @StateObject private var controller = MonitorController.shared

    init() {
        YufengAppShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            DashboardView(controller: controller)
                .preferredColorScheme(.dark)
                .onOpenURL { incomingURL in
                    controller.handleIncomingURL(incomingURL)
                }
        }
    }
}
