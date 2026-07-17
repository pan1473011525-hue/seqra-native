import SwiftUI

/// Seqra 2.0 Cycle 页（spec §2.4，参考图 3）。
///
/// 顶部控制区固定（视图切换 + 范围导航 + 4 张统计卡），下方 ScrollView
/// 按 cycleMode 渲染 周视图 / 月视图 / 季度视图；周视图底部附待处理表。
/// 数据统一走 AppState 派生周期（cycleMode + cycleAnchorDate）+ PlannerStore
/// 的 tasks(in:) / cycleStats(mode:anchor:)（已过滤已删任务与子任务）。
struct CyclePage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    private var derived: DerivedCycle { appState.currentDerivedCycle }
    private var calendar: Calendar { Calendar.planner }
    private var today: Date { Date().startOfDay }

    /// 当前范围内的执行任务（未删除、非子任务）。
    private var rangeTasks: [PlannerTask] {
        store.tasks(in: derived.interval)
    }

    var body: some View {
        VStack(spacing: 0) {
            controlArea

            ScrollView {
                Group {
                    switch appState.cycleMode {
                    case .week:
                        weekView
                    case .month:
                        monthView
                    case .quarter:
                        quarterView
                    }
                }
                .padding(.horizontal, SeqraTheme.spacing24)
                .padding(.bottom, SeqraTheme.spacing24)
            }
        }
        .background(SeqraTheme.appBackground)
    }

    // MARK: - 顶部控制区

    private var controlArea: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            modeSwitcher
            rangeNavigation
            statCards
        }
        .padding(.horizontal, SeqraTheme.spacing24)
        .padding(.top, SeqraTheme.spacing20)
        .padding(.bottom, SeqraTheme.spacing16)
    }

    /// §2.4-1 视图切换 segmented：选中 = accentSoft 底 + accentDeep 文字胶囊。
    private var modeSwitcher: some View {
        HStack {
            HStack(spacing: 2) {
                ForEach(CycleMode.allCases) { mode in
                    let selected = appState.cycleMode == mode
                    Button {
                        appState.cycleMode = mode
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(selected ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                selected ? SeqraTheme.accentSoft : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))

            Spacer()
        }
    }

    /// §2.4-2 范围导航行：`<` `>` + 📅 范围文本 + 回到本期按钮。
    private var rangeNavigation: some View {
        HStack(spacing: SeqraTheme.spacing8) {
            navButton(systemName: "chevron.left", action: appState.goToPreviousCycle)
            navButton(systemName: "chevron.right", action: appState.goToNextCycle)

            HStack(spacing: 6) {
                Text("📅")
                    .font(.system(size: 13))
                Text(derived.displayText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
            }

            Spacer()

            if !isCurrentPeriod {
                Button(appState.cycleMode.currentPeriodTitle) {
                    appState.goToCurrentCycle()
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func navButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textSecondary)
                .frame(width: 26, height: 26)
                .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                .overlay(
                    RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                        .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        }
        .buttonStyle(.plain)
    }

    private var isCurrentPeriod: Bool {
        today >= derived.interval.start && today <= derived.interval.end
    }

    // MARK: - §2.4-3 统计卡

    private var statCards: some View {
        let stats = store.cycleStats(mode: appState.cycleMode, anchor: appState.cycleAnchorDate)
        let current = stats.current
        let previous = stats.previous
        let rate = current.total > 0 ? Double(current.done) / Double(current.total) : 0
        let prevRate = previous.total > 0 ? Double(previous.done) / Double(previous.total) : 0
        let rateDiff = Int(((rate - prevRate) * 100).rounded())
        let remaining = max(current.total - current.done, 0)

        return HStack(spacing: SeqraTheme.spacing12) {
            CycleStatCard(
                label: "本期目标进度",
                value: "\(Int((rate * 100).rounded()))",
                unit: "%",
                trend: ("较上期 \(rateDiff >= 0 ? "+" : "")\(rateDiff)%",
                        rateDiff > 0 ? SeqraTheme.success : rateDiff < 0 ? SeqraTheme.danger : SeqraTheme.textTertiary),
                bars: dailySeries { day in dailyDoneCount(on: day) },
                barColor: SeqraTheme.accent
            )
            CycleStatCard(
                label: "完成任务",
                value: "\(current.done)/\(current.total)",
                trend: ("剩余 \(remaining) 个", SeqraTheme.textTertiary),
                bars: dailySeries { day in dailyDoneCount(on: day) },
                barColor: SeqraTheme.warning
            )
            CycleStatCard(
                label: "本期任务总数",
                value: "\(current.total)",
                unit: "个",
                bars: dailySeries { day in dailyTaskCount(on: day) },
                barColor: SeqraTheme.info
            )
            CycleStatCard(
                label: "逾期",
                value: "\(current.overdue)",
                unit: "个",
                valueColor: current.overdue > 0 ? SeqraTheme.danger : SeqraTheme.textTertiary
            )
        }
    }

    /// 范围内逐日数据 → 归一化柱图序列（超过 14 天聚合为桶，最多 14 根）。
    private func dailySeries(_ valueForDay: (Date) -> Int) -> [Double] {
        let days = rangeDays()
        guard !days.isEmpty else { return [] }
        let bucketSize = max(1, Int(ceil(Double(days.count) / 14.0)))
        var buckets: [Int] = []
        var index = 0
        while index < days.count {
            var sum = 0
            for day in days[index..<min(index + bucketSize, days.count)] {
                sum += valueForDay(day)
            }
            buckets.append(sum)
            index += bucketSize
        }
        let peak = buckets.max() ?? 0
        guard peak > 0 else { return buckets.map { _ in 0 } }
        return buckets.map { Double($0) / Double(peak) }
    }

    /// 当前范围内的逐日序列（startOfDay）。
    private func rangeDays() -> [Date] {
        var days: [Date] = []
        var day = derived.interval.start.startOfDay
        let end = derived.interval.end.startOfDay
        while day <= end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }

    /// 某日到期且已完成的任务数（无 completedAt 字段，以截止日近似完成日）。
    private func dailyDoneCount(on day: Date) -> Int {
        rangeTasks.filter { $0.status == .done && $0.end.startOfDay == day }.count
    }

    /// 某日进行覆盖的任务数（start ≤ day ≤ end）。
    private func dailyTaskCount(on day: Date) -> Int {
        rangeTasks.filter { $0.start.startOfDay <= day && $0.end.startOfDay >= day }.count
    }

    // MARK: - §2.4-4 周视图

    private var weekView: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
            GeometryReader { geo in
                let columnWidth = max((geo.size.width - 6 * 10) / 7, 0)
                HStack(alignment: .top, spacing: 10) {
                    ForEach(0..<7, id: \.self) { offset in
                        let day = calendar.date(byAdding: .day, value: offset, to: derived.interval.start) ?? derived.interval.start
                        weekDayColumn(day: day)
                            .frame(width: columnWidth, alignment: .topLeading)
                    }
                }
            }
            .frame(minHeight: 380)

            pendingTable
        }
    }

    private func weekDayColumn(day: Date) -> some View {
        let isToday = day.startOfDay == today
        let dayTasks = tasks(on: day)

        return VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            // 列头：周X / M/d / n 个任务；今日高亮。
            VStack(alignment: .leading, spacing: 2) {
                Text(weekdayTitle(day))
                    .font(.system(size: 11))
                    .foregroundStyle(isToday ? SeqraTheme.accent : SeqraTheme.textSecondary)
                Text("\(calendar.component(.month, from: day))/\(calendar.component(.day, from: day))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isToday ? SeqraTheme.accent : SeqraTheme.textPrimary)
                Text("\(dayTasks.count) 个任务")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .padding(SeqraTheme.spacing8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isToday ? SeqraTheme.accentSoft : Color.clear,
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )

            // 列体：按分类（Space 名 / 未分类）分组。
            ForEach(groupedByCategory(dayTasks), id: \.name) { group in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        TagChip(group.name, key: group.name == "未分类" ? "default" : group.name)
                        Text("\(group.tasks.count)")
                            .font(.system(size: 10))
                            .foregroundStyle(SeqraTheme.textTertiary)
                    }
                    ForEach(group.tasks) { task in
                        weekTaskRow(task)
                    }
                }
            }

            if dayTasks.isEmpty {
                Text("暂无任务")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .padding(.horizontal, 6)
            }

            // 列底：+ 添加任务（开始日期 = 该日）。
            Button {
                addTask(on: day)
            } label: {
                Text("+ 添加任务")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
    }

    /// 周列任务行：checkbox + 标题（完成态灰删除线，一行截断）；点击选中；右键菜单。
    private func weekTaskRow(_ task: PlannerTask) -> some View {
        let isDone = task.status == .done
        return Button {
            appState.selectTask(task)
        } label: {
            HStack(spacing: 6) {
                TaskCheckbox(isDone: isDone, onToggle: {
                    store.cycleToggleDone(task)
                }, size: 14)
                Text(task.title)
                    .font(.system(size: 12))
                    .foregroundStyle(isDone ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                    .strikethrough(isDone)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                appState.selectedTask?.id == task.id ? SeqraTheme.accentSoft : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { taskContextMenu(task) }
    }

    @ViewBuilder
    private func taskContextMenu(_ task: PlannerTask) -> some View {
        Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
            store.toggleFocus(taskID: task.id)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            store.moveToTrash(task)
        }
    }

    /// 某日覆盖的执行任务：未完成在前，同级按 order/start。
    private func tasks(on day: Date) -> [PlannerTask] {
        rangeTasks
            .filter { $0.start.startOfDay <= day && $0.end.startOfDay >= day }
            .sorted { lhs, rhs in
                let lhsDone = lhs.status == .done
                let rhsDone = rhs.status == .done
                if lhsDone != rhsDone { return !lhsDone }
                if lhs.order != rhs.order { return lhs.order < rhs.order }
                return lhs.start < rhs.start
            }
    }

    /// 按分类（Space 名 / 未分类）分组，未分类排最后。
    private func groupedByCategory(_ tasks: [PlannerTask]) -> [(name: String, tasks: [PlannerTask])] {
        var groups: [String: [PlannerTask]] = [:]
        for task in tasks {
            groups[store.cycleSpaceName(for: task) ?? "未分类", default: []].append(task)
        }
        return groups
            .map { (name: $0.key, tasks: $0.value) }
            .sorted { lhs, rhs in
                if lhs.name == "未分类" { return false }
                if rhs.name == "未分类" { return true }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    // MARK: - §2.4-5 月视图

    private var monthView: some View {
        let monthStart = derived.interval.start
        let monthEnd = derived.interval.end
        let leadingDelta = (calendar.component(.weekday, from: monthStart) + 5) % 7
        let gridStart = calendar.date(byAdding: .day, value: -leadingDelta, to: monthStart) ?? monthStart
        let trailingDelta = 6 - (calendar.component(.weekday, from: monthEnd) + 5) % 7
        let totalCells = leadingDelta + ((calendar.dateComponents([.day], from: monthStart, to: monthEnd).day ?? 0) + 1) + trailingDelta
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)

        return VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            // 表头：周一 ~ 周日。
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(0..<7, id: \.self) { index in
                    Text(weekdayTitle(at: index))
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(0..<max(totalCells, 0), id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: offset, to: gridStart) ?? gridStart
                    monthCell(day: day, inMonth: day >= monthStart && day <= monthEnd)
                }
            }
        }
    }

    private func monthCell(day: Date, inMonth: Bool) -> some View {
        let dayStart = day.startOfDay
        let isToday = dayStart == today
        let dayTasks = tasks(on: dayStart)
        let overflow = max(dayTasks.count - 3, 0)

        return VStack(alignment: .leading, spacing: 3) {
            // 日期号：今天 = accent 底白字圆；非本月 tertiary。
            if isToday {
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(SeqraTheme.accent, in: Circle())
            } else {
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 11))
                    .foregroundStyle(inMonth ? SeqraTheme.textPrimary : SeqraTheme.textTertiary)
                    .frame(width: 20, height: 20)
            }

            // 最多 3 条任务点（优先级色点 + 截断标题）。
            ForEach(Array(dayTasks.prefix(3))) { task in
                HStack(spacing: 4) {
                    Circle()
                        .fill(SeqraTheme.priorityColor(task.priority))
                        .frame(width: 4, height: 4)
                    Text(task.title)
                        .font(.system(size: 10))
                        .foregroundStyle(task.status == .done ? SeqraTheme.textTertiary : SeqraTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            if overflow > 0 {
                Text("+\(overflow)")
                    .font(.system(size: 9))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .onTapGesture {
            if let first = dayTasks.first {
                appState.selectTask(first)
            }
        }
    }

    // MARK: - §2.4-6 季度视图

    private var quarterView: some View {
        HStack(alignment: .top, spacing: SeqraTheme.spacing12) {
            ForEach(0..<3, id: \.self) { offset in
                let monthStart = calendar.date(byAdding: .month, value: offset, to: derived.interval.start) ?? derived.interval.start
                quarterMonthColumn(monthStart: monthStart)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    private func quarterMonthColumn(monthStart: Date) -> some View {
        let monthEnd = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: monthStart) ?? monthStart
        let monthTasks = rangeTasks.filter { $0.start.startOfDay <= monthEnd && $0.end.startOfDay >= monthStart }
        let weeks = weeksInMonth(monthStart: monthStart, monthEnd: monthEnd)

        return VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            // 列头：M月 + n 个任务。
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(calendar.component(.month, from: monthStart))月")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Text("\(monthTasks.count) 个任务")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }

            if monthTasks.isEmpty {
                Text("暂无任务")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
            } else {
                ForEach(weeks, id: \.start) { week in
                    let weekTasks = monthTasks
                        .filter { $0.start.startOfDay <= week.end && $0.end.startOfDay >= week.start }
                        .sorted { lhs, rhs in
                            if lhs.start != rhs.start { return lhs.start < rhs.start }
                            return lhs.order < rhs.order
                        }
                    if !weekTasks.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            // 组头：第N周 M/d–M/d。
                            Text("第\(calendar.component(.weekOfYear, from: week.start))周 \(monthDayShort(week.start))–\(monthDayShort(week.end))")
                                .font(.system(size: 11))
                                .foregroundStyle(SeqraTheme.textSecondary)

                            ForEach(weekTasks) { task in
                                quarterTaskRow(task)
                            }
                        }
                    }
                }
            }
        }
        .padding(SeqraTheme.spacing12)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
        )
    }

    /// 月内按自然周（周一起）切分。
    private func weeksInMonth(monthStart: Date, monthEnd: Date) -> [(start: Date, end: Date)] {
        let leadingDelta = (calendar.component(.weekday, from: monthStart) + 5) % 7
        var weekStart = calendar.date(byAdding: .day, value: -leadingDelta, to: monthStart) ?? monthStart
        var weeks: [(start: Date, end: Date)] = []
        while weekStart <= monthEnd {
            let weekEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
            weeks.append((weekStart, weekEnd))
            guard let next = calendar.date(byAdding: .day, value: 7, to: weekStart) else { break }
            weekStart = next
        }
        return weeks
    }

    /// 季度任务行：M/d 前缀 + checkbox + 标题截断，点击选中。
    private func quarterTaskRow(_ task: PlannerTask) -> some View {
        let isDone = task.status == .done
        return Button {
            appState.selectTask(task)
        } label: {
            HStack(spacing: 6) {
                Text(monthDayShort(task.start))
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .monospacedDigit()
                TaskCheckbox(isDone: isDone, onToggle: {
                    store.cycleToggleDone(task)
                }, size: 14)
                Text(task.title)
                    .font(.system(size: 12))
                    .foregroundStyle(isDone ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                    .strikethrough(isDone)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                appState.selectedTask?.id == task.id ? SeqraTheme.accentSoft : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { taskContextMenu(task) }
    }

    // MARK: - §2.4-7 底部待处理表（仅周视图）

    private var pendingTasks: [PlannerTask] {
        rangeTasks
            .filter { $0.status != .done }
            .sorted { lhs, rhs in
                let lhsRank = priorityRank(lhs.priority)
                let rhsRank = priorityRank(rhs.priority)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                return lhs.end < rhs.end
            }
    }

    private var pendingTable: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            SectionLabel("本周待处理任务 (\(pendingTasks.count))")

            if pendingTasks.isEmpty {
                EmptyStateView(icon: "checklist", text: "本周暂无待处理任务")
            } else {
                // 表头行。
                HStack(spacing: 10) {
                    Text("任务")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("优先级")
                        .frame(width: 70, alignment: .leading)
                    Text("截止时间")
                        .frame(width: 80, alignment: .leading)
                    Text("所属")
                        .frame(width: 100, alignment: .leading)
                    Color.clear
                        .frame(width: 12)
                }
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textTertiary)
                .padding(.horizontal, 12)

                ForEach(pendingTasks) { task in
                    pendingRow(task)
                }
            }
        }
    }

    private func pendingRow(_ task: PlannerTask) -> some View {
        let category = store.cycleSpaceName(for: task) ?? "未分类"
        let overdue = task.end.startOfDay < today

        return Button {
            appState.selectTask(task)
        } label: {
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    TaskCheckbox(isDone: false, onToggle: {
                        store.cycleToggleDone(task)
                    }, size: 14)
                    Text(task.title)
                        .font(.system(size: 12))
                        .foregroundStyle(SeqraTheme.textPrimary)
                        .lineLimit(1)
                    TagChip(category, key: category == "未分类" ? "default" : category)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    Circle()
                        .fill(SeqraTheme.priorityColor(task.priority))
                        .frame(width: 6, height: 6)
                    Text(task.priority.rawValue)
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textSecondary)
                }
                .frame(width: 70, alignment: .leading)

                Text(monthDayText(task.end))
                    .font(.system(size: 11))
                    .foregroundStyle(overdue ? SeqraTheme.danger : SeqraTheme.textTertiary)
                    .monospacedDigit()
                    .frame(width: 80, alignment: .leading)

                Text(store.cycleSpaceName(for: task) ?? "未分类")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .lineLimit(1)
                    .frame(width: 100, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .frame(width: 12)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background(
                appState.selectedTask?.id == task.id ? SeqraTheme.accentSoft : SeqraTheme.cardBackground,
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .strokeBorder(
                        appState.selectedTask?.id == task.id ? Color.clear : SeqraTheme.cardBorder,
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        }
        .buttonStyle(.plain)
        .contextMenu { taskContextMenu(task) }
    }

    // MARK: - 操作

    /// 列底 "+ 添加任务"：标题默认"新任务"，开始/截止日期 = 该日，创建后选中。
    private func addTask(on day: Date) {
        let task = PlannerTask(
            id: UUID(),
            title: "新任务",
            owner: "我",
            start: day.startOfDay,
            end: day.startOfDay,
            order: (store.tasks.map(\.order).max() ?? 0) + 10,
            priority: .medium,
            status: .todo,
            noteColor: .paper,
            note: "",
            deletedAt: nil
        )
        store.addTask(task)
        appState.selectTask(task)
    }

    // MARK: - 文案 / 格式化

    private func weekdayTitle(_ date: Date) -> String {
        weekdayTitle(at: (calendar.component(.weekday, from: date) + 5) % 7)
    }

    /// index 0 = 周一 … 6 = 周日。
    private func weekdayTitle(at index: Int) -> String {
        ["周一", "周二", "周三", "周四", "周五", "周六", "周日"][max(0, min(6, index))]
    }

    /// "M/d"。
    private func monthDayShort(_ date: Date) -> String {
        "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
    }

    /// "M月d日"。
    private func monthDayText(_ date: Date) -> String {
        "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    private func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }
}

// MARK: - Cycle 页本地组件

/// 统计卡（Cycle 页专用）：与共享 StatCard 视觉一致（白卡 12 圆角 + 1px 描边、
/// label 11 secondary、大数字 26 bold、底部趋势/迷你柱图区），额外支持
/// 数值着色（逾期红）与"趋势小字 + 柱图"同显——共享 StatCard 二者只能取其一。
private struct CycleStatCard: View {
    let label: String
    let value: String
    var unit: String? = nil
    var valueColor: Color = SeqraTheme.textPrimary
    var trend: (text: String, color: Color)? = nil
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
                    .foregroundStyle(valueColor)
                    .monospacedDigit()
                if let unit {
                    Text(unit)
                        .font(.system(size: 12))
                        .foregroundStyle(SeqraTheme.textSecondary)
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                if let trend {
                    Text(trend.text)
                        .font(.system(size: 11))
                        .foregroundStyle(trend.color)
                }
                Spacer(minLength: 0)
                if let bars, !bars.isEmpty {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                            let clamped = max(0.04, min(1, bar))
                            RoundedRectangle(cornerRadius: 2)
                                .fill(barColor.opacity(0.55))
                                .frame(width: 8, height: 20 * clamped + 2)
                        }
                    }
                }
            }
            .frame(height: 22, alignment: .bottom)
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

// MARK: - Cycle 页专用 Store 辅助（带 cycle 前缀，避免与并行工程师的扩展冲突）

extension PlannerStore {
    /// Cycle 页专用：任务的 Space 名（无归属或 Space 已删时返回 nil）。
    func cycleSpaceName(for task: PlannerTask) -> String? {
        guard let spaceID = task.spaceID else { return nil }
        return spaces.first(where: { $0.id == spaceID && $0.deletedAt == nil })?.name
    }

    /// Cycle 页专用：checkbox 完成态切换（done ↔ todo）。
    func cycleToggleDone(_ task: PlannerTask) {
        var updated = task
        updated.status = task.status == .done ? .todo : .done
        updateTask(updated)
    }
}
