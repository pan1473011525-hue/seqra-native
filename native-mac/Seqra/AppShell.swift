import SwiftUI

/// Seqra 2.0 的 macOS 三段式 UI 壳层。
///
/// Phase 1 只负责布局边界：业务数据仍由现有 ContentView 和 PlannerStore 提供，
/// 不在壳层中引入新的数据请求或持久化逻辑。
struct AppShell<SidebarContent: View, WorkspaceContent: View, ContextContent: View>: View {
    private let sidebar: SidebarContent
    private let workspace: WorkspaceContent
    private let contextPanel: ContextContent
    private let isContextPanelVisible: Bool
    private let onShowContextPanel: (() -> Void)?

    init(
        @ViewBuilder sidebar: () -> SidebarContent,
        @ViewBuilder workspace: () -> WorkspaceContent,
        isContextPanelVisible: Bool = true,
        onShowContextPanel: (() -> Void)? = nil,
        @ViewBuilder contextPanel: () -> ContextContent
    ) {
        self.sidebar = sidebar()
        self.workspace = workspace()
        self.contextPanel = contextPanel()
        self.isContextPanelVisible = isContextPanelVisible
        self.onShowContextPanel = onShowContextPanel
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 260, ideal: 286, max: 320)
        } detail: {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 0) {
                    workspace
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if isContextPanelVisible {
                        Divider()

                        contextPanel
                            .frame(width: 300)
                    }
                }

                if !isContextPanelVisible, let onShowContextPanel {
                    Button {
                        onShowContextPanel()
                    } label: {
                        Label("显示上下文", systemImage: "sidebar.right")
                    }
                    .buttonStyle(FlatGlassTextButtonStyle(isActive: false, height: 34, cornerRadius: 8))
                    .help("显示任务上下文面板")
                    .padding(14)
                }
            }
        }
    }
}
