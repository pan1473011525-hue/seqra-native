import SwiftUI

/// The 2.8 shell has two columns, including when the preserved canvas is visible.
struct AppShell<SidebarContent: View, WorkspaceContent: View, ContextContent: View>: View {
    @EnvironmentObject private var theme: ThemeManager
    private let sidebar: SidebarContent
    private let workspace: WorkspaceContent
    init(@ViewBuilder sidebar: () -> SidebarContent, @ViewBuilder workspace: () -> WorkspaceContent,
         @ViewBuilder contextPanel: () -> ContextContent) {
        self.sidebar = sidebar(); self.workspace = workspace()
    }
    var body: some View {
        HStack(spacing: 0) {
            sidebar.id(theme.presetID)
                .frame(width: SeqraTheme.sidebarWidth)
                .frame(maxHeight: .infinity).clipped()
                .background(.ultraThinMaterial)
                .background(SeqraTheme.sidebarBackground)
                .contentShape(Rectangle())
                .zIndex(1)
            Rectangle().fill(SeqraTheme.divider.opacity(0.5)).frame(width: 0.5)
            workspace.id(theme.presetID)
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                .contentShape(Rectangle())
        }
        .background(SeqraTheme.appBackground)
    }
}
