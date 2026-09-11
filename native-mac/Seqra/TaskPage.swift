import SwiftUI

/// Seqra 2.0 Task 页（spec §2.6）。
///
/// 常规分组顺序：待开始 → 规划中 → 推进中 → 已完成（默认折叠 "已完成 n ▾"）。
/// 有逾期任务时“已逾期”置顶；无逾期任务时保留空态并移到“已完成”上方。
/// 组标题 = 状态名 + 计数；组内优先级 高→中→低，同级按截止日期。
/// 任务行 = 共享 TaskRow（chip=Space 名、日期、优先级点）；
/// 右键菜单 = 设为/取消今日重点、编辑、移到回收站（确认）。
struct TaskPage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @State private var showCompleted = false
    @State private var taskPendingTrash: PlannerTask?

    /// 逾期有内容才占据首屏最高优先级；空逾期不打断日常工作流。
    private var openGroupOrder: [TaskDisplayStatus] {
        let workflow: [TaskDisplayStatus] = [.todo, .planning, .active]
        return tasksWith(.overdue).isEmpty ? workflow + [.overdue] : [.overdue] + workflow
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if appState.taskReviewFilter != .all {
                    HStack {
                        Text(appState.taskReviewFilter.rawValue).font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button("显示全部任务") { appState.taskReviewFilter = .all }
                    }.padding(.horizontal, 24).padding(.top, 16)
                }

                if visibleTasks.isEmpty {
                    EmptyStateView(
                        icon: "checklist",
                        text: appState.taskReviewFilter == .all ? "还没有任务" : "没有符合条件的任务",
                        detail: appState.taskReviewFilter == .all ? "点击右上角「＋ 新建任务」开始规划" : "可以切换筛选查看其他任务"
                    )
                } else {
                    VStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
                        ForEach(openGroupOrder, id: \.self) { status in
                            statusGroup(status)
                                .id(status.id)
                        }
                        completedGroup
                            .id(TaskDisplayStatus.done.id)
                    }
                    .frame(maxWidth: 860, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, SeqraTheme.spacing24)
                    .padding(.vertical, SeqraTheme.spacing20)
                }
            }
            .background(SeqraTheme.appBackground)
            .seqraPlainScroll()
            .onAppear { focusRequestedGroup(using: proxy) }
            .onChange(of: appState.taskPageFocus) { _, _ in focusRequestedGroup(using: proxy) }
        }
        .alert(
            "移到回收站？",
            isPresented: Binding(
                get: { taskPendingTrash != nil },
                set: { if !$0 { taskPendingTrash = nil } }
            ),
            presenting: taskPendingTrash
        ) { task in
            Button("移到回收站", role: .destructive) {
                withAnimation(SeqraMotion.listChange) {
                    store.moveToTrash(task)
                }
            }
            Button("取消", role: .cancel) {}
        } message: { task in
            Text("「\(task.title)」将移入回收站，15 天后自动彻底删除。")
        }
    }

    // MARK: - 分组

    private func statusGroup(_ status: TaskDisplayStatus) -> some View {
        let tasks = tasksWith(status)
        return VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            groupHeader(title: status.rawValue, count: tasks.count)

            if tasks.isEmpty {
                Text("暂无任务")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .padding(.leading, 4)
            } else {
                ForEach(tasks) { task in
                    taskRow(task)
                        .transition(.opacity.combined(with: .offset(x: 0, y: 4)))
                }
            }
        }
        .animation(SeqraMotion.listChange, value: tasks.map(\.id))
    }

    /// 已完成组：默认折叠，标题 "已完成 n ▾"。
    private var completedGroup: some View {
        let tasks = tasksWith(.done)
        return VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            Button {
                withAnimation(SeqraMotion.selection) {
                    showCompleted.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Text("已完成 \(tasks.count)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    LucideIcon(symbol: showCompleted ? "chevron.down" : "chevron.right", size: 10)
                        .foregroundStyle(SeqraTheme.textTertiary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCompleted {
                if tasks.isEmpty {
                    Text("暂无已完成任务")
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textTertiary)
                        .padding(.leading, 4)
                } else {
                    ForEach(tasks) { task in
                        taskRow(task)
                            .transition(.opacity.combined(with: .offset(x: 0, y: 4)))
                    }
                }
            }
        }
        .animation(SeqraMotion.listChange, value: showCompleted)
        .animation(SeqraMotion.listChange, value: tasks.map(\.id))
    }

    private func groupHeader(title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            if title == TaskDisplayStatus.overdue.rawValue {
                Circle()
                    .fill(SeqraTheme.danger)
                    .frame(width: 6, height: 6)
            }
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(title == TaskDisplayStatus.overdue.rawValue ? SeqraTheme.danger : SeqraTheme.textPrimary)
            Text("\(count)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(SeqraTheme.textTertiary)
            Spacer()
        }
    }

    // MARK: - 任务行（共享 TaskRow + 右键菜单）

    private func taskRow(_ task: PlannerTask) -> some View {
        TaskRow(
            task: task,
            chipText: spaceName(for: task),
            chipKey: spaceName(for: task) ?? "default",
            isSelected: appState.selectedTask?.id == task.id,
            onToggle: { toggleCompletion(task) },
            onSelect: {
                withAnimation(SeqraMotion.detail) {
                    appState.selectTask(task)
                }
            },
            contextMenu: { taskContextMenu(task) }
        )
    }

    @ViewBuilder
    private func taskContextMenu(_ task: PlannerTask) -> some View {
        if store.isFocus(task.id) {
            Button("取消今日重点") {
                store.toggleFocus(taskID: task.id)
            }
        } else {
            Button("设为今日重点") {
                store.toggleFocus(taskID: task.id)
            }
        }
        Button("编辑") {
            appState.requestEditTask(task)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 数据

    /// 全部未删除执行任务（过滤子任务）。
    private var visibleTasks: [PlannerTask] {
        store.executionTasks().filter { !$0.isDeleted && appState.taskReviewFilter.includes($0, store: store, today: Date()) }
    }

    /// 组内排序：优先级 高→中→低，同级按截止日期（再按标题稳定排序）。
    private func tasksWith(_ status: TaskDisplayStatus) -> [PlannerTask] {
        visibleTasks
            .filter { $0.displayStatus == status }
            .sorted { lhs, rhs in
                let lp = priorityRank(lhs.priority)
                let rp = priorityRank(rhs.priority)
                if lp != rp { return lp < rp }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
    }

    private func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }

    private func spaceName(for task: PlannerTask) -> String? {
        guard let spaceID = task.spaceID else { return nil }
        return store.spaces.first { $0.id == spaceID }?.name
    }

    /// 勾选完成态：沿用 ContextPanel 同款 updateTask 路径（done ⇄ todo）。
    private func toggleCompletion(_ task: PlannerTask) {
        var updated = task
        updated.status = task.status == .done ? .todo : .done
        withAnimation(SeqraMotion.completion) {
            store.updateTask(updated, actionName: task.status == .done ? "标记任务为未完成" : "完成任务")
        }
    }

    private func focusRequestedGroup(using proxy: ScrollViewProxy) {
        guard let target = appState.taskPageFocus else { return }
        appState.taskPageFocus = nil
        DispatchQueue.main.async {
            withAnimation(SeqraMotion.selection) {
                proxy.scrollTo(target.id, anchor: .top)
            }
        }
    }
}
