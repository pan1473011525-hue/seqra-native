import SwiftUI

/// Seqra 2.0 Cycle 页（v2 修订第 1 条：统一甘特式时间轴）。
///
/// 顶部控制区固定（视图切换 + 范围导航 + 4 张统计卡），中段为甘特视图：
/// 左侧固定任务列 + 右侧按可用宽度均分的时间轴（周=7 天逐日列 /
/// 月=含 1 日的周起 4–6 个周格 / 季度=13 周列）。任务与派生周期范围有任意时间重叠即展示（store.tasks(in:)
/// 已是重叠语义），bar 从 max(start, 范围起) 画到 min(end, 范围尾) 按格子取整。
/// 数据统一走 AppState 派生周期（cycleMode + cycleAnchorDate）+ PlannerStore
/// 的 tasks(in:) / cycleStats(mode:anchor:)（已过滤已删任务与子任务）。
struct CyclePage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    @State private var trashTarget: PlannerTask?
    @State private var statusFilter: GanttStatusFilter = .all

    /// 甘特任务状态筛选（全部 / 未完成 / 已完成）。
    private enum GanttStatusFilter: String, CaseIterable, Identifiable {
        case all, unfinished, done
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "全部"
            case .unfinished: return "未完成"
            case .done: return "已完成"
            }
        }
        func includes(_ task: PlannerTask) -> Bool {
            switch self {
            case .all: return true
            case .unfinished: return task.status != .done
            case .done: return task.status == .done
            }
        }
    }

    private var derived: DerivedCycle { appState.currentDerivedCycle }
    private var calendar: Calendar { Calendar.planner }
    private var today: Date { Date().startOfDay }

    /// 当前范围内的执行任务（未删除、非子任务、与范围任意重叠）。
    private var rangeTasks: [PlannerTask] {
        store.tasks(in: derived.interval)
    }

    var body: some View {
        VStack(spacing: 0) {
            controlArea

            ScrollView {
                ganttSection
                    .padding(.horizontal, SeqraTheme.spacing24)
                    .padding(.bottom, SeqraTheme.spacing24)
            }
            .seqraPlainScroll()
        }
        .background(SeqraTheme.appBackground)
        .confirmationDialog(
            "移到回收站",
            isPresented: trashConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("移到回收站", role: .destructive) {
                if let task = trashTarget {
                    store.moveToTrash(task)
                }
                trashTarget = nil
            }
            Button("取消", role: .cancel) {
                trashTarget = nil
            }
        } message: {
            Text("「\(trashTarget?.title ?? "")」将移入回收站。")
        }
    }

    private var trashConfirmPresented: Binding<Bool> {
        Binding(
            get: { trashTarget != nil },
            set: { if !$0 { trashTarget = nil } }
        )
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

            // 状态筛选：全部 / 未完成 / 已完成（同一 segmented 语言）。
            HStack(spacing: 2) {
                ForEach(GanttStatusFilter.allCases) { filter in
                    let selected = statusFilter == filter
                    Button {
                        statusFilter = filter
                    } label: {
                        Text(filter.title)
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

    // MARK: - 甘特视图（v2 第 1 条）

    /// 甘特时间轴列：start/end 均为 startOfDay，end 为含当天闭区间。
    private struct GanttColumn: Identifiable {
        let id: Int
        let start: Date
        let end: Date
        let containsToday: Bool
    }

    private static let taskColumnWidth: CGFloat = 200
    private static let rowHeight: CGFloat = 30
    private static let headerHeight: CGFloat = 38
    private static let barHeight: CGFloat = 18

    /// 甘特列定义：周 = 7 天逐日列；月 = 含 1 日的自然周起、每列 7 天、末列
    /// 截断到月末的 4–6 个周格（与季度同构）；季度 = 13 个 7 天周格（末格截断到季度尾）。
    private var ganttColumns: [GanttColumn] {
        let rangeStart = derived.interval.start.startOfDay
        let rangeEnd = derived.interval.end.startOfDay
        var columns: [GanttColumn] = []

        switch appState.cycleMode {
        case .week:
            var day = rangeStart
            var index = 0
            while day <= rangeEnd {
                columns.append(GanttColumn(id: index, start: day, end: day, containsToday: day == today))
                index += 1
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        case .month:
            // 与季度同一语言的周格：首列 = 含 1 日的自然周（周一为一周之始，
            // 可能含上月尾几天），之后每 7 天一列，末列截断到月末，共 4–6 列。
            var weekStart = calendar.startOfPlannerWeek(for: rangeStart)
            var index = 0
            while weekStart <= rangeEnd {
                let rawEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
                let weekEnd = min(rawEnd, rangeEnd)
                columns.append(GanttColumn(
                    id: index,
                    start: weekStart,
                    end: weekEnd,
                    containsToday: today >= weekStart && today <= weekEnd
                ))
                index += 1
                guard let next = calendar.date(byAdding: .day, value: 7, to: weekStart) else { break }
                weekStart = next
            }
        case .quarter:
            var weekStart = rangeStart
            var index = 0
            while weekStart <= rangeEnd, index < 13 {
                let rawEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
                let weekEnd = min(rawEnd, rangeEnd)
                columns.append(GanttColumn(
                    id: index,
                    start: weekStart,
                    end: weekEnd,
                    containsToday: today >= weekStart && today <= weekEnd
                ))
                index += 1
                guard let next = calendar.date(byAdding: .day, value: 7, to: weekStart) else { break }
                weekStart = next
            }
        }
        return columns
    }

    /// 甘特任务行排序：start 升序，同 start 按优先级 高→低。按状态筛选（全部/未完成/已完成）。
    private var ganttTasks: [PlannerTask] {
        rangeTasks.filter(statusFilter.includes).sorted { lhs, rhs in
            let l = lhs.start.startOfDay
            let r = rhs.start.startOfDay
            if l != r { return l < r }
            return priorityRank(lhs.priority) < priorityRank(rhs.priority)
        }
    }

    /// 任务 bar 覆盖的列区间（含端点列下标）。tasks(in:) 已保证与范围重叠，正常必有值。
    private func barSpan(for task: PlannerTask, in columns: [GanttColumn]) -> (first: Int, last: Int)? {
        let taskStart = task.start.startOfDay
        let taskEnd = task.end.startOfDay
        guard let first = columns.firstIndex(where: { $0.end >= taskStart }),
              let last = columns.lastIndex(where: { $0.start <= taskEnd })
        else { return nil }
        return (first, last)
    }

    /// 未完成且截止日早于今天。
    private func isOverdue(_ task: PlannerTask) -> Bool {
        task.status != .done && task.end.startOfDay < today
    }

    private var ganttSection: some View {
        let columns = ganttColumns
        let tasks = ganttTasks

        return Group {
            if tasks.isEmpty {
                EmptyStateView(icon: "calendar", text: rangeTasks.isEmpty ? "本周期暂无任务" : "当前筛选条件下暂无任务")
            } else {
                HStack(alignment: .top, spacing: 0) {
                    // 左侧固定任务列。
                    VStack(spacing: 0) {
                        ganttCornerHeader
                        ForEach(tasks) { task in
                            ganttTitleCell(task)
                        }
                    }
                    .frame(width: Self.taskColumnWidth)

                    // 右侧时间轴区：横向不滚动，按可用宽度均分列宽。
                    GeometryReader { geo in
                        let colWidth = columns.isEmpty ? 0 : geo.size.width / CGFloat(columns.count)
                        ZStack(alignment: .topLeading) {
                            ganttColumnBackdrops(columns: columns, colWidth: colWidth)
                            VStack(spacing: 0) {
                                ganttHeaderRow(columns: columns, colWidth: colWidth)
                                ForEach(tasks) { task in
                                    ganttBarRow(task, columns: columns, colWidth: colWidth)
                                }
                            }
                        }
                    }
                    .frame(height: Self.headerHeight + CGFloat(tasks.count) * Self.rowHeight)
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

    /// 左上角格：任务列表头。
    private var ganttCornerHeader: some View {
        Text("任务")
            .font(.system(size: 11))
            .foregroundStyle(SeqraTheme.textTertiary)
            .padding(.horizontal, 10)
            .frame(width: Self.taskColumnWidth, height: Self.headerHeight, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(SeqraTheme.divider)
                    .frame(height: 1)
            }
    }

    /// 左侧任务列单元格：标题 12 medium 一行截断，完成态灰删除线；逾期加 danger 小圆点。
    private func ganttTitleCell(_ task: PlannerTask) -> some View {
        let isDone = task.status == .done
        let isSelected = appState.selectedTask?.id == task.id

        return Button {
            appState.selectTask(task)
        } label: {
            HStack(spacing: 6) {
                Text(task.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isDone ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                    .strikethrough(isDone)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isOverdue(task) {
                    Circle()
                        .fill(SeqraTheme.danger)
                        .frame(width: 5, height: 5)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: Self.taskColumnWidth, height: Self.rowHeight, alignment: .leading)
            .background(isSelected ? SeqraTheme.accentSoft : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { taskContextMenu(task) }
    }

    /// 时间轴区列底衬：今天所在列 accentSoft 浅底 + 细分隔线。
    private func ganttColumnBackdrops(columns: [GanttColumn], colWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(columns) { column in
                Rectangle()
                    .fill(column.containsToday ? SeqraTheme.accentSoft : Color.clear)
                    .frame(width: colWidth)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(SeqraTheme.divider)
                            .frame(width: 1)
                    }
            }
        }
    }

    /// 时间轴刻度行：周=周X + M/d；月/季度=M/d 周格起始日（同一格式）。
    private func ganttHeaderRow(columns: [GanttColumn], colWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(columns) { column in
                ganttHeaderCell(column, colWidth: colWidth)
                    .frame(width: colWidth, height: Self.headerHeight)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(SeqraTheme.divider)
                .frame(height: 1)
        }
    }

    private func ganttHeaderCell(_ column: GanttColumn, colWidth: CGFloat) -> some View {
        let primary = column.containsToday ? SeqraTheme.accent : SeqraTheme.textPrimary
        let secondary = column.containsToday ? SeqraTheme.accent : SeqraTheme.textSecondary

        return Group {
            switch appState.cycleMode {
            case .week:
                VStack(spacing: 1) {
                    Text(weekdayTitle(column.start))
                        .font(.system(size: 10))
                        .foregroundStyle(secondary)
                    Text(monthDayShort(column.start))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(primary)
                        .monospacedDigit()
                }
            case .month, .quarter:
                // 月/季度同一语言：周格起始日 M/d（月视图首格可能落在上月尾）。
                Text(monthDayShort(column.start))
                    .font(.system(size: 9))
                    .foregroundStyle(secondary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
        }
    }

    /// 单个任务的时间轴行：bar 从 max(start, 范围起) 到 min(end, 范围尾) 按格子取整。
    private func ganttBarRow(_ task: PlannerTask, columns: [GanttColumn], colWidth: CGFloat) -> some View {
        let isSelected = appState.selectedTask?.id == task.id

        return ZStack(alignment: .leading) {
            if let span = barSpan(for: task, in: columns) {
                let x = CGFloat(span.first) * colWidth + 2
                let width = max(CGFloat(span.last - span.first + 1) * colWidth - 4, 4)
                ganttBar(task, width: width, showLabel: colWidth >= 14 && width >= 56)
                    .offset(x: x)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.rowHeight)
        .background(isSelected ? SeqraTheme.accentSoft : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selectTask(task)
        }
        .contextMenu { taskContextMenu(task) }
    }

    /// 甘特 bar：圆角 4 矩形；未完成 = Space 色（无 Space 用 accent），完成 = success 绿；
    /// 列宽 ≥14 且 bar 够宽时内嵌白色 10 号截断标题，否则退化为纯色块。
    private func ganttBar(_ task: PlannerTask, width: CGFloat, showLabel: Bool) -> some View {
        let isDone = task.status == .done
        let color = isDone ? SeqraTheme.success : store.cycleSpaceColor(for: task)

        return Button {
            appState.selectTask(task)
        } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(color)
                if showLabel {
                    Text(task.title)
                        .font(.system(size: 10))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                }
            }
            .frame(width: width, height: Self.barHeight)
            .contentShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    /// 右键菜单：设为/取消今日重点 + 移到回收站（弹确认）。
    @ViewBuilder
    private func taskContextMenu(_ task: PlannerTask) -> some View {
        Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
            store.toggleFocus(taskID: task.id, date: Date())
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            trashTarget = task
        }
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
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(valueColor)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .layoutPriority(1)
                }
                Spacer(minLength: 0)
                if let bars, !bars.isEmpty {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                            let clamped = max(0.04, min(1, bar))
                            RoundedRectangle(cornerRadius: 2)
                                .fill(barColor.opacity(0.55))
                                // 宽度弹性（2–8pt）：卡片被压缩时柱图收缩而不是把整行撑出容器。
                                .frame(minWidth: 2, idealWidth: 8, maxWidth: 8)
                                .frame(height: 20 * clamped + 2)
                        }
                    }
                }
            }
            .frame(minWidth: 0)
            .frame(height: 22, alignment: .bottom)
        }
        .padding(14)
        // 严格等宽弹性：minWidth 0 允许卡片收缩到内容最小宽度之下，
        // 保证 4 卡 + 间距总宽永远等于容器宽，不再溢出裁切（v5 实测反馈 b）。
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
        )
        .clipped()
    }
}

// MARK: - Cycle 页专用 Store 辅助（带 cycle 前缀，避免与并行工程师的扩展冲突）

private extension Calendar {
    /// 含 date 的自然周起始日（planner 历法 firstWeekday = 周一，startOfDay）。
    func startOfPlannerWeek(for date: Date) -> Date {
        let day = date.startOfDay
        let leading = (component(.weekday, from: day) - firstWeekday + 7) % 7
        return self.date(byAdding: .day, value: -leading, to: day) ?? day
    }
}

extension PlannerStore {
    /// Cycle 页专用：任务的 Space 色（ProjectRecord.color hex；无 Space/无色/非法 hex 用 accent）。
    func cycleSpaceColor(for task: PlannerTask) -> Color {
        guard let spaceID = task.spaceID,
              let space = spaces.first(where: { $0.id == spaceID && $0.deletedAt == nil }),
              let hex = space.color,
              let color = Color(hexString: hex)
        else { return SeqraTheme.accent }
        return color
    }
}
