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
    @EnvironmentObject private var theme: ThemeManager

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
        // 壳层直接观察主题。不能只由中部路由观察，否则侧栏、分栏线和右侧面板
        // 会保留上一次主题的静态 token。
        let palette = theme.palette

        GeometryReader { proxy in
            let showsContextPanel = proxy.size.width >= 1040
            let adaptiveSidebarWidth = proxy.size.width < 960 ? 184.0 : SeqraTheme.sidebarWidth

            HStack(spacing: 0) {
                sidebar
                // SeqraTheme 是兼容静态 token；以区域为粒度重建可保证每个
                // 子组件在主题切换时重新读取 token，同时保留 AppState/PlannerStore。
                .id(theme.presetID)
                .frame(width: adaptiveSidebarWidth)
                .frame(maxHeight: .infinity)
                // 画布可以在其自身视口内无限移动，但绝不能越出工作区参与侧栏命中。
                .clipped()
                .background(palette.sidebarBackground)
                .zIndex(2)

                Rectangle().fill(palette.divider.opacity(0.62)).frame(width: 1)

                workspace
                .id(theme.presetID)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // 为中部工作区建立独立裁剪层；缩放后的画布内容和覆盖层均止于此边界。
                .clipped()
                .background(palette.appBackground)
                .zIndex(0)

                if showsContextPanel {
                    Rectangle().fill(palette.divider.opacity(0.62)).frame(width: 1)

                    contextPanel
                        .id(theme.presetID)
                        .frame(width: SeqraTheme.panelWidth)
                        .frame(maxHeight: .infinity)
                        .clipped()
                        .background(palette.panelBackground)
                        .zIndex(2)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(SeqraMotion.selection, value: showsContextPanel)
        }
        // v3：整壳衬底——分栏缝/圆角抗锯齿等任何 1px 缝隙都透出主题底色，
        // 而不是 macOS 窗口默认白底（暗色主题"白条"根因之一）。
        .background(palette.appBackground)
    }
}
