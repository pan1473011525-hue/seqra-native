import Foundation
import SwiftUI

enum SeqraRoute: String, CaseIterable, Identifiable {
    case today
    case cycle
    case task
    case space
    case data
    case trash
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "今日"
        case .cycle: return "周期"
        case .task: return "任务"
        case .space: return "空间"
        case .data: return "数据"
        case .trash: return "回收站"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .today: return "sun.max"
        case .cycle: return "calendar"
        case .task: return "checklist"
        case .space: return "square.grid.2x2"
        case .data: return "chart.bar"
        case .trash: return "trash"
        case .settings: return "gearshape"
        }
    }
}

enum TaskReviewFilter: String, CaseIterable, Identifiable {
    case all = "全部任务", planning = "待安排", stale = "长期未更新", ready = "待确认完成"
    var id: String { rawValue }
    @MainActor func includes(_ task: PlannerTask, store: PlannerStore, today: Date) -> Bool {
        switch self {
        case .all: return true
        case .planning: return task.status == .todo
        case .stale:
            let cutoff = Calendar.planner.date(byAdding: .day, value: -14, to: today.startOfDay) ?? today
            let lastUpdate = ([task.updatedAt] + store.steps(for: task).map(\.updatedAt)).max() ?? task.updatedAt
            return task.status != .done && task.status != .todo && lastUpdate < cutoff
        case .ready:
            let progress = store.stepProgress(for: task)
            return task.status != .done && progress.total > 0 && progress.completed == progress.total
        }
    }
}

enum GanttStatusFilter: String, CaseIterable, Identifiable {
    case all, unfinished, done
    var id: String { rawValue }
    var title: String { self == .all ? "全部" : self == .unfinished ? "未完成" : "已完成" }
    func includes(_ task: PlannerTask) -> Bool { self == .all || (self == .done ? task.status == .done : task.status != .done) }
}

enum CycleReviewFilter: Equatable {
    case all, deadline(Date), carryover
}

@MainActor
final class AppState: ObservableObject {
    @Published var pairingPresentation: PairingPresentation?
    @Published var pairingIsGenerating = false
    @Published var pairingError = ""
    @Published var pairingRegenerationRequest = 0

    @Published var taskReviewFilter: TaskReviewFilter = .all
    @Published var cycleStatusFilter: GanttStatusFilter = .all
    @Published var cycleReviewFilter: CycleReviewFilter = .all
    @Published var requestedSummaryID: UUID?
    @Published var summaryScrollRequest = UUID()

    func openSummary(_ entry: SummaryHistoryEntry) {
        route = .data; selectedTask = nil
        cycleMode = entry.kind == "周" ? .week : entry.kind == "月" ? .month : .quarter
        cycleAnchorDate = entry.start
        requestedSummaryID = entry.id
        summaryScrollRequest = UUID()
    }

    func cycleTasks(store: PlannerStore, applyReview: Bool = true) -> [PlannerTask] {
        store.tasks(in: currentCycleInterval).filter { task in
            guard cycleStatusFilter.includes(task) else { return false }
            guard applyReview else { return true }
            switch cycleReviewFilter {
            case .all: return true
            case .deadline(let date): return task.end.startOfDay == date.startOfDay
            case .carryover: return task.status != .done && task.start.startOfDay < currentCycleInterval.start
            }
        }
    }

    @Published var route: SeqraRoute = .today
    @Published var selectedTask: PlannerTask?
    /// 全局任务编辑请求，在详情卡的同一容器中展开。
    @Published var editingTask: PlannerTask?
    /// 数据页双击任务后，任务页需要定位到的展示分组。
    @Published var taskPageFocus: TaskDisplayStatus?

    // MARK: - Seqra 2.0 Context

    /// 当前选中的 Space（对应 ProjectRecord.id）。
    @Published var selectedSpaceID: UUID?
    /// 当前选中的 Space Module（对应 SpaceModuleRecord.id）。
    @Published var selectedSpaceModuleID: UUID?
    /// 当前选中的 Cycle（对应 CycleRecord.id）。
    @Published var selectedCycleID: UUID?

    // MARK: - 周期单一源（P0-3 自然派生）

    /// 周期模式：周 / 月 / 季度。Cycle 页、Data 页、Context Panel 概览共用此源。
    @Published var cycleMode: CycleMode = .week { didSet { if oldValue != cycleMode { cycleReviewFilter = .all } } }
    /// 周期锚定日期：所在自然周期即为当前统计范围。
    @Published var cycleAnchorDate: Date = Date().startOfDay { didSet { if oldValue != cycleAnchorDate { cycleReviewFilter = .all } } }

    /// 当前派生周期（范围 + 显示文案 + 上/下一期锚点）。
    var currentDerivedCycle: DerivedCycle {
        CycleDerivation.derive(mode: cycleMode, anchor: cycleAnchorDate)
    }

    /// 当前周期日期范围（统计用）。
    var currentCycleInterval: DateInterval {
        currentDerivedCycle.interval
    }

    func goToPreviousCycle() {
        cycleAnchorDate = currentDerivedCycle.previousAnchor
    }

    func goToNextCycle() {
        cycleAnchorDate = currentDerivedCycle.nextAnchor
    }

    func goToCurrentCycle() {
        refreshCalendarDay()
        cycleAnchorDate = realTodayDate
    }

    // MARK: - 今日页日期导航（v2-11 按天隔离）

    /// 今日页当前查看的日期（startOfDay）。今日重点按此日期隔离加载。
    @Published var todayDate: Date = Date().startOfDay
    /// Requests from the shared header are handled by Today's own scroll view.
    @Published var todayOverdueScrollRequest: UInt64 = 0
    /// Real day for calendar rollover, distinct from the date being viewed.
    @Published private(set) var realTodayDate: Date = Date().startOfDay

    func refreshCalendarDay(now: Date = Date()) {
        let day = now.startOfDay
        guard day != realTodayDate else { return }
        realTodayDate = day
        todayDate = day
        cycleAnchorDate = day
    }

    /// Every page writes Daily Focus to the date displayed by Today.
    func toggleFocusOnViewedDate(taskID: UUID, store: PlannerStore) {
        let date = todayDate.startOfDay
        if store.focusDate != date { store.loadTodayFocus(date: date) }
        store.toggleFocus(taskID: taskID, date: date)
    }

    func goToPreviousDay() {
        todayDate = (Calendar.planner.date(byAdding: .day, value: -1, to: todayDate) ?? todayDate).startOfDay
    }

    func goToNextDay() {
        todayDate = (Calendar.planner.date(byAdding: .day, value: 1, to: todayDate) ?? todayDate).startOfDay
    }

    func goToToday() {
        refreshCalendarDay()
        todayDate = realTodayDate
    }

    // 今日重点由 PlannerStore.todayFocusTaskIDs 持有并持久化（P0-4），
    // AppState 不再保留内存态副本；todayDate 变化时由外层视图联动
    // store.loadTodayFocus(date: todayDate)。

    init() {
        #if DEBUG
        if let routeArgument = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--seqra-route=") }) {
            let rawRoute = routeArgument.replacingOccurrences(of: "--seqra-route=", with: "")
            if let debugRoute = SeqraRoute(rawValue: rawRoute) {
                route = debugRoute
            }
        }
        #endif
    }

    func selectTask(_ task: PlannerTask) {
        if editingTask?.id != task.id { editingTask = nil }
        selectedTask = task
    }

    func requestEditTask(_ task: PlannerTask) {
        selectedTask = task
        editingTask = task
    }

    func openTaskPage(focusing status: TaskDisplayStatus, selecting task: PlannerTask? = nil) {
        route = .task
        taskReviewFilter = .all
        taskPageFocus = status
        selectedTask = task
    }

    func clearTaskSelection() {
        editingTask = nil
        selectedTask = nil
    }

    // MARK: - Seqra 2.0 Navigation

    /// 选择 Space，自动清空下层选择。
    func selectSpace(_ id: UUID?) {
        selectedSpaceID = id
        selectedSpaceModuleID = nil
    }

    /// 选择 Space Module。
    func selectSpaceModule(_ id: UUID?) {
        selectedSpaceModuleID = id
    }

    /// 选择 Cycle。
    func selectCycle(_ id: UUID?) {
        selectedCycleID = id
    }

    /// 清空 Space 上下文选择，保留路由状态。
    func clearWorkspaceSelection() {
        selectedSpaceID = nil
        selectedSpaceModuleID = nil
        selectedCycleID = nil
    }

    func navigate(to route: SeqraRoute) {
        self.route = route
        clearTaskSelection()
        if route != .task { taskPageFocus = nil }
    }
}
