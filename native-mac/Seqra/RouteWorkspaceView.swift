import SwiftUI

/// Two-column workspace with task details presented at the center of the whole window.
struct RouteWorkspaceView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        plannerShell
            .onAppear {
                appState.refreshCalendarDay()
                store.loadTodayFocus(date: appState.todayDate)
                applyDebugPresentationStateIfNeeded()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                appState.refreshCalendarDay()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                appState.refreshCalendarDay()
            }
            .onChange(of: appState.todayDate) { _, newDate in
                // 今日重点按天隔离（v2-11）：日期切换即重载对应日期的 placements。
                store.loadTodayFocus(date: newDate)
            }
    }

    private var plannerShell: some View {
        AppShell(
            sidebar: {
                SidebarView {
                    sidebar
                }
            },
            workspace: {
                VStack(spacing: 0) {
                    WorkspaceHeaderView()
                    WorkspaceRouterView()
                }
            },
            contextPanel: {
                EmptyView()
            }
        )
        .modifier(GlassTaskPresentation())
        .modifier(GlassPairingPresentation())
        .ignoresSafeArea(.container, edges: .top)
        // 建立主题依赖；AppShell 会按区域重建静态 token 的使用者。
        .tint(theme.glassPalette.accent)
    }

    private var sidebar: some View {
        SeqraSidebarView(
            onNavigate: { self.navigate(to: $0) }
        )
    }

    /// Context Panel 数据源：优先取 store 中的实时任务（编辑后联动刷新）。
    private var selectedTaskForContext: PlannerTask? {
        guard let selectedTask = appState.selectedTask else { return nil }
        return store.tasks.first(where: { $0.id == selectedTask.id }) ?? selectedTask
    }

    private func navigate(to route: SeqraRoute) {
        withAnimation(SeqraMotion.selection) {
            appState.navigate(to: route)
        }
    }

    private func applyDebugPresentationStateIfNeeded() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("--seqra-demo-data") else { return }
        switch appState.route {
        case .task:
            if appState.selectedTask == nil,
               let task = store.executionTasks().first(where: { store.stepProgress(for: $0).total > 0 }) {
                appState.selectTask(task)
            }
        case .space:
            if ProcessInfo.processInfo.arguments.contains("--seqra-space-overview") {
                appState.selectSpace(nil)
                break
            }
            if appState.selectedSpaceID == nil,
               let space = store.spaces.first(where: { $0.deletedAt == nil }) {
                appState.selectSpace(space.id)
            }
        default:
            break
        }
        #endif
    }
}
