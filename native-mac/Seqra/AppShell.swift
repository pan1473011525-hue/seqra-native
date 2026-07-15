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
                            .frame(width: 276)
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

struct CyclePlaceholderView: View {
    var body: some View {
        RoutePlaceholderView(title: "周期", systemImage: "calendar", message: "Cycle 周期系统将在此建立日、周、月、季度、半年和年度视图。")
    }
}

struct TaskPlaceholderView: View {
    var body: some View {
        RoutePlaceholderView(title: "任务", systemImage: "checklist", message: "任务中心将集中管理任务执行、筛选和上下文。")
    }
}

struct SpacePlaceholderView: View {
    var body: some View {
        RoutePlaceholderView(title: "空间", systemImage: "square.grid.2x2", message: "Space 项目空间将在此承载 Canvas、节点关系和任务关联。")
    }
}

private struct RoutePlaceholderView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(SeqraTheme.accent)
            Text(title)
                .font(.title2.weight(.bold))
            Text(message)
                .font(.callout)
                .foregroundStyle(SeqraTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .background(SeqraTheme.appBackground)
    }
}
