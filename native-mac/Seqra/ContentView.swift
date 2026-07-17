import SwiftUI

/// App 入口组合层。页面路由与工作区外壳由 RouteWorkspaceView 管理。
struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        RouteWorkspaceView()
            .environmentObject(appState)
            // 换主题整树重建（v2-14）：SeqraTheme 静态 token 读 palette，
            // revision +1 时全部视图重建使运行期生效（换主题仅发生在设置页，代价可接受）。
            .id(theme.revision)
    }
}
