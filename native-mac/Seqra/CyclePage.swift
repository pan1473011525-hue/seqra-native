import SwiftUI

/// Seqra 2.1 Cycle 页：任务周期时间轴。
///
/// 顶部控制区固定（周期尺度 + 状态筛选 + 范围导航），中段始终使用
/// 时间轴比较任务重叠与持续时间。
/// 左侧固定任务列 + 右侧按可用宽度均分的时间轴（周=7 天逐日列 /
/// 月=含 1 日的周起 4–6 个周格 / 季度=13–14 周列）。任务与派生周期范围有任意时间重叠即展示（store.tasks(in:)
/// 已是重叠语义），bar 从 max(start, 范围起) 画到 min(end, 范围尾) 按格子取整。
/// 数据统一走 AppState 派生周期（cycleMode + cycleAnchorDate）+ PlannerStore
/// 的 tasks(in:) / cycleStats(mode:anchor:)（已过滤已删任务与子任务）。
struct CyclePage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    @State private var trashTarget: PlannerTask?
    private var derived: DerivedCycle { appState.currentDerivedCycle }
    private var calendar: Calendar { Calendar.planner }
    private var today: Date { appState.realTodayDate }

    /// 当前范围内的执行任务（未删除、非子任务、与范围任意重叠）。
    private var rangeTasks: [PlannerTask] {
        store.tasks(in: derived.interval)
    }

    var body: some View {
        VStack(spacing: 0) {
            controlArea
            if appState.cycleReviewFilter != .all {
                HStack {
                    Text(reviewTitle).font(.system(size: 12))
                    Spacer()
                    Button("显示全部日期") { appState.cycleReviewFilter = .all }
                }.padding(.horizontal, 24).padding(.bottom, 12)
            }

            ScrollView {
                ganttSection
                    .padding(.horizontal, 32)
                    .padding(.bottom, SeqraTheme.spacing24)
            }
            .seqraPlainScroll()
        }
        .background(GlassWorkspaceBackground())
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

    private var reviewTitle: String {
        switch appState.cycleReviewFilter {
        case .all: return ""
        case .deadline(let date): return date.formatted(date: .abbreviated, time: .omitted) + "截止的任务"
        case .carryover: return "跨期未完成任务"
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
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                SeqraSegmentedControl(Array(CycleMode.allCases), selection: $appState.cycleMode, title: \.title)
                Spacer()
                rangeNavigation.frame(maxWidth: 432)
                Button("回到本期", action: appState.goToCurrentCycle).buttonStyle(QuietActionButtonStyle())
            }
            HStack(spacing: 16) {
                SeqraSegmentedControl(Array(GanttStatusFilter.allCases), selection: $appState.cycleStatusFilter, title: \.title)
                Button("跨期未完成") { appState.cycleReviewFilter = .carryover }.buttonStyle(QuietActionButtonStyle())
                Menu("截止日期") {
                    ForEach(Array(Set(rangeTasks.map { $0.end.startOfDay })).sorted(), id: \.self) { date in
                        Button(monthDayShort(date)) { appState.cycleReviewFilter = .deadline(date) }
                    }
                }.menuStyle(.borderlessButton).fixedSize().font(.system(size: 12))
                Spacer()
                Button("显示全部日期") { appState.cycleReviewFilter = .all }.buttonStyle(QuietActionButtonStyle())
            }
        }.padding(.horizontal, 32).padding(.top, 12).padding(.bottom, 28)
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

    // MARK: - 甘特视图（v2 第 1 条）

    private typealias GanttColumn = CycleGanttColumn

    private static let taskColumnWidth: CGFloat = 246
    private static let rowHeight: CGFloat = 64
    private static let headerHeight: CGFloat = 44
    private static let barHeight: CGFloat = 30

    /// 列和任务跨度由同一可测试的布局规则生成；季度包含尾部不足一周的列。
    private var ganttColumns: [GanttColumn] {
        CycleGanttLayout.columns(for: derived, today: today)
    }

    /// 甘特任务行排序：start 升序，同 start 按优先级 高→低。按状态筛选（全部/未完成/已完成）。
    private var ganttTasks: [PlannerTask] {
        appState.cycleTasks(store: store).sorted { lhs, rhs in
            let l = lhs.start.startOfDay
            let r = rhs.start.startOfDay
            if l != r { return l < r }
            return priorityRank(lhs.priority) < priorityRank(rhs.priority)
        }
    }

    /// 任务 bar 覆盖的列区间（含端点列下标）。tasks(in:) 已保证与范围重叠，正常必有值。
    private func barSpan(for task: PlannerTask, in columns: [GanttColumn]) -> (first: Int, last: Int)? {
        CycleGanttLayout.barSpan(for: task, in: columns)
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
        .padding(20)
        .glassSurface()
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
                    .fill(Color.clear)
                    .frame(width: colWidth)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(column.containsToday ? SeqraTheme.accent.opacity(0.5) : SeqraTheme.divider)
                            .frame(width: 0.5)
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
        Button { appState.selectTask(task) } label: {
            HStack(spacing: 6) {
                let progress = store.stepProgress(for: task)
                if progress.total > 0 && width >= 140 { Text("\(progress.completed) / \(progress.total) ·") }
                Text(task.status.rawValue)
                Spacer(minLength: 0)
            }
            .font(.system(size: 11)).lineLimit(1).foregroundStyle(task.status == .active ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .padding(.horizontal, 12).frame(width: width, height: Self.barHeight)
            .background((task.status == .done ? SeqraTheme.success : task.status == .active ? SeqraTheme.accent : SeqraTheme.textSecondary).opacity(0.1), in: Capsule())
            .clipped()
        }.buttonStyle(.plain).taskPresentationSource(task.id)
            .contextMenu { taskContextMenu(task) }
    }

    /// 右键菜单：设为/取消今日重点 + 移到回收站（弹确认）。
    @ViewBuilder
    private func taskContextMenu(_ task: PlannerTask) -> some View {
        Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
            withAnimation(SeqraMotion.completion) {
                appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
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
