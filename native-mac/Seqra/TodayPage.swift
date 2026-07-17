import SwiftUI

/// Seqra 2.0 Today — personal daily workspace（spec §2.3 复刻）。
///
/// 区块顺序：问候头 → 日期范围行 → 今日重点 → 今日任务 → 今日时间线 → 本周推进。
/// 今日重点引用 store.todayFocusTaskIDs（不复制，任务删除自动消失）；
/// 日期范围行联动 AppState.cycleAnchorDate（强制 week 模式）；
/// 所有统计过滤子任务（executionTasks / tasks(in:) 已滤）。
struct TodayPage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    /// 已完成折叠区默认折叠。
    @State private var showsCompleted = false
    /// 待确认移入回收站的任务（右键菜单触发）。
    @State private var taskPendingTrash: PlannerTask?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
                greetingHeader
                dateRangeRow
                focusSection
                todayTasksSection
                timelineSection
                weeklySection
            }
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, SeqraTheme.spacing24)
            .padding(.vertical, SeqraTheme.spacing20)
        }
        .background(SeqraTheme.appBackground)
        .onAppear { store.loadTodayFocus() }
        .alert(
            "移到回收站？",
            isPresented: Binding(
                get: { taskPendingTrash != nil },
                set: { if !$0 { taskPendingTrash = nil } }
            ),
            presenting: taskPendingTrash
        ) { task in
            Button("移到回收站", role: .destructive) {
                store.moveToTrash(task)
            }
            Button("取消", role: .cancel) {}
        } message: { task in
            Text("「\(task.title)」将移入回收站，15 天后自动彻底删除。")
        }
    }

    // MARK: - 1. 问候头

    private var greetingHeader: some View {
        let now = Date()
        return VStack(alignment: .leading, spacing: SeqraTheme.spacing4) {
            Text("你好，\(userName) 👋")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(SeqraTheme.textPrimary)
            Text("\(monthDay(now)) · \(weekdayText(now)) · 农历\(lunarText(now))")
                .font(.system(size: 12))
                .foregroundStyle(SeqraTheme.textSecondary)
        }
    }

    private var userName: String {
        let owner = AppSettings.defaultTaskOwner.trimmingCharacters(in: .whitespacesAndNewlines)
        return owner.isEmpty ? "朋友" : owner
    }

    // MARK: - 2. 日期范围行

    private var dateRangeRow: some View {
        HStack(spacing: SeqraTheme.spacing12) {
            weekNavButton(systemName: "chevron.left") { shiftWeek(-1) }
            weekNavButton(systemName: "chevron.right") { shiftWeek(1) }

            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                Text(weekDerived.displayText)
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
            }

            Spacer()

            if !isCurrentWeek {
                Button("回到今天") { backToToday() }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SeqraTheme.accent)
                    .buttonStyle(.plain)
            }
        }
    }

    /// 日期范围行锚定周：强制 week 模式派生（与 AppState 周期单一源联动）。
    private var weekDerived: DerivedCycle {
        CycleDerivation.derive(mode: .week, anchor: appState.cycleAnchorDate)
    }

    private var isCurrentWeek: Bool {
        weekDerived.range.contains(Date().startOfDay)
    }

    private func weekNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textSecondary)
                .frame(width: 26, height: 26)
                .overlay(
                    Circle().strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func shiftWeek(_ direction: Int) {
        appState.cycleMode = .week
        appState.cycleAnchorDate = CycleDerivation.shiftedAnchor(
            mode: .week, anchor: appState.cycleAnchorDate, direction: direction
        )
    }

    private func backToToday() {
        appState.cycleMode = .week
        appState.goToCurrentCycle()
    }

    // MARK: - 3. 今日重点

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            HStack {
                Text("今日重点 🔥")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                if focusTasks.contains(where: { $0.status == .active }) {
                    Text("进行中")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SeqraTheme.success, in: Capsule())
                }
            }

            if focusTasks.isEmpty {
                EmptyStateView(
                    icon: "flame",
                    text: "还没有今日重点",
                    detail: "在任意任务上右键 → 设为今日重点"
                )
            } else {
                if let hero = focusTasks.first {
                    heroCard(hero)
                }
                ForEach(Array(focusTasks.dropFirst())) { task in
                    focusNormalRow(task)
                }
            }
        }
    }

    /// 今日重点：按 todayFocusTaskIDs 顺序引用原任务（不复制）。
    private var focusTasks: [PlannerTask] {
        let alive = store.executionTasks().filter { !$0.isDeleted }
        return store.todayFocusTaskIDs.compactMap { id in alive.first { $0.id == id } }
    }

    /// Hero 卡：第一张重点任务。
    private func heroCard(_ task: PlannerTask) -> some View {
        let steps = store.steps(for: task)
        let isDone = task.status == .done
        let isSelected = appState.selectedTask?.id == task.id

        return HStack(alignment: .center, spacing: SeqraTheme.spacing16) {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
                HStack(spacing: 10) {
                    TaskCheckbox(isDone: isDone, onToggle: { toggleCompletion(task) }, size: 20)
                    Text(task.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isDone ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                        .strikethrough(isDone)
                        .lineLimit(2)
                    if let spaceName = spaceName(for: task) {
                        TagChip(spaceName, key: spaceName)
                    }
                }

                if let description = heroDescription(task, steps: steps) {
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .lineLimit(2)
                }

                ProgressBar(
                    value: heroProgress(task, steps: steps),
                    tint: isDone ? SeqraTheme.success : SeqraTheme.accent
                )

                if let alertLine = heroAlertLine(task) {
                    Text(alertLine)
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.danger)
                }
            }

            Spacer(minLength: SeqraTheme.spacing8)

            heroThumbnail
        }
        .padding(SeqraTheme.spacing16)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(isSelected ? SeqraTheme.accent : SeqraTheme.cardBorder, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .onTapGesture { appState.selectTask(task) }
        .contextMenu { focusContextMenu(task) }
    }

    /// Hero 描述：优先任务备注（最多两行）；无备注时显示子任务进度文案。
    private func heroDescription(_ task: PlannerTask, steps: [PlannerTask]) -> String? {
        let note = task.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { return note }
        if !steps.isEmpty {
            let done = steps.filter { $0.status == .done }.count
            return "子任务 \(done)/\(steps.count) · 剩余 \(steps.count - done) 项"
        }
        return nil
    }

    /// Hero 进度：子任务完成率；无子任务则按状态 0/100。
    private func heroProgress(_ task: PlannerTask, steps: [PlannerTask]) -> Double {
        if steps.isEmpty { return task.status == .done ? 1 : 0 }
        let done = steps.filter { $0.status == .done }.count
        return Double(done) / Double(steps.count)
    }

    /// Hero 诚实辅助行：仅在确有逾期 / 今日截止时显示（11 danger），不编造工时。
    private func heroAlertLine(_ task: PlannerTask) -> String? {
        guard task.status != .done else { return nil }
        let today = Date().startOfDay
        let endDay = task.end.startOfDay
        if endDay < today {
            let days = Calendar.planner.dateComponents([.day], from: endDay, to: today).day ?? 0
            return "已逾期 \(max(1, days)) 天"
        }
        if endDay == today { return "今天截止" }
        return nil
    }

    /// Hero 渐变缩略图：96×96，heroGradient 底 + 白色线框抽象窗口（圆角矩形边框 + 顶部三点 + 两条横线）。
    private var heroThumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .fill(SeqraTheme.heroGradient)

            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in
                            Circle()
                                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
                                .frame(width: 4, height: 4)
                        }
                        Spacer()
                    }
                    Spacer()
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 34, height: 2)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.65))
                        .frame(width: 22, height: 2)
                        .padding(.top, 5)
                }
                .padding(7)
            }
            .frame(width: 60, height: 46)
        }
        .frame(width: 96, height: 96)
    }

    /// 其余重点任务普通卡：checkbox + 标题 + chip + 右侧时间 + 优先级点（复用 TaskRow）。
    private func focusNormalRow(_ task: PlannerTask) -> some View {
        let hasTime = task.start != task.start.startOfDay
        return TaskRow(
            task: task,
            chipText: spaceName(for: task),
            chipKey: spaceName(for: task) ?? "default",
            dateText: hasTime ? timeText(task.start) : nil,
            isSelected: appState.selectedTask?.id == task.id,
            onToggle: { toggleCompletion(task) },
            onSelect: { appState.selectTask(task) },
            contextMenu: { focusContextMenu(task) }
        )
    }

    @ViewBuilder
    private func focusContextMenu(_ task: PlannerTask) -> some View {
        Button("取消今日重点") {
            store.toggleFocus(taskID: task.id)
        }
        Button("编辑") {
            // 编辑由 Context Panel 承担：选中即可。
            appState.selectTask(task)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 4. 今日任务

    private var todayTasksSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            HStack(spacing: 6) {
                Text("今日任务")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Text("\(activeTodayTasks.count + completedTodayTasks.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                Spacer()
            }

            if activeTodayTasks.isEmpty && completedTodayTasks.isEmpty {
                Text("今天没有安排任务。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            } else {
                ForEach(activeTodayTasks) { task in
                    todayTaskRow(task)
                }

                if !completedTodayTasks.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { showsCompleted.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text("已完成 \(completedTodayTasks.count)")
                                .font(.system(size: 12))
                                .foregroundStyle(SeqraTheme.textSecondary)
                            Image(systemName: showsCompleted ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(SeqraTheme.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    if showsCompleted {
                        ForEach(completedTodayTasks) { task in
                            todayTaskRow(task)
                        }
                    }
                }
            }
        }
    }

    /// 今日任务 = 起止日期覆盖今天的执行任务（未删除），按优先级 高→中→低。
    private var todayTasks: [PlannerTask] {
        let today = Date().startOfDay
        return store.executionTasks()
            .filter { !$0.isDeleted && $0.start.startOfDay <= today && $0.end.startOfDay >= today }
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
            onSelect: { appState.selectTask(task) },
            contextMenu: { todayTaskContextMenu(task) }
        )
    }

    @ViewBuilder
    private func todayTaskContextMenu(_ task: PlannerTask) -> some View {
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
            appState.selectTask(task)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 5. 今日时间线

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            Text("今日时间线")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            if timelineTasks.isEmpty {
                Text("今天还没有安排带具体时间的任务。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(timelineTasks.enumerated()), id: \.element.id) { index, task in
                        timelineRow(task)
                        if index < timelineTasks.count - 1 {
                            Rectangle()
                                .fill(SeqraTheme.divider)
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    /// 时间线 = 今日任务中带开始时间（start 非当日零点）的执行任务，按时间排序。
    private var timelineTasks: [PlannerTask] {
        todayTasks
            .filter { $0.start != $0.start.startOfDay }
            .sorted { $0.start < $1.start }
    }

    private func timelineRow(_ task: PlannerTask) -> some View {
        HStack(spacing: 10) {
            Text(timeText(task.start))
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textTertiary)
                .monospacedDigit()
                .frame(width: 38, alignment: .leading)

            Circle()
                .fill(timelineDotColor(task))
                .frame(width: 8, height: 8)

            Text(task.title)
                .font(.system(size: 12))
                .foregroundStyle(task.status == .done ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                .strikethrough(task.status == .done)
                .lineLimit(1)

            if let spaceName = spaceName(for: task) {
                TagChip(spaceName, key: spaceName)
            }

            Spacer(minLength: 8)

            if let duration = durationText(task) {
                Text(duration)
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .monospacedDigit()
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 10))
                .foregroundStyle(SeqraTheme.textTertiary)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onTapGesture { appState.selectTask(task) }
    }

    /// 时间线圆点色：Space 自定义色 > Space 名色板 > 优先级色。
    private func timelineDotColor(_ task: PlannerTask) -> Color {
        if let spaceID = task.spaceID,
           let space = store.spaces.first(where: { $0.id == spaceID }) {
            if let hex = space.color, let color = Color(hexString: hex) {
                return color
            }
            return SeqraTheme.tagPalette(for: space.name).text
        }
        return SeqraTheme.priorityColor(task.priority)
    }

    /// 时长：起止都有时间且 end > start 时显示，否则 nil。
    private func durationText(_ task: PlannerTask) -> String? {
        let hasStartTime = task.start != task.start.startOfDay
        let hasEndTime = task.end != task.end.startOfDay
        guard hasStartTime, hasEndTime, task.end > task.start else { return nil }
        let minutes = Int(task.end.timeIntervalSince(task.start) / 60)
        if minutes >= 60 {
            let hours = Double(minutes) / 60
            return hours.truncatingRemainder(dividingBy: 1) == 0
                ? "\(Int(hours)) 小时"
                : String(format: "%.1f 小时", hours)
        }
        return minutes > 0 ? "\(minutes) 分钟" : nil
    }

    // MARK: - 6. 本周推进

    private var weeklySection: some View {
        let comparison = store.cycleStats(mode: .week, anchor: appState.cycleAnchorDate)
        let current = comparison.current
        let previous = comparison.previous
        let rate = current.total > 0 ? Double(current.done) / Double(current.total) : 0
        let bars = normalizedWeekBars

        return VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            Text("本周推进")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            HStack(spacing: SeqraTheme.spacing12) {
                // 卡 1：本周完成率 + 较上周趋势 + 近 7 天完成柱图（紫）。
                TodayStatCard(
                    label: "本周完成率",
                    value: current.total > 0 ? "\(Int(rate * 100))" : "—",
                    unit: current.total > 0 ? "%" : nil,
                    trendText: weekRateTrend(current: current, previous: previous).text,
                    trendColor: weekRateTrend(current: current, previous: previous).color,
                    bars: bars,
                    barColor: SeqraTheme.accent
                )

                // 卡 2：完成任务 n/m + 剩余（橙柱图）。
                TodayStatCard(
                    label: "完成任务",
                    value: "\(current.done)",
                    unit: "/ \(current.total) · 剩 \(max(0, current.total - current.done))",
                    bars: bars,
                    barColor: SeqraTheme.warning
                )

                // 卡 3：今日完成（绿柱图）。诚实口径：无"专注时长"数据，以完成数代替。
                TodayStatCard(
                    label: "今日完成",
                    value: "\(todayDoneCount)",
                    unit: "个",
                    bars: bars,
                    barColor: SeqraTheme.success
                )

                // 卡 4：连续完成天数（算得出时）；否则本周逾期。
                if focusStreak > 0 {
                    TodayStatCard(
                        label: "连续专注",
                        value: "\(focusStreak)",
                        unit: "天",
                        trendText: "继续保持 🔥",
                        trendColor: SeqraTheme.accent
                    )
                } else {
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
        let today = Date().startOfDay
        return store.executionTasks()
            .filter { !$0.isDeleted && $0.status == .done && $0.updatedAt.startOfDay == today }
            .count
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
        store.updateTask(updated)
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

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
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

// MARK: - 今日统计卡（StatCard 扩展形态：trend 与迷你柱图可同时呈现）

/// 本周推进专用统计卡：布局与 StatCard 一致（label 11 / 大数字 26 bold / 趋势 / 柱图），
/// 但允许 trend 与 miniBars 同时显示（StatCard 二者互斥，不能满足 §2.3-5 卡 1 的口径）。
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

            if let trendText {
                Text(trendText)
                    .font(.system(size: 11))
                    .foregroundStyle(trendColor)
            }

            if let bars, !bars.isEmpty {
                TodayMiniBars(bars: bars, color: barColor)
            } else if trendText == nil {
                Text(" ")
                    .font(.system(size: 11))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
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
