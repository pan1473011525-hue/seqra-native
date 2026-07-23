import SwiftUI

/// Seqra 2.0 fixed three-column shell.
///
/// ┌────────┬────────────────────┬──────────────┐
/// │ Sidebar│    Workspace       │ Context      │
/// │ 220px  │    flexible        │ Panel 320px  │
/// └────────┴────────────────────┴──────────────┘
///
/// Context Panel is always visible; no show/hide toggle needed.
/// 宽度使用 SeqraTheme token（spec §1.3：Sidebar 220 / Context Panel 320）。
struct AppShell<SidebarContent: View, WorkspaceContent: View, ContextContent: View>: View {
    private let sidebar: SidebarContent
    private let workspace: WorkspaceContent
    private let contextPanel: ContextContent

    init(
        @ViewBuilder sidebar: () -> SidebarContent,
        @ViewBuilder workspace: () -> WorkspaceContent,
        @ViewBuilder contextPanel: () -> ContextContent
    ) {
        self.sidebar = sidebar()
        self.workspace = workspace()
        self.contextPanel = contextPanel()
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: SeqraTheme.sidebarWidth)
                .frame(maxHeight: .infinity)
                // 画布可以在其自身视口内无限移动，但绝不能越出工作区参与侧栏命中。
                .clipped()
                .background(SeqraTheme.sidebarBackground)
                .zIndex(2)

            Rectangle().fill(SeqraTheme.divider).frame(width: 1)

            workspace
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // 为中部工作区建立独立裁剪层；缩放后的画布内容和覆盖层均止于此边界。
                .clipped()
                .background(SeqraTheme.appBackground)
                .zIndex(0)

            Rectangle().fill(SeqraTheme.divider).frame(width: 1)

            contextPanel
                .frame(width: SeqraTheme.panelWidth)
                .frame(maxHeight: .infinity)
                .clipped()
                .background(SeqraTheme.panelBackground)
                .zIndex(2)
        }
        // v3：整壳衬底——分栏缝/圆角抗锯齿等任何 1px 缝隙都透出主题底色，
        // 而不是 macOS 窗口默认白底（暗色主题"白条"根因之一）。
        .background(SeqraTheme.appBackground)
        .clipped()
    }
}
