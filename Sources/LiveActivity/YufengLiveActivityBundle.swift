import SwiftUI
import WidgetKit

/**
 * 实时活动扩展唯一入口 仅注册灵动岛与锁屏卡片
 */
@main
struct YufengLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        YufengLiveActivityWidget()
    }
}
