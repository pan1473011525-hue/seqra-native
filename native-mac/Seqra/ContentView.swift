import SwiftUI

/// App 入口组合层。页面路由与工作区外壳由 RouteWorkspaceView 管理。
struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        RouteWorkspaceView()
            .environmentObject(appState)
            // v3：全局 tint 跟随主题色——Toggle / 系统 Picker / 默认按钮 / 菜单快捷键等
            // 系统控件全部呈现 accent，而非系统蓝。`.id(theme.revision)` 重建时 tint 同步刷新。
            .tint(SeqraTheme.accent)
            // 换主题整树重建（v2-14）：SeqraTheme 静态 token 读 palette，
            // revision +1 时全部视图重建使运行期生效（换主题仅发生在设置页，代价可接受）。
            .id(theme.revision)
    }
}
