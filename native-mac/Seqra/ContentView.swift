import SwiftUI

/// App 入口组合层。页面路由与工作区外壳由 RouteWorkspaceView 管理。
struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        RouteWorkspaceView()
            .environmentObject(appState)
    }
}
