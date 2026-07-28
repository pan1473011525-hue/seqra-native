import SwiftUI

/// Seqra 2.1 Cycle 页：任务周期时间轴。
///
/// 顶部控制区固定（周期尺度 + 状态筛选 + 范围导航），中段始终使用
/// 时间轴比较任务重叠与持续时间。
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
        }
        .padding(.horizontal, SeqraTheme.spacing24)
        .padding(.top, SeqraTheme.spacing20)
        .padding(.bottom, SeqraTheme.spacing16)
    }

    /// 左侧为周期尺度，右侧为任务状态筛选；两组操作各自成组，避免与导航混杂。
    private var modeSwitcher: some View {
        HStack {
            HStack(spacing: 2) {
                ForEach(CycleMode.allCases) { mode in
                    let selected = appState.cycleMode == mode
                    Button {
                        selectCycleMode(mode)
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

    /// §2.4-2 范围导航行：前/后按钮固定在居中范围文本两侧，点击范围文本回到本期。
    private var rangeNavigation: some View {
        PeriodNavigationControl(
            title: derived.displayText,
            isCurrent: isCurrentPeriod,
            previous: appState.goToPreviousCycle,
            next: appState.goToNextCycle,
            returnToCurrent: appState.goToCurrentCycle,
            returnHelp: "回到\(appState.cycleMode.currentPeriodTitle)"
        )
    }

    private var isCurrentPeriod: Bool {
        today >= derived.interval.start && today <= derived.interval.end
    }

    /// 季度以时间轴承载，避免将三个月历压缩到不可读。点击日历时自然回到当前月。
    private func selectCycleMode(_ mode: CycleMode) {
        withAnimation(SeqraMotion.selection) {
            appState.cycleMode = mode
        }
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

    // MARK: - 日历视图（2.1.5）

    /// 日历是周期页的主工作面：不附带统计或任务索引，留出完整宽度阅读任务跨度。
    private var calendarSection: some View {
        calendarCanvas
    }

    @ViewBuilder
    private var calendarCanvas: some View {
        switch appState.cycleMode {
        case .week:
            calendarGrid(days: weekCalendarDays, showsOutsideMonth: true)
        case .month:
            calendarGrid(days: monthCalendarDays, showsOutsideMonth: true)
        case .quarter:
            // 防御性回退：正常路径下选择季度会切换到时间轴。
            calendarGrid(days: calendarDays(in: derived.interval.start), showsOutsideMonth: true)
        }
    }

    private var weekCalendarDays: [Date] { rangeDays() }

    /// 月历固定从包含 1 日的一周开始，补足到完整周，因而可以稳定展示 5–6 行。
    private var monthCalendarDays: [Date] { calendarDays(in: derived.interval.start) }

    private func calendarDays(in month: Date) -> [Date] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let start = calendar.startOfPlannerWeek(for: monthInterval.start)
        let lastDay = (calendar.date(byAdding: .day, value: -1, to: monthInterval.end) ?? monthInterval.end).startOfDay
        let endWeekStart = calendar.startOfPlannerWeek(for: lastDay)
        let end = calendar.date(byAdding: .day, value: 6, to: endWeekStart) ?? endWeekStart
        var days: [Date] = []
        var day = start
        while day <= end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }

    /// 顶部周期导航已说明当前范围。任务不再塞进单日格，而是在每周的独立轨道层
    /// 连续延展，避免日期分格切断一个任务的时间跨度。
    private func calendarGrid(days: [Date], showsOutsideMonth: Bool) -> some View {
        let lanes = calendarTaskLanes()
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    Text(weekdayTitle(at: index))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
            }
            ForEach(Array(calendarWeeks(from: days).enumerated()), id: \.offset) { _, week in
                calendarWeekRow(week, lanes: lanes, showsOutsideMonth: showsOutsideMonth)
            }
        }
    }

    /// 将任务按相互重叠关系分配稳定轨道；同一任务跨周时仍在同一高度。
    private func calendarTaskLanes() -> [UUID: Int] {
        var laneEnds: [Date] = []
        var lanes: [UUID: Int] = [:]
        for task in rangeTasks.sorted(by: { $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start }) {
            if let index = laneEnds.firstIndex(where: { $0 < task.start.startOfDay }) {
                lanes[task.id] = index
                laneEnds[index] = task.end.startOfDay
            } else {
                lanes[task.id] = laneEnds.count
                laneEnds.append(task.end.startOfDay)
            }
        }
        return lanes
    }

    private func calendarWeeks(from days: [Date]) -> [[Date]] {
        stride(from: 0, to: days.count, by: 7).map { start in
            Array(days[start..<min(start + 7, days.count)])
        }
    }

    private func calendarWeekRow(_ week: [Date], lanes: [UUID: Int], showsOutsideMonth: Bool) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { day in
                        calendarDayCell(day, lanes: lanes, showsOutsideMonth: showsOutsideMonth)
                    }
                }
                ForEach(visibleTasks(in: week, lanes: lanes)) { task in
                    calendarTaskBar(task, in: week, lane: lanes[task.id] ?? 0, availableWidth: geometry.size.width)
                }
            }
        }
        .frame(height: calendarCellHeight)
    }

    private func calendarDayCell(_ day: Date, lanes: [UUID: Int], showsOutsideMonth: Bool) -> some View {
        let inCurrentMonth = calendar.component(.month, from: day) == calendar.component(.month, from: derived.interval.start)
        let hiddenCount = rangeTasks.filter { taskCovers($0, day: day) && (lanes[$0.id] ?? 0) >= calendarVisibleLanes }.count

        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 10, weight: day == today ? .bold : .medium))
                    .foregroundStyle(day == today ? SeqraTheme.accentDeep : (showsOutsideMonth && !inCurrentMonth ? SeqraTheme.textTertiary : SeqraTheme.textSecondary))
                Spacer()
                if hiddenCount > 0 {
                    Text("+\(hiddenCount)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: calendarCellHeight, maxHeight: calendarCellHeight, alignment: .topLeading)
        .background(day == today ? SeqraTheme.accentSoft.opacity(0.45) : Color.clear)
        .overlay(alignment: .topLeading) { Rectangle().fill(SeqraTheme.divider).frame(height: 1) }
        .overlay(alignment: .leading) { Rectangle().fill(SeqraTheme.divider).frame(width: 1) }
    }

    private var calendarCellHeight: CGFloat { appState.cycleMode == .week ? 420 : 104 }
    private var calendarVisibleLanes: Int { appState.cycleMode == .week ? 12 : 3 }
    private var calendarTaskTopInset: CGFloat { 25 }
    private var calendarTaskHeight: CGFloat { 18 }
    private var calendarTaskSpacing: CGFloat { 4 }

    private func visibleTasks(in week: [Date], lanes: [UUID: Int]) -> [PlannerTask] {
        guard let first = week.first, let last = week.last else { return [] }
        return rangeTasks
            .filter { $0.start.startOfDay <= last && $0.end.startOfDay >= first }
            .filter { (lanes[$0.id] ?? 0) < calendarVisibleLanes }
            .sorted { (lanes[$0.id] ?? 0) < (lanes[$1.id] ?? 0) }
    }

    /// 每个任务在一周内只画一条连续色带；跨周时在下一行同轨道续接。
    @ViewBuilder
    private func calendarTaskBar(_ task: PlannerTask, in week: [Date], lane: Int, availableWidth: CGFloat) -> some View {
        if let firstDay = week.first,
           let lastDay = week.last {
            let segmentStart = max(task.start.startOfDay, firstDay)
            let segmentEnd = min(task.end.startOfDay, lastDay)
            if let startIndex = week.firstIndex(of: segmentStart),
               let endIndex = week.firstIndex(of: segmentEnd) {
                let selected = appState.selectedTask?.id == task.id
                let startsVisibleSegment = segmentStart == task.start.startOfDay || startIndex == 0
                let dayWidth = availableWidth / CGFloat(week.count)
                let horizontalInset: CGFloat = 4
                let width = max(dayWidth * CGFloat(endIndex - startIndex + 1) - horizontalInset * 2, 6)

                Button {
                    withAnimation(SeqraMotion.detail) {
                        appState.selectTask(task)
                    }
                } label: {
                    HStack(spacing: 4) {
                        if startsVisibleSegment {
                            Circle()
                                .fill(SeqraTheme.statusColor(task.status))
                                .frame(width: 4, height: 4)
                            Text(task.title)
                                .font(.system(size: 9, weight: .semibold))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6)
                    .frame(width: width, height: calendarTaskHeight, alignment: .leading)
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .background(task.noteColor.accent.opacity(selected ? 1 : 0.82), in: RoundedRectangle(cornerRadius: 5))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(task.noteColor.accent.opacity(selected ? 1 : 0.42), lineWidth: selected ? 1.5 : 0.75)
                    }
                    .shadow(color: selected ? task.noteColor.accent.opacity(0.32) : .clear, radius: 3, y: 1)
                }
                .buttonStyle(PressableButtonStyle(pressedScale: 0.995, pressedOpacity: 0.96))
                .help(taskDateRangeText(task))
                .offset(
                    x: dayWidth * CGFloat(startIndex) + horizontalInset,
                    y: calendarTaskTopInset + CGFloat(lane) * (calendarTaskHeight + calendarTaskSpacing)
                )
            }
        }
    }

    private func taskCovers(_ task: PlannerTask, day: Date) -> Bool {
        task.start.startOfDay <= day.startOfDay && task.end.startOfDay >= day.startOfDay
    }

    private func taskDateRangeText(_ task: PlannerTask) -> String {
        let start = monthDayShort(task.start)
        let end = monthDayShort(task.end)
        let length = (calendar.dateComponents([.day], from: task.start.startOfDay, to: task.end.startOfDay).day ?? 0) + 1
        return "\(start) – \(end) · \(length)天"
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
        // 时间轴直接融入工作区，以主题派生的网格与当前列强调建立层级，
        // 避免额外卡片容器和页面背景相互割裂。
        .frame(maxWidth: .infinity, alignment: .leading)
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
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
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
            .animation(SeqraMotion.selection, value: isSelected)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.995, pressedOpacity: 0.96))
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
                ganttBar(task, width: width)
                    .offset(x: x)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.rowHeight)
        .background(isSelected ? SeqraTheme.accentSoft : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        }
        .contextMenu { taskContextMenu(task) }
    }

    /// 甘特条以任务色直接表达时间跨度；状态仍保留在左侧任务列，避免与颜色含义冲突。
    private func ganttBar(_ task: PlannerTask, width: CGFloat) -> some View {
        let selected = appState.selectedTask?.id == task.id

        return Button {
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        } label: {
            RoundedRectangle(cornerRadius: 4)
                .fill(task.noteColor.accent.opacity(selected ? 1 : 0.86))
            .frame(width: width, height: Self.barHeight)
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(task.noteColor.accent.opacity(selected ? 1 : 0.42), lineWidth: selected ? 1.5 : 0.75)
            }
            .shadow(color: selected ? task.noteColor.accent.opacity(0.30) : .clear, radius: 3, y: 1)
            .contentShape(RoundedRectangle(cornerRadius: 4))
            .animation(SeqraMotion.selection, value: selected)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.995, pressedOpacity: 0.96))
    }

    /// 右键菜单：设为/取消今日重点 + 移到回收站（弹确认）。
    @ViewBuilder
    private func taskContextMenu(_ task: PlannerTask) -> some View {
        Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
            withAnimation(SeqraMotion.completion) {
                store.toggleFocus(taskID: task.id, date: Date())
            }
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

// MARK: - Cycle 页专用 Store 辅助（带 cycle 前缀，避免与并行工程师的扩展冲突）

private extension Calendar {
    /// 含 date 的自然周起始日（planner 历法 firstWeekday = 周一，startOfDay）。
    func startOfPlannerWeek(for date: Date) -> Date {
        let day = date.startOfDay
        let leading = (component(.weekday, from: day) - firstWeekday + 7) % 7
        return self.date(byAdding: .day, value: -leading, to: day) ?? day
    }
}
