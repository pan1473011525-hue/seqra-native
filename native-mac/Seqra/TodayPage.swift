import AppKit
import SwiftUI
import UniformTypeIdentifiers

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
    /// 待确认移入回收站的任务（右键菜单触发）。
    @State private var taskPendingTrash: PlannerTask?
    /// 保留给历史统计明细的状态承载；今日页不再渲染本周推进模块。
    @State private var selectedWeeklyMetric: TodayWeeklyMetric?
    /// 今日重点拖动中的任务与当前插入位置。
    @State private var draggingFocusTaskID: UUID?
    @State private var focusDropTarget: FocusDropTarget?
    @State private var focusInheritanceNotice: FocusInheritanceNotice?
    @Namespace private var focusDropIndicatorNamespace
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
                titleRow
                dailyContent
            }
            .frame(maxWidth: .infinity)
            // 与共享顶栏使用同一 20pt 右边距，使“继承重点”和“新建任务”共用右侧对齐线。
            .padding(.horizontal, SeqraTheme.spacing20)
            .padding(.vertical, SeqraTheme.spacing12)
        }
        .seqraPlainScroll()
        .background(SeqraTheme.appBackground)
        .overlay(alignment: .bottom) {
            if let notice = focusInheritanceNotice {
                focusInheritanceToast(notice)
            }
        }
        .animation(SeqraMotion.selection, value: focusInheritanceNotice)
        .onAppear { store.loadTodayFocus(date: appState.todayDate) }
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
        ZStack(alignment: .trailing) {
            HStack(alignment: .center, spacing: SeqraTheme.spacing12) {
                Text("今日重点 🔥")
                    .font(SeqraTheme.editorialFont(size: 21, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)

                if focusTasks.contains(where: { $0.status == .active }) {
                    Text("进行中")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SeqraTheme.success, in: Capsule())
                }
            }
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)

            Button(action: inheritPreviousDayFocus) {
                LucideLabel("继承重点", symbol: "calendar-sync", iconSize: 12)
            }
            .buttonStyle(QuietActionButtonStyle())
            .help("将前一天未完成的重点任务追加到当前日期")
            .accessibilityLabel("继承前一天的重点任务")
        }
    }

    /// 日期、重点卡片和今日任务继续使用居中的 860pt 内容网格；仅标题行操作延伸到页面右缘。
    private var dailyContent: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
            dayNavigationRow
            focusSection
            todayTasksSection
        }
        .frame(maxWidth: 860, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 2. 按天日期导航行

    /// 前/后一天按钮固定在日期两侧；中央日期始终居中，点击即可回到今天。
    private var dayNavigationRow: some View {
        PeriodNavigationControl(
            title: dayNavigationText,
            isCurrent: isViewingToday,
            previous: appState.goToPreviousDay,
            next: appState.goToNextDay,
            returnToCurrent: appState.goToToday,
            returnHelp: "回到今天"
        )
    }

    private var isViewingToday: Bool {
        appState.todayDate == Date().startOfDay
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
                // v5：取消头卡特权，所有重点任务同一规格大卡，纵向排列（卡间距 12）。
                ForEach(focusTasks) { task in
                    focusCard(task)
                }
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
        let alive = store.executionTasks().filter { !$0.isDeleted }
        return store.todayFocusTaskIDs.compactMap { id in alive.first { $0.id == id } }
    }

    /// 今日重点卡固定为 108pt 高，避免内容长度改变列表节奏；超出部分从末尾折叠。
    private func focusCard(_ task: PlannerTask) -> some View {
        let steps = store.steps(for: task)
        let isDone = task.status == .done
        let isSelected = appState.selectedTask?.id == task.id
        let isDragging = draggingFocusTaskID == task.id
        let isLifted = isDragging
        let isDropBefore = focusDropTarget == FocusDropTarget(taskID: task.id, placement: .before)
        let isDropAfter = focusDropTarget == FocusDropTarget(taskID: task.id, placement: .after)
        let note = task.note.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(alignment: .top, spacing: SeqraTheme.spacing16) {
            // 左栏（flex）：checkbox + 标题 + Space chip + 备注
            VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
                HStack(alignment: .top, spacing: 10) {
                    TaskCheckbox(isDone: isDone, onToggle: { toggleCompletion(task) }, size: 22, priority: task.priority)
                        .padding(.top, 1)
                    Text(task.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isDone ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                        .strikethrough(isDone)
                        .lineLimit(1)
                    if let spaceName = spaceName(for: task) {
                        TagChip(spaceName, key: spaceName)
                    }
                    Spacer(minLength: 0)
                }

                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: 12))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            // 右栏：元信息竖排（固定宽 150，右对齐，与左栏顶对齐）
            focusMetaColumn(task, steps: steps)
                .frame(width: 150, alignment: .trailing)
        }
        .padding(.horizontal, SeqraTheme.spacing16)
        .padding(.vertical, 10)
        .frame(height: 108, alignment: .top)
        .taskCardColorSurface(task, cornerRadius: SeqraTheme.radiusCard, isSelected: isSelected)
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(isSelected ? SeqraTheme.accent : SeqraTheme.cardBorder, lineWidth: 1)
        )
        // 卡片本体与系统拖拽预览共用圆角裁剪，避免拖动时退化为直角矩形。
        .clipShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        // 放置标记位于卡片右侧，尖角对准卡片上/下边界，避免与半透明拖动卡片重叠。
        .overlay(alignment: .topTrailing) {
            if isDropBefore || isDropAfter {
                focusDropTriangle(isBefore: isDropBefore)
                    .offset(x: 14, y: isDropBefore ? -9 : 99)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
            }
        }
        .scaleEffect(isLifted ? 1.012 : 1)
        .opacity(isLifted ? 0.72 : 1)
        .shadow(
            color: isLifted ? SeqraTheme.accent.opacity(0.22) : .clear,
            radius: isLifted ? 5 : 0,
            y: isLifted ? 2 : 0
        )
        .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .animation(SeqraMotion.listChange, value: isLifted)
        .animation(SeqraMotion.hover, value: focusDropTarget)
        .onDrag {
            draggingFocusTaskID = task.id
            focusDropTarget = nil
            return NSItemProvider(object: task.id.uuidString as NSString)
        } preview: {
            focusDragPreview(task)
        }
        .onDrop(
            of: [.text],
            delegate: FocusReorderDropDelegate(
                targetTaskID: task.id,
                draggingTaskID: $draggingFocusTaskID,
                dropTarget: $focusDropTarget,
                onReorder: { draggedTaskID, targetTaskID, placingAfterTarget in
                    withAnimation(SeqraMotion.listChange) {
                        store.reorderTodayFocus(
                            date: appState.todayDate,
                            dragging: draggedTaskID,
                            target: targetTaskID,
                            placingAfterTarget: placingAfterTarget
                        )
                    }
                }
            )
        )
        .onTapGesture {
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        }
        .contextMenu { focusContextMenu(task) }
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

    /// 逾期红字：仅在确有逾期时返回 "已逾期 n 天"（诚实 UI，不编造工时）。
    private func focusOverdueText(_ task: PlannerTask) -> String? {
        guard task.status != .done else { return nil }
        let today = Date().startOfDay
        let endDay = task.end.startOfDay
        guard endDay < today else { return nil }
        let days = Calendar.planner.dateComponents([.day], from: endDay, to: today).day ?? 0
        return "已逾期 \(max(1, days)) 天"
    }

    @ViewBuilder
    private func focusContextMenu(_ task: PlannerTask) -> some View {
        Button("取消今日重点") {
            withAnimation(SeqraMotion.completion) {
                store.toggleFocus(taskID: task.id, date: appState.todayDate)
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

    // MARK: - 4. 今日任务（与查看日重叠，排除今日重点）

    private var todayTasksSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            HStack(spacing: 6) {
                Text(isViewingToday ? "今日任务" : "当日任务")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Text("\(activeTodayTasks.count + completedTodayTasks.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                Spacer()
            }

            if activeTodayTasks.isEmpty && completedTodayTasks.isEmpty {
                Text("这一天没有安排任务。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            } else {
                ForEach(activeTodayTasks) { task in
                    todayTaskRow(task)
                        .transition(.opacity.combined(with: .offset(x: 0, y: 4)))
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

                    if showsCompleted {
                        ForEach(completedTodayTasks) { task in
                            todayTaskRow(task)
                                .transition(.opacity.combined(with: .offset(x: 0, y: 4)))
                        }
                    }
                }
            }
        }
        .animation(SeqraMotion.listChange, value: activeTodayTasks.map(\.id))
        .animation(SeqraMotion.listChange, value: completedTodayTasks.map(\.id))
    }

    /// 今日任务 = 起止日期覆盖查看日（appState.todayDate）的执行任务（未删除），
    /// 按优先级 高→中→低；v2-3 去重：排除已是今日重点的任务。
    private var todayTasks: [PlannerTask] {
        let day = appState.todayDate
        let focusIDs = Set(store.todayFocusTaskIDs)
        return store.executionTasks()
            .filter {
                !$0.isDeleted
                    && !focusIDs.contains($0.id)
                    && $0.start.startOfDay <= day
                    && $0.end.startOfDay >= day
            }
            .sorted { priorityRank($0.priority) < priorityRank($1.priority) }
    }

    private var activeTodayTasks: [PlannerTask] {
        todayTasks.filter { $0.status != .done }
    }

    private var completedTodayTasks: [PlannerTask] {
        todayTasks.filter { $0.status == .done }
    }

    private func todayTaskRow(_ task: PlannerTask) -> some View {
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
            contextMenu: { todayTaskContextMenu(task) }
        )
    }

    @ViewBuilder
    private func todayTaskContextMenu(_ task: PlannerTask) -> some View {
        // 今日任务列表已排除重点任务（v2-3），此处只会是"设为今日重点"。
        Button("设为今日重点") {
            store.toggleFocus(taskID: task.id, date: appState.todayDate)
        }
        Button("编辑") {
            appState.selectTask(task)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 5. 本周推进（仍按周派生，数据源不变）

    private var weeklySection: some View {
        let comparison = store.cycleStats(mode: .week, anchor: appState.cycleAnchorDate)
        let current = comparison.current
        let previous = comparison.previous
        let rate = current.total > 0 ? Double(current.done) / Double(current.total) : 0
        let bars = normalizedWeekBars
        let weeklyTasks = store.tasks(in: weekDerived.interval)
        let todayDoneTasks = completedTasks(on: Date().startOfDay)

        return VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            Text("本周推进")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            HStack(spacing: SeqraTheme.spacing12) {
                // 卡 1：本周完成率 + 较上周趋势 + 近 7 天完成柱图（紫）。
                weeklyMetricCard(.weeklyProgress, tasks: weeklyTasks) {
                    TodayStatCard(
                        label: "本周完成率",
                        value: current.total > 0 ? "\(Int(rate * 100))" : "—",
                        unit: current.total > 0 ? "%" : nil,
                        trendText: weekRateTrend(current: current, previous: previous).text,
                        trendColor: weekRateTrend(current: current, previous: previous).color,
                        bars: bars,
                        barColor: SeqraTheme.accent
                    )
                }

                // 卡 2：完成任务 n/m + 剩余（橙柱图）。
                weeklyMetricCard(.weeklyDone, tasks: weeklyTasks.filter { $0.status == .done }) {
                    TodayStatCard(
                        label: "完成任务",
                        value: "\(current.done)",
                        unit: "/ \(current.total) · 剩 \(max(0, current.total - current.done))",
                        bars: bars,
                        barColor: SeqraTheme.warning
                    )
                }

                // 卡 3：今日完成（绿柱图）。诚实口径：无"专注时长"数据，以完成数代替。
                weeklyMetricCard(.todayDone, tasks: todayDoneTasks) {
                    TodayStatCard(
                        label: "今日完成",
                        value: "\(todayDoneCount)",
                        unit: "个",
                        bars: bars,
                        barColor: SeqraTheme.success
                    )
                }

                // 卡 4：连续完成天数（算得出时）；否则本周逾期。
                if focusStreak > 0 {
                    weeklyMetricCard(.focusStreak, tasks: focusStreakTasks) {
                        TodayStatCard(
                            label: "连续专注",
                            value: "\(focusStreak)",
                            unit: "天",
                            trendText: "继续保持 🔥",
                            trendColor: SeqraTheme.accent
                        )
                    }
                } else {
                    weeklyMetricCard(.weeklyOverdue, tasks: weeklyTasks.filter(isOverdue)) {
                        TodayStatCard(
                            label: "本周逾期",
                            value: "\(current.overdue)",
                            unit: "个",
                            trendText: current.overdue > 0 ? "需要尽快处理" : "暂无逾期",
                            trendColor: current.overdue > 0 ? SeqraTheme.danger : SeqraTheme.textTertiary
                        )
                    }
                }
            }
        }
    }

    /// 保持指标卡原有视觉与数据口径不变，只在点击时展开同款任务明细。
    private func weeklyMetricCard<Content: View>(
        _ metric: TodayWeeklyMetric,
        tasks: [PlannerTask],
        @ViewBuilder content: () -> Content
    ) -> some View {
        Button { selectedWeeklyMetric = metric } label: {
            content()
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .help("查看\(metric.title)对应任务")
        // 明细层固定贴在卡片上方，避免第二张卡因系统自动锚定而向窗口外侧展开。
        .background(
            AboveTaskMetricPopover(
                isPresented: weeklyMetricPopoverBinding(metric),
                title: metric.title,
                color: metric.color,
                tasks: tasks.sorted { $0.end < $1.end },
                spaces: store.spaces
            )
        )
    }

    private func weeklyMetricPopoverBinding(_ metric: TodayWeeklyMetric) -> Binding<Bool> {
        Binding(
            get: { selectedWeeklyMetric == metric },
            set: { if !$0 { selectedWeeklyMetric = nil } }
        )
    }

    /// 本周推进锚定周：强制 week 模式派生（与 AppState 周期单一源联动）。
    private var weekDerived: DerivedCycle {
        CycleDerivation.derive(mode: .week, anchor: appState.cycleAnchorDate)
    }

    /// 较上周完成率趋势：升绿降红；上周无数据时如实标注。
    private func weekRateTrend(
        current: (total: Int, done: Int, overdue: Int),
        previous: (total: Int, done: Int, overdue: Int)
    ) -> (text: String, color: Color) {
        guard previous.total > 0, current.total > 0 else {
            return ("上周暂无可比数据", SeqraTheme.textTertiary)
        }
        let delta = Int((Double(current.done) / Double(current.total)
                         - Double(previous.done) / Double(previous.total)) * 100)
        if delta > 0 { return ("较上周 +\(delta)%", SeqraTheme.success) }
        if delta < 0 { return ("较上周 \(delta)%", SeqraTheme.danger) }
        return ("与上周持平", SeqraTheme.textTertiary)
    }

    /// 近 7 天（当前锚定周周一至周日）每日完成任务数，按完成时间（done 任务的 updatedAt）归集。
    private var weekDailyDoneCounts: [Int] {
        let start = weekDerived.interval.start
        let doneTasks = store.executionTasks().filter { !$0.isDeleted && $0.status == .done }
        return (0..<7).map { offset in
            guard let day = Calendar.planner.date(byAdding: .day, value: offset, to: start) else { return 0 }
            return doneTasks.filter { $0.updatedAt.startOfDay == day }.count
        }
    }

    /// 柱高归一化；全零时返回全 0（组件钳制最小高度，显示平底线）。
    private var normalizedWeekBars: [Double] {
        let counts = weekDailyDoneCounts
        let maxCount = counts.max() ?? 0
        guard maxCount > 0 else { return counts.map { _ in 0 } }
        return counts.map { Double($0) / Double(maxCount) }
    }

    /// 今日完成数：done 任务的完成时间（updatedAt）落在今天。
    private var todayDoneCount: Int {
        completedTasks(on: Date().startOfDay).count
    }

    private func completedTasks(on day: Date) -> [PlannerTask] {
        store.executionTasks()
            .filter { !$0.isDeleted && $0.status == .done && $0.updatedAt.startOfDay == day.startOfDay }
    }

    private func isOverdue(_ task: PlannerTask) -> Bool {
        task.status != .done && task.end.startOfDay < Date().startOfDay
    }

    /// 连续专注卡展示组成当前连续天数的已完成任务，和卡片数字的统计口径一致。
    private var focusStreakTasks: [PlannerTask] {
        guard focusStreak > 0 else { return [] }
        let completed = store.executionTasks().filter { !$0.isDeleted && $0.status == .done }
        var end = Date().startOfDay
        if !completed.contains(where: { $0.updatedAt.startOfDay == end }) {
            end = Calendar.planner.date(byAdding: .day, value: -1, to: end) ?? end
        }
        let start = Calendar.planner.date(byAdding: .day, value: -(focusStreak - 1), to: end) ?? end
        return completed.filter { task in
            let completedDay = task.updatedAt.startOfDay
            return completedDay >= start && completedDay <= end
        }
    }

    /// 连续完成天数：从昨天（或今天）起向前连续有完成记录的天数；无记录返回 0。
    private var focusStreak: Int {
        let days = Set(
            store.executionTasks()
                .filter { !$0.isDeleted && $0.status == .done }
                .map { $0.updatedAt.startOfDay }
        )
        guard !days.isEmpty else { return 0 }
        var cursor = Date().startOfDay
        if !days.contains(cursor) {
            guard let yesterday = Calendar.planner.date(byAdding: .day, value: -1, to: cursor),
                  days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while days.contains(cursor) {
            streak += 1
            guard let previous = Calendar.planner.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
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
            store.updateTask(updated)
        }
    }

    /// 右侧主题色放置标记：左尖角就是最终插入位置。
    private func focusDropTriangle(isBefore: Bool) -> some View {
        LeftPointingTriangle()
            .fill(SeqraTheme.accent)
            .frame(width: 14, height: 18)
            .shadow(color: SeqraTheme.accent.opacity(0.35), radius: 2, x: 1)
            .matchedGeometryEffect(
                id: "today-focus-drop-indicator",
                in: focusDropIndicatorNamespace,
                properties: .frame,
                anchor: .leading
            )
    }

    /// 系统拖拽预览使用与卡片相同的圆角表面，避免 macOS 默认按矩形快照展示。
    private func focusDragPreview(_ task: PlannerTask) -> some View {
        HStack(spacing: 10) {
            TaskCheckbox(isDone: task.status == .done, onToggle: {}, size: 22, priority: task.priority)
            Text(task.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(task.status == .done ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
            TagChip(
                task.status.rawValue,
                background: SeqraTheme.statusColor(task.status).opacity(0.14),
                textColor: SeqraTheme.statusColor(task.status)
            )
        }
        .padding(SeqraTheme.spacing16)
        .frame(width: 620, height: 108, alignment: .leading)
        .taskCardColorSurface(task, cornerRadius: SeqraTheme.radiusCard)
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(SeqraTheme.accent.opacity(0.62), lineWidth: 1.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
    }

    private func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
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

private struct FocusDropTarget: Equatable {
    enum Placement: Equatable { case before, after }

    let taskID: UUID
    let placement: Placement
}

private struct LeftPointingTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 今日重点卡片之间的局部拖拽代理。上半区插入前、下半区插入后，
/// 让用户可以稳定地把任务放到任意相邻位置。
private struct FocusReorderDropDelegate: DropDelegate {
    let targetTaskID: UUID
    @Binding var draggingTaskID: UUID?
    @Binding var dropTarget: FocusDropTarget?
    let onReorder: (UUID, UUID, Bool) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        draggingTaskID != nil || !info.itemProviders(for: [.text]).isEmpty
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let draggingTaskID, draggingTaskID != targetTaskID else { return nil }
        // 今日重点卡固定为 108pt 高；上半区 = 插入前，下半区 = 插入后。
        let placement: FocusDropTarget.Placement = info.location.y >= 54 ? .after : .before
        dropTarget = FocusDropTarget(taskID: targetTaskID, placement: placement)
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        let placement = dropTarget?.taskID == targetTaskID
            ? dropTarget?.placement ?? .after
            : (info.location.y >= 54 ? .after : .before)

        if let draggingTaskID, draggingTaskID != targetTaskID {
            onReorder(draggingTaskID, targetTaskID, placement == .after)
        } else if let provider = info.itemProviders(for: [.text]).first {
            provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                let raw: String?
                if let data = item as? Data {
                    raw = String(data: data, encoding: .utf8)
                } else if let value = item as? NSString {
                    raw = value as String
                } else {
                    raw = item as? String
                }
                guard let raw, let draggedID = UUID(uuidString: raw), draggedID != targetTaskID else { return }
                DispatchQueue.main.async {
                    onReorder(draggedID, targetTaskID, placement == .after)
                }
            }
        }

        draggingTaskID = nil
        dropTarget = nil
        return true
    }

    func dropExited(info: DropInfo) {
        if dropTarget?.taskID == targetTaskID {
            dropTarget = nil
        }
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

// MARK: - 今日统计卡（StatCard 扩展形态：trend 与迷你柱图可同时呈现）

/// 今日页“本周推进”卡片对应的任务明细类型。
/// 卡片本身的文案和聚合数据保持原样，此类型只决定弹层标题与强调色。
@MainActor
private enum TodayWeeklyMetric: Hashable {
    case weeklyProgress, weeklyDone, todayDone, focusStreak, weeklyOverdue

    var title: String {
        switch self {
        case .weeklyProgress: return "本周任务明细"
        case .weeklyDone: return "本周完成任务"
        case .todayDone: return "今日完成任务"
        case .focusStreak: return "连续专注任务"
        case .weeklyOverdue: return "本周逾期任务"
        }
    }

    var color: Color {
        switch self {
        case .weeklyProgress, .focusStreak: return SeqraTheme.accent
        case .weeklyDone, .todayDone: return SeqraTheme.success
        case .weeklyOverdue: return SeqraTheme.danger
        }
    }
}

/// 统计卡明细使用 AppKit 明确指定 `.maxY` 作为停靠边，始终从卡片上方展开。
/// SwiftUI 的系统 popover 在滚动容器内会偶发自动翻转到下方，导致卡片靠近窗口底部时越界。
private struct AboveTaskMetricPopover: NSViewRepresentable {
    @Binding var isPresented: Bool
    let title: String
    let color: Color
    let tasks: [PlannerTask]
    let spaces: [ProjectRecord]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.update(
            hostView: view,
            isPresented: isPresented,
            title: title,
            color: color,
            tasks: tasks,
            spaces: spaces,
            dismiss: { isPresented = false }
        )
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(
            hostView: nsView,
            isPresented: isPresented,
            title: title,
            color: color,
            tasks: tasks,
            spaces: spaces,
            dismiss: { isPresented = false }
        )
    }

    @MainActor
    final class Coordinator: NSObject, NSPopoverDelegate {
        private let popover = NSPopover()
        private var dismiss: (() -> Void)?

        override init() {
            super.init()
            popover.behavior = .transient
            popover.animates = true
            popover.delegate = self
        }

        func update(
            hostView: NSView,
            isPresented: Bool,
            title: String,
            color: Color,
            tasks: [PlannerTask],
            spaces: [ProjectRecord],
            dismiss: @escaping () -> Void
        ) {
            self.dismiss = dismiss
            popover.contentViewController = NSHostingController(
                rootView: TaskMetricPopover(title: title, color: color, tasks: tasks, spaces: spaces)
            )

            guard isPresented else {
                if popover.isShown { popover.performClose(nil) }
                return
            }

            // 视图初次加入窗口前没有有效坐标；下一轮 RunLoop 重试即可稳定向上定位。
            guard hostView.window != nil else {
                DispatchQueue.main.async { [weak self, weak hostView] in
                    guard let self, let hostView else { return }
                    self.update(
                        hostView: hostView,
                        isPresented: isPresented,
                        title: title,
                        color: color,
                        tasks: tasks,
                        spaces: spaces,
                        dismiss: dismiss
                    )
                }
                return
            }

            guard !popover.isShown else { return }
            // `.maxY` 为控件的上缘，popover 因此只能从卡片上方出现。
            popover.show(relativeTo: hostView.bounds, of: hostView, preferredEdge: .maxY)
        }

        func popoverDidClose(_ notification: Notification) {
            dismiss?()
        }
    }
}

/// 本周推进专用统计卡：布局与 StatCard 一致（label 11 / 大数字 26 bold / 趋势 / 柱图），
/// 但允许 trend 与 miniBars 同时显示（StatCard 二者互斥，不能满足 §2.3-5 卡 1 的口径）。
/// v3：四卡等宽（maxWidth .infinity）等高（110）；label 顶对齐、大数字固定位、
/// 趋势小字（左）与迷你柱图（右）收进固定 22 高的底部行底对齐，卡片尺寸不再随内容漂移。
private struct TodayStatCard: View {
    let label: String
    let value: String
    var unit: String? = nil
    var trendText: String? = nil
    var trendColor: Color = SeqraTheme.textTertiary
    var bars: [Double]? = nil
    var barColor: Color = SeqraTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
                .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .monospacedDigit()
                if let unit {
                    Text(unit)
                        .font(.system(size: 12))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }

            Spacer(minLength: 0)

            // 底部行（固定 22 高）：趋势小字居左、迷你柱图居右，底对齐；
            // 两者皆无时为空白占位，保持四卡节奏一致。
            HStack(alignment: .bottom, spacing: 6) {
                if let trendText {
                    Text(trendText)
                        .font(.system(size: 11))
                        .foregroundStyle(trendColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                if let bars, !bars.isEmpty {
                    TodayMiniBars(bars: bars, color: barColor)
                }
            }
            .frame(height: 22, alignment: .bottom)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 110)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
        )
    }
}

/// 迷你柱图（与 StatCard 内嵌版同规格：柱宽 8 / radius 2 / pastel 0.55 / 全零平底线）。
private struct TodayMiniBars: View {
    let bars: [Double]
    let color: Color

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                let clamped = max(0.04, min(1, bar))
                RoundedRectangle(cornerRadius: 2)
                    .fill(color.opacity(0.55))
                    .frame(width: 8, height: 20 * clamped + 2)
            }
        }
        .frame(height: 22, alignment: .bottom)
    }
}
