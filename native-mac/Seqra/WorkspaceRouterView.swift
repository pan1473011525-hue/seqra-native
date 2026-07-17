import SwiftUI

/// Seqra 2.0 Workspace Router — pure page dispatch based on appState.route.
struct WorkspaceRouterView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    var body: some View {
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
}
