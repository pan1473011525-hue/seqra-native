import SwiftUI

/// Sidebar 的视觉和布局边界（底色 + 内边距）。
/// 具体内容由 SeqraSidebarView 提供。
struct SidebarView<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, 15)
            .padding(.vertical, 22)
            .background(SeqraTheme.sidebarBackground)
    }
}
