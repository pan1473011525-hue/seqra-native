import SwiftUI

/// App 入口组合层。页面路由与工作区外壳由 RouteWorkspaceView 管理。
struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        RouteWorkspaceView()
            .environmentObject(appState)
            // Observe the published palette so a theme refresh preserves route,
            // sheet and scroll state instead of recreating the entire subtree.
            .tint(theme.glassPalette.accent)
            .preferredColorScheme(theme.glassPalette.isDark ? .dark : .light)
    }
}
