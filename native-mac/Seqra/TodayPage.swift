import SwiftUI

/// Seqra 2.0 Today — personal daily workspace（spec §2.3 + v2 第 3/5/11 条）。
///
/// 区块顺序：主标题行（今日重点 🔥 20 bold + 日期/农历副文本）→ 按天日期导航行 →
/// 今日重点卡片 → 今日任务。
/// v2-11：问候头已删除；日期导航按天（appState.todayDate），今日重点按天隔离；
/// v2-5：今日时间线区块已删除；v2-3：今日重点任务不再重复出现在今日任务等其他区块。
struct TodayPage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    /// 已完成折叠区默认折叠。
    @State private var showsCompleted = false
    @State private var datePickerOpen = false
    /// 待确认移入回收站的任务（右键菜单触发）。
    @State private var taskPendingTrash: PlannerTask?
    @StateObject private var taskDrag = TodayReorderSession()
    @State private var focusInheritanceNotice: FocusInheritanceNotice?
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    titleRow
                    dailyContent
                }
                .frame(maxWidth: .infinity)
                // 与共享顶栏使用同一边距，保留现有对齐线。
                .padding(.horizontal, 32)
                .padding(.vertical, SeqraTheme.spacing12)
            }
            .seqraPlainScroll()
            .onChange(of: appState.todayOverdueScrollRequest) { _, _ in
                withAnimation(SeqraMotion.listChange) {
                    if !overdueTasks.isEmpty {
                        scroll.scrollTo("today-overdue", anchor: .top)
                    } else if let task = todayGroups.allOverdue.first {
                        scroll.scrollTo(task.id, anchor: .top)
                    }
                }
            }
        }
        .background(GlassWorkspaceBackground())
        .overlay(alignment: .bottom) {
            if let notice = focusInheritanceNotice {
                focusInheritanceToast(notice)
            }
        }
        .animation(SeqraMotion.selection, value: focusInheritanceNotice)
        .onAppear { store.loadTodayFocus(date: appState.todayDate) }
        .onDisappear { taskDrag.end() }
        .onChange(of: appState.todayDate) { _, _ in
            taskDrag.end()
            focusInheritanceNotice = nil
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

    // MARK: - 1. 主标题行（今日重点 🔥 + 日期副文本）

    /// 页面顶部主标题行只保留今日重点状态；日期信息由下方统一周期导航独占承载。
    private var titleRow: some View {
        HStack(spacing: 16) {
            Text("今日重点").font(.system(size: 14, weight: .medium))
                .foregroundStyle(SeqraTheme.textPrimary)
            Text("\(focusTasks.count) 项").font(.system(size: 12)).foregroundStyle(SeqraTheme.textTertiary)
            Spacer(minLength: 8)
            dayNavigationRow
            Spacer(minLength: 8)
            Button(action: inheritPreviousDayFocus) {
                LucideLabel("继承重点", symbol: "calendar-sync", iconSize: 14)
            }.buttonStyle(QuietActionButtonStyle())
                .help("将前一天未完成的重点任务追加到当前日期")
        }.frame(height: 40)
    }

    /// 日期、重点卡片和今日任务继续使用居中的 860pt 内容网格；仅标题行操作延伸到页面右缘。
    private var dailyContent: some View {
        VStack(alignment: .leading, spacing: 36) {
            focusSection
            todayTasksSection
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 2. 按天日期导航行

    /// 前/后一天按钮固定在日期两侧；中央日期始终居中，点击即可回到今天。
    private var dayNavigationRow: some View {
        HStack(spacing: 12) {
            CycleNavigationButton(systemName: "chevron.left", accessibilityTitle: "前一天", action: appState.goToPreviousDay)
            HStack(spacing: 4) {
                Button { datePickerOpen = true } label: {
                    LucideIcon(symbol: "calendar", size: 14).frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .help("选择日期")
                .accessibilityLabel("选择日期")
                .popover(isPresented: $datePickerOpen) {
                    SeqraCalendarPopover(selection: $appState.todayDate, onDone: { datePickerOpen = false })
                }
                Button(action: appState.goToToday) {
                    Text(dayNavigationText)
                    .font(.system(size: 13, weight: .medium))
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("回到今天")
                .accessibilityLabel("回到今天，当前查看" + dayNavigationText)
            }
            .foregroundStyle(isViewingToday ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .frame(minWidth: 264)
            CycleNavigationButton(systemName: "chevron.right", accessibilityTitle: "后一天", action: appState.goToNextDay)
        }.fixedSize()
    }

    private var isViewingToday: Bool {
        appState.todayDate == appState.realTodayDate
    }

    /// 统一周期导航中的日期信息；当前日用强调色表达，不再重复出现“今天”字样。
    private var dayNavigationText: String {
        let date = appState.todayDate
        return "\(monthDay(date)) · \(weekdayText(date)) · 农历\(lunarText(date))"
    }

    // MARK: - 3. 今日重点（按 appState.todayDate 隔离）

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            if focusTasks.isEmpty {
                EmptyStateView(
                    icon: "flame",
                    text: "这一天还没有重点任务",
                    detail: "可继承前一天，或在任务上右键设为今日重点"
                )
            } else {
                TodayReorderCollection(tasks: focusTasks, group: .focus, columns: 2,
                    itemHeight: GlassFocusCard.height, spacing: 24, session: taskDrag,
                    onCommit: reorderFocus, card: focusCard)
            }
        }
        .animation(SeqraMotion.listChange, value: store.todayFocusTaskIDs)
    }

    private func inheritPreviousDayFocus() {
        let notice: FocusInheritanceNotice
        switch store.inheritPreviousDayFocus(to: appState.todayDate) {
        case let .inherited(count):
            notice = FocusInheritanceNotice(
                message: "已继承前一天的 \(count) 项重点任务",
                kind: .success
            )
        case .nothingToInherit:
            notice = FocusInheritanceNotice(
                message: "前一天没有未完成的重点任务",
                kind: .info
            )
        case .alreadyInherited:
            notice = FocusInheritanceNotice(
                message: "前一天的重点任务已全部继承",
                kind: .info
            )
        case let .failed(message):
            notice = FocusInheritanceNotice(message: message, kind: .error)
        }
        presentFocusInheritanceNotice(notice)
    }

    private func presentFocusInheritanceNotice(_ notice: FocusInheritanceNotice) {
        withAnimation(SeqraMotion.selection) {
            focusInheritanceNotice = notice
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard focusInheritanceNotice?.id == notice.id else { return }
            withAnimation(SeqraMotion.selection) {
                focusInheritanceNotice = nil
            }
        }
    }

    private func focusInheritanceToast(_ notice: FocusInheritanceNotice) -> some View {
        HStack(spacing: 6) {
            LucideIcon(symbol: notice.icon, size: 13)
            Text(notice.message)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(notice.backgroundColor, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .padding(.bottom, SeqraTheme.spacing24)
        .accessibilityElement(children: .combine)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// 今日重点：按 todayFocusTaskIDs 顺序引用原任务（不复制，已随 todayDate 自动刷新）。
    private var focusTasks: [PlannerTask] {
        todayGroups.focus
    }

    private func focusCard(_ task: PlannerTask) -> some View {
        GlassFocusCard(task: task, onSelect: { appState.selectTask(task) }, onToggle: { toggleCompletion(task) },
                       overdueText: TodayTaskGroups.overdueText(for: task, on: appState.todayDate))
            .id(task.id)
            .taskPresentationSource(task.id)
            .contentShape(RoundedRectangle(cornerRadius: 24))
            .onTapGesture {
                withAnimation(SeqraMotion.detail) { appState.selectTask(task) }
            }
            .contextMenu { focusContextMenu(task) }
    }

    private func reorderFocus(_ draggedID: UUID, _ orderedIDs: [UUID]) {
        guard let index = orderedIDs.firstIndex(of: draggedID), orderedIDs.count > 1,
              Set(orderedIDs) == Set(focusTasks.map(\.id)) else { return }
        let target = index == 0 ? orderedIDs[1] : orderedIDs[index - 1]
        store.reorderTodayFocus(date: appState.todayDate, dragging: draggedID,
                                target: target, placingAfterTarget: index != 0)
        if focusTasks.map(\.id) != orderedIDs {
            presentFocusInheritanceNotice(FocusInheritanceNotice(message: "排序未保存，请重试", kind: .error))
        }
    }

    private func reorderRegular(_ draggedID: UUID, _ orderedIDs: [UUID]) {
        let visibleIDs: [UUID]
        switch taskDrag.group {
        case .completed: visibleIDs = completedTodayTasks.map(\.id)
        case .overdue: visibleIDs = overdueTasks.map(\.id)
        default: visibleIDs = activeTodayTasks.map(\.id)
        }
        if !store.saveRegularTodayOrder(date: appState.todayDate, orderedIDs: orderedIDs, visibleIDs: visibleIDs) {
            presentFocusInheritanceNotice(FocusInheritanceNotice(message: "排序未保存，请重试", kind: .error))
        }
    }

    /// 右栏元信息竖排：状态 chip（statusColor 14% 底胶囊）→ 优先级（色点+文字）→ 起止日期
    /// → 子任务 "n/m" + 80×4 短进度条 → 逾期红字；元素按有无数据动态增减，全部右对齐、行距 6。
    private func focusMetaColumn(_ task: PlannerTask, steps: [PlannerTask]) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            TagChip(
                task.status.rawValue,
                background: SeqraTheme.statusColor(task.status).opacity(0.14),
                textColor: SeqraTheme.statusColor(task.status)
            )

            HStack(spacing: 5) {
                Circle()
                    .fill(SeqraTheme.priorityColor(task.priority))
                    .frame(width: 7, height: 7)
                Text(task.priority.rawValue)
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.priorityColor(task.priority))
            }

            Text(focusDateText(task))
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)

            if !steps.isEmpty {
                let done = steps.filter { $0.status == .done }.count
                HStack(spacing: 6) {
                    Text("\(done)/\(steps.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .monospacedDigit()
                    ProgressBar(value: Double(done) / Double(steps.count), height: 4)
                        .frame(width: 80)
                }
            }

            if let overdueText = focusOverdueText(task) {
                Text(overdueText)
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.danger)
            }
        }
    }

    /// 起止日期 "M月d日–M月d日"；单日任务只显示一个日期。
    private func focusDateText(_ task: PlannerTask) -> String {
        if task.start.startOfDay == task.end.startOfDay {
            return monthDay(task.start)
        }
        return "\(monthDay(task.start))–\(monthDay(task.end))"
    }

    /// 以当前查看日期计算逾期，避免历史日期标题与实时今天混用。
    /// 逾期红字：仅在确有逾期时返回 "已逾期 n 天"（诚实 UI，不编造工时）。
    private func focusOverdueText(_ task: PlannerTask) -> String? {
        guard task.status != .done else { return nil }
        let today = appState.todayDate
        let endDay = task.end.startOfDay
        guard endDay < today else { return nil }
        let days = Calendar.planner.dateComponents([.day], from: endDay, to: today).day ?? 0
        return "已逾期 \(max(1, days)) 天"
    }

    @ViewBuilder
    private func focusContextMenu(_ task: PlannerTask) -> some View {
        Button("取消今日重点") {
            withAnimation(SeqraMotion.completion) {
                appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
            }
        }
        Button("编辑") {
            // 编辑由 Context Panel 承担：选中即可。
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 4. 接下来、已逾期与已完成

    private var todayTasksSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            HStack(spacing: 6) {
                Text("接下来")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Text("\(activeTodayTasks.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                Spacer()
                Button { appState.navigate(to: .task) } label: {
                    LucideLabel("查看全部", symbol: "chevron.right", iconSize: 12)
                }.buttonStyle(QuietActionButtonStyle())
            }

            if activeTodayTasks.isEmpty && completedTodayTasks.isEmpty && overdueTasks.isEmpty {
                Text("这一天没有安排任务。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            if !activeTodayTasks.isEmpty {
                TodayReorderCollection(tasks: activeTodayTasks, group: .regular, columns: 1,
                    itemHeight: 44, spacing: SeqraTheme.spacing12, session: taskDrag,
                    onCommit: reorderRegular, card: todayTaskRow)
            }

            if !overdueTasks.isEmpty {
                HStack(spacing: 6) {
                    Text("已逾期")
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(overdueTasks.count)")
                        .font(.system(size: 12))
                }
                .foregroundStyle(SeqraTheme.danger)
                .padding(.top, 16)
                .id("today-overdue")
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("today-overdue-heading")

                TodayReorderCollection(tasks: overdueTasks, group: .overdue, columns: 1,
                    itemHeight: 44, spacing: SeqraTheme.spacing12, session: taskDrag,
                    onCommit: reorderRegular, card: overdueTaskRow)
            }

            if !completedTodayTasks.isEmpty {
                Button {
                    withAnimation(SeqraMotion.listChange) { showsCompleted.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text("已完成 \(completedTodayTasks.count)")
                            .font(.system(size: 12))
                            .foregroundStyle(SeqraTheme.textSecondary)
                        LucideIcon(symbol: showsCompleted ? "chevron.up" : "chevron.down", size: 10)
                            .foregroundStyle(SeqraTheme.textTertiary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-completed-toggle")

                if showsCompleted {
                    TodayReorderCollection(tasks: completedTodayTasks, group: .completed, columns: 1,
                        itemHeight: 44, spacing: SeqraTheme.spacing12, session: taskDrag,
                        onCommit: reorderRegular, card: todayTaskRow)
                }
            }
        }
        .animation(SeqraMotion.listChange, value: activeTodayTasks.map(\.id))
        .animation(SeqraMotion.listChange, value: overdueTasks.map(\.id))
        .animation(SeqraMotion.listChange, value: completedTodayTasks.map(\.id))
    }

    private var todayGroups: TodayTaskGroups {
        store.todayTaskGroups(date: appState.todayDate)
    }

    private var activeTodayTasks: [PlannerTask] {
        todayGroups.active
    }

    private var overdueTasks: [PlannerTask] {
        todayGroups.overdue
    }

    private var completedTodayTasks: [PlannerTask] {
        todayGroups.completed
    }

    private func todayTaskRow(_ task: PlannerTask) -> some View {
        taskRow(task, overdueText: nil)
    }

    private func overdueTaskRow(_ task: PlannerTask) -> some View {
        taskRow(task, overdueText: TodayTaskGroups.overdueText(for: task, on: appState.todayDate))
    }

    private func taskRow(_ task: PlannerTask, overdueText: String?) -> some View {
        TaskRow(
            task: task,
            chipText: spaceName(for: task),
            chipKey: spaceName(for: task) ?? "default",
            dateSubtitle: overdueText,
            isSelected: appState.selectedTask?.id == task.id,
            onToggle: { toggleCompletion(task) },
            onSelect: {
                withAnimation(SeqraMotion.detail) {
                    appState.selectTask(task)
                }
            },
            contextMenu: { todayTaskContextMenu(task) }
        )
    }

    @ViewBuilder
    private func todayTaskContextMenu(_ task: PlannerTask) -> some View {
        // 完成的逾期任务可能仍保留原有重点安排。
        Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
            appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
        }
        Button("编辑") {
            appState.selectTask(task)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 共享辅助

    private func spaceName(for task: PlannerTask) -> String? {
        guard let spaceID = task.spaceID else { return nil }
        return store.spaces.first { $0.id == spaceID }?.name
    }

    /// 勾选完成态：沿用 ContextPanel 同款 updateTask 路径（done ⇄ todo）。
    private func toggleCompletion(_ task: PlannerTask) {
        var updated = task
        updated.status = task.status == .done ? .todo : .done
        withAnimation(SeqraMotion.completion) {
            if store.updateTask(updated), updated.status == .done,
               TodayTaskGroups.overdueText(for: task, on: Date()) != nil,
               isViewingToday {
                showsCompleted = true
            }
        }
    }

    private func monthDay(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    private func weekdayText(_ date: Date) -> String {
        let weekday = Calendar.planner.component(.weekday, from: date)
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[max(0, min(6, weekday - 1))]
    }

    // MARK: - 农历

    private static let lunarMonthNames = [
        "正月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "冬月", "腊月"
    ]

    private static let lunarDayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    /// 农历 "{X月X日}"：用 Chinese calendar 计算，闰月加"闰"前缀；异常时返回空串。
    private func lunarText(_ date: Date) -> String {
        let calendar = Calendar(identifier: .chinese)
        let components = calendar.dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day,
              (1...12).contains(month), (1...30).contains(day) else { return "" }
        let leap = components.isLeapMonth == true ? "闰" : ""
        return "\(leap)\(Self.lunarMonthNames[month - 1])\(Self.lunarDayNames[day - 1])"
    }
}

@MainActor
private struct FocusInheritanceNotice: Identifiable, Equatable {
    enum Kind: Equatable {
        case success
        case info
        case error
    }

    let id = UUID()
    let message: String
    let kind: Kind

    var icon: String {
        switch kind {
        case .success: return "circle-check"
        case .info: return "calendar"
        case .error: return "circle-x"
        }
    }

    var backgroundColor: Color {
        kind == .error ? SeqraTheme.danger : SeqraTheme.accent
    }
}
