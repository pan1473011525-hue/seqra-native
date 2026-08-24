import SwiftUI

/// Seqra 2.0 工作区外壳：AppShell 三栏（Sidebar 220 / Workspace / Context Panel 320）。
///
/// 页面路由由 WorkspaceRouterView 按 appState.route 分发；
/// 侧栏内容由 SeqraSidebarView 提供；选中任务经 ContextPanelView 展示与编辑。
/// 1.x 遗留头部（weekStrip / sortControls / summaryPanel / taskGrid / 画布入口等）
/// 已在 Phase F 死代码清理中移除。
struct RouteWorkspaceView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        plannerShell
            .onAppear {
                store.loadTodayFocus(date: appState.todayDate)
                applyDebugPresentationStateIfNeeded()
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
                    if !theme.palette.isDark {
                        Rectangle().fill(theme.palette.divider).frame(height: 1)
                    }
                    WorkspaceRouterView()
                }
            },
            contextPanel: {
                ContextPanelView(selectedTask: selectedTaskForContext)
            }
        )
        .sheet(item: $appState.editingTask) { task in
            TaskEditSheet(task: task)
                .environmentObject(store)
                .environmentObject(appState)
        }
        // 建立主题依赖；AppShell 会按区域重建静态 token 的使用者。
        .tint(theme.palette.accent)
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
