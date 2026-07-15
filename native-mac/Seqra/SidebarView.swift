import SwiftUI

/// Sidebar 的视觉和布局边界。
/// 具体筛选、模块管理和数据操作仍由现有 ContentView 提供，保证 Phase 1 不改变行为。
struct SidebarView<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .background(SeqraTheme.sidebarBackground)
    }
}

/// 一级导航内容边界。具体筛选和旧任务操作由工作区逐步迁移。
struct SidebarContentView<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
    }
}

/// 1.x 任务筛选、模块和数据工具的兼容挂载层。
struct LegacyTaskControls<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
    }
}
