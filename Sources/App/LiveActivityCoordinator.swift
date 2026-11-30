import ActivityKit
import Foundation

/**
 * 本地离线 Live Activity 生命周期与节流更新协调器
 */
@MainActor
final class LiveActivityCoordinator {
    private static let throttleIntervalSeconds: TimeInterval = 2.0
    private static let staleAfterSeconds: TimeInterval = 15.0
    private static let immediateTempDeltaC: Double = 0.5

    private var activeActivity: Activity<YufengFanAttributes>?
    private var lastPushDate: Date?
    private var lastPushedState: YufengFanAttributes.ContentState?

    var isRunning: Bool {
        restoreExistingIfNeeded()
        return activeActivity != nil
    }

    var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /**
     * 在进程重启或蓝牙后台唤醒后重新接管现有实时活动
     */
    func restoreExistingIfNeeded() {
        if let current = activeActivity, current.activityState == .active {
            return
        }
        activeActivity = Activity<YufengFanAttributes>.activities.first(where: { $0.activityState == .active })
    }

    /**
     * 在前台启动或复用当前设备的离线灵动岛监控卡片
     */
    func start(deviceName: String, initialState: YufengFanAttributes.ContentState) async throws {
        guard areActivitiesEnabled else {
            throw LiveActivityError.disabledBySystem
        }
        restoreExistingIfNeeded()

        if let current = activeActivity, current.attributes.deviceName == deviceName {
            await push(state: initialState, to: current)
            return
        }

        await endAll(finalState: nil)

        let attributes = YufengFanAttributes(deviceName: deviceName)
        let content = ActivityContent(
            state: initialState,
            staleDate: staleDate(for: initialState)
        )
        let created = try Activity<YufengFanAttributes>.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
        activeActivity = created
        lastPushDate = Date()
        lastPushedState = initialState
    }

    /**
     * 按数据显著变化或每 2 秒节流刷新实时活动内容
     */
    func update(state: YufengFanAttributes.ContentState, force: Bool = false) {
        restoreExistingIfNeeded()
        guard let activity = activeActivity else {
            return
        }
        guard shouldPush(state: state, force: force) else {
            return
        }
        lastPushDate = Date()
        lastPushedState = state
        Task {
            await push(state: state, to: activity)
        }
    }

    /**
     * 立即结束所有运行中的实时活动
     */
    func endAll(finalState: YufengFanAttributes.ContentState?) async {
        let existing = Activity<YufengFanAttributes>.activities
        let finalContent: ActivityContent<YufengFanAttributes.ContentState>? = finalState.map {
            ActivityContent(state: $0, staleDate: nil)
        }
        for activity in existing {
            await activity.end(finalContent, dismissalPolicy: .immediate)
        }
        activeActivity = nil
        lastPushDate = nil
        lastPushedState = nil
    }

    private func push(state: YufengFanAttributes.ContentState, to activity: Activity<YufengFanAttributes>) async {
        let content = ActivityContent(
            state: state,
            staleDate: staleDate(for: state)
        )
        await activity.update(content)
    }

    private func staleDate(for state: YufengFanAttributes.ContentState) -> Date? {
        state.connectionState == .connected
            ? state.updatedAt.addingTimeInterval(Self.staleAfterSeconds)
            : nil
    }

    private func shouldPush(state: YufengFanAttributes.ContentState, force: Bool) -> Bool {
        if force || lastPushedState == nil || lastPushDate == nil {
            return true
        }
        guard let previous = lastPushedState, let previousDate = lastPushDate else {
            return true
        }
        if state.connectionState != previous.connectionState || state.workMode != previous.workMode {
            return true
        }
        if abs(state.fanDutyPercent - previous.fanDutyPercent) >= 5 {
            return true
        }
        if let currentTemp = state.controllerTempC, let oldTemp = previous.controllerTempC {
            if abs(currentTemp - oldTemp) >= Self.immediateTempDeltaC {
                return true
            }
        } else if (state.controllerTempC == nil) != (previous.controllerTempC == nil) {
            return true
        }
        return Date().timeIntervalSince(previousDate) >= Self.throttleIntervalSeconds
    }
}

/**
 * 实时活动启动异常说明
 */
enum LiveActivityError: LocalizedError {
    case disabledBySystem

    var errorDescription: String? {
        switch self {
        case .disabledBySystem:
            return "系统未开启实时活动权限，请在 设置 → 誉风监控 中打开实时活动"
        }
    }
}
