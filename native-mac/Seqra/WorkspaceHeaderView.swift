import AppKit
import SwiftUI

/// Seqra 2.0 头部（spec §2.10）— 全页面共享。
///
/// 左 = 当前页标题(22 semibold)；右 = 真搜索（输入即过滤全库执行任务，
/// 下拉结果 = 标题 + Space 名，点击 → 任务页并选中，Esc/点击外部关闭，最多 10 条）
/// + "＋ 新建任务" 主按钮（TaskCreationSheet）。
struct WorkspaceHeaderView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    @State private var query = ""
    @State private var showTaskSheet = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            // 左：当前页标题(22 semibold)
            Text(appState.route == .space ? "我的空间" : appState.route.title)
                .font(SeqraTheme.editorialFont(size: 22, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
                .lineLimit(1)

            if appState.route == .today {
                let count = store.todayTaskGroups(date: appState.todayDate).allOverdue.count
                if count > 0 {
                    Button {
                        appState.todayOverdueScrollRequest &+= 1
                    } label: {
                        LucideLabel("已逾期 \(count)", symbol: "circle-alert", iconSize: 12)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(SeqraTheme.danger)
                    }
                    .buttonStyle(.plain)
                    .help("查看逾期任务，包含已加入今日重点的任务")
                    .accessibilityIdentifier("today-overdue-summary")
                }
            }

            Spacer()

            searchField

            // 右："＋ 新建任务" 主按钮
            Button {
                showTaskSheet = true
            } label: {
                LucideLabel("新建任务", symbol: "plus", iconSize: 14).frame(width: 100)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 12)
        // 固定为 80pt，与回收站等页面共用同一顶栏基线；路由切到设置时不再发生纵向跳动。
        .frame(height: 80)
        .background(GlassWorkspaceBackground())
        .sheet(isPresented: $showTaskSheet) {
            TaskCreationSheet(isPresented: $showTaskSheet)
                .environmentObject(store)
                .environmentObject(appState)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openAddTaskSheet)) { _ in
            showTaskSheet = true
        }
        // macOS 会把窗口中的第一个 TextField 自动设为第一响应者；搜索框位于
        // 顶栏时，这会让进入空间页就像正在输入，进而屏蔽画布快捷键。首次挂载
        // 后显式清空该默认焦点，用户点击搜索框时仍按原生行为正常进入编辑。
        .background(WorkspaceInitialFocusResetter(isSearchFocused: searchFocused))
    }

    // MARK: - Search

    /// 搜索框：🔍 圆角 8，fieldBackground 底 + fieldStroke 描边 + textPrimary 文字（v4：
    /// 不再用 cardBackground/cardBorder——暗色主题下白底药丸残留），宽 200（spec §2.10）。
    private var searchField: some View {
        HStack(spacing: 6) {
            LucideIcon(symbol: "magnifyingglass", size: 12)
                .foregroundStyle(SeqraTheme.textSecondary)
            TextField("搜索任务...", text: $query, prompt: Text("搜索任务...").foregroundColor(SeqraTheme.textTertiary))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(SeqraTheme.textPrimary)
                .focused($searchFocused)
        }
        .padding(.horizontal, 10)
        .frame(width: 182, height: 32)
        .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                .strokeBorder(SeqraTheme.fieldStroke, lineWidth: 1)
        )
        .popover(isPresented: searchResultsPresented, arrowEdge: .bottom) {
            searchResultsPopover
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("搜索任务")
    }

    /// 输入非空且搜索框聚焦时展示结果下拉；外部点击 / Esc 关闭时清空查询。
    private var searchResultsPresented: Binding<Bool> {
        Binding(
            get: {
                searchFocused && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            },
            set: { presented in
                if !presented {
                    query = ""
                    searchFocused = false
                }
            }
        )
    }

    private var searchResultsPopover: some View {
        VStack(alignment: .leading, spacing: 0) {
            if searchResults.isEmpty {
                Text("未找到匹配任务")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
            } else {
                ForEach(Array(searchResults.enumerated()), id: \.element.id) { index, task in
                    if index > 0 {
                        Rectangle().fill(SeqraTheme.divider).frame(height: 1)
                    }
                    searchResultRow(task)
                }
            }
        }
        .frame(width: 260)
        .padding(.vertical, 4)
    }

    /// 结果行 = 标题 + Space 名；点击 → 导航任务页并选中该任务。
    private func searchResultRow(_ task: PlannerTask) -> some View {
        Button {
            openTask(task)
        } label: {
            HStack(spacing: 8) {
                Text(task.title)
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(spaceName(for: task) ?? "暂不分类")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Search Data

    /// 输入即过滤全库执行任务（过滤子任务与已删除），最多 10 条。
    private var searchResults: [PlannerTask] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return [] }
        let matched = store.executionTasks().filter { task in
            guard !task.isDeleted else { return false }
            return [task.title, task.note, task.owner]
                .joined(separator: " ")
                .lowercased()
                .contains(normalized)
        }
        .sorted { $0.updatedAt > $1.updatedAt }
        return Array(matched.prefix(10))
    }

    private func spaceName(for task: PlannerTask) -> String? {
        guard let sid = task.spaceID else { return nil }
        return store.spaces.first(where: { $0.id == sid })?.name
    }

    /// 点击结果：导航到 .task 页并选中任务（navigate 会清选中，需先导航再选中）。
    private func openTask(_ task: PlannerTask) {
        appState.navigate(to: .task)
        appState.selectTask(task)
        query = ""
        searchFocused = false
    }
}

/// 只处理窗口首次自动分配给搜索框的焦点，不改动用户主动点击后的输入焦点。
private struct WorkspaceInitialFocusResetter: NSViewRepresentable {
    let isSearchFocused: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.resetInitialFocus(from: view, searchIsFocused: isSearchFocused)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.resetInitialFocus(from: nsView, searchIsFocused: isSearchFocused)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        private var didResetWindowIDs = Set<ObjectIdentifier>()

        func resetInitialFocus(from view: NSView, searchIsFocused: Bool) {
            DispatchQueue.main.async {
                guard !searchIsFocused, let window = view.window else { return }
                let identifier = ObjectIdentifier(window)
                guard self.didResetWindowIDs.insert(identifier).inserted else { return }
                guard window.firstResponder is NSTextView || window.firstResponder is NSTextField else { return }
                window.makeFirstResponder(nil)
            }
        }
    }
}
