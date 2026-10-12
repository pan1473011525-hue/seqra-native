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

    var body: some View {
        let snapshot = TaskPageSnapshot(executionTasks: store.executionTasks(), allTasks: store.tasks,
                                        filter: appState.taskReviewFilter, today: Date())
        ScrollViewReader { proxy in
            ScrollView {
                HStack {
                    SeqraSegmentedControl(Array(TaskReviewFilter.allCases), selection: $appState.taskReviewFilter, title: \.rawValue, itemWidth: 96)
                    Spacer()
                }.padding(.horizontal, 32).padding(.vertical, 20)


                if snapshot.isEmpty {
                    EmptyStateView(
                        icon: "checklist",
                        text: appState.taskReviewFilter == .all ? "还没有任务" : "没有符合条件的任务",
                        detail: appState.taskReviewFilter == .all ? "点击右上角「＋ 新建任务」开始规划" : "可以切换筛选查看其他任务"
                    )
                } else {
                    VStack(alignment: .leading, spacing: 32) {
                        ForEach(snapshot.openGroupOrder, id: \.self) { status in
                            statusGroup(status, tasks: snapshot.groups[status, default: []])
                                .id(status.id)
                        }
                        completedGroup(tasks: snapshot.groups[.done, default: []])
                            .id(TaskDisplayStatus.done.id)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 32)
                    .padding(.vertical, SeqraTheme.spacing20)
                }
            }
            .background(GlassWorkspaceBackground())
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

    private func statusGroup(_ status: TaskDisplayStatus, tasks: [PlannerTask]) -> some View {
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
    private func completedGroup(tasks: [PlannerTask]) -> some View {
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
                appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
            }
        } else {
            Button("设为今日重点") {
                appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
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


/// One data derivation per Task page body. Child activity/progress is aggregated
/// once, so stale/ready filters never scan the entire store for each parent.
@MainActor
struct TaskPageSnapshot {
    let groups: [TaskDisplayStatus: [PlannerTask]]

    var isEmpty: Bool { groups.isEmpty }
    var openGroupOrder: [TaskDisplayStatus] {
        let workflow: [TaskDisplayStatus] = [.todo, .planning, .active]
        return groups[.overdue, default: []].isEmpty ? workflow + [.overdue] : [.overdue] + workflow
    }

    init(executionTasks: [PlannerTask], allTasks: [PlannerTask], filter: TaskReviewFilter, today: Date) {
        let day = today.startOfDay
        let cutoff = Calendar.planner.date(byAdding: .day, value: -14, to: day) ?? today
        var children: [UUID: (latest: Date, total: Int, completed: Int)] = [:]
        if filter == .stale || filter == .ready {
            for task in allTasks where !task.isDeleted {
                guard let parentID = task.parentTaskID else { continue }
                let old = children[parentID]
                children[parentID] = (max(old?.latest ?? task.updatedAt, task.updatedAt),
                                      (old?.total ?? 0) + 1, (old?.completed ?? 0) + (task.status == .done ? 1 : 0))
            }
        }
        var result: [TaskDisplayStatus: [PlannerTask]] = [:]
        for task in executionTasks where !task.isDeleted {
            let child = children[task.id]
            let include: Bool
            switch filter {
            case .all: include = true
            case .planning: include = task.status == .todo
            case .stale:
                include = task.status != .done && task.status != .todo
                    && max(task.updatedAt, child?.latest ?? task.updatedAt) < cutoff
            case .ready:
                include = task.status != .done && (child?.total ?? 0) > 0 && child?.completed == child?.total
            }
            guard include else { continue }
            let status: TaskDisplayStatus
            if task.status != .done && task.end.startOfDay < day { status = .overdue }
            else {
                switch task.status {
                case .todo: status = .todo
                case .planning: status = .planning
                case .active: status = .active
                case .done: status = .done
                }
            }
            result[status, default: []].append(task)
        }
        for key in Array(result.keys) {
            result[key]?.sort { lhs, rhs in
                let lp = Self.priorityRank(lhs.priority)
                let rp = Self.priorityRank(rhs.priority)
                if lp != rp { return lp < rp }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
        groups = result
    }

    private static func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }
}
