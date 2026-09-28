import SwiftUI

/// Seqra 2.0 Workspace Router — pure page dispatch based on appState.route.
struct WorkspaceRouterView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        Group {
            switch appState.route {
            case .today:
                TodayPage()
            case .cycle:
                CyclePage()
            case .task:
                TaskPage()
            case .space:
                SpacePage()
            case .data:
                DataPage()
            case .trash:
                TrashPage()
            case .settings:
                SettingsView()
            }
        }
        // 主题变更会由 AppShell 在区域边界刷新这里的静态 token 使用者。
        .tint(theme.glassPalette.accent)
    }
}
