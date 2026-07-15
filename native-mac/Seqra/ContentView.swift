import SwiftUI

/// App 入口组合层。页面路由、旧任务逻辑和具体工作区均由 RouteWorkspaceView 管理。
struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    let canvasRepository: TaskCanvasRepository
    let dailyBoardRepository: DailyBoardRepository

    var body: some View {
        RouteWorkspaceView(
            canvasRepository: canvasRepository,
            dailyBoardRepository: dailyBoardRepository
        )
        .environmentObject(appState)
    }
}
