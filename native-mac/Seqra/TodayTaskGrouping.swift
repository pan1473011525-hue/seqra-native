import Foundation

/// Device-local provenance for a confirmed Mac status write. It matches an
/// existing activity event and never changes the shared task or sync payload.
struct TodayLocalStatusTransition: Codable, Equatable {
    let occurredAt: Date
    let status: String
    let observedCompletedAt: Date?

    init(task: PlannerTask) {
        occurredAt = Self.persistedTimestamp(task.updatedAt)
        status = task.status.rawValue
        observedCompletedAt = task.completedAt.map(Self.persistedTimestamp)
    }

    static func persistedTimestamp(_ date: Date) -> Date {
        (try? SyncTimestamp.date(from: SyncTimestamp.string(from: date), field: "Today.localTransition")) ?? date
    }
}

/// Completion is evidence-based: edits to a title, note or order must never
/// turn an old completed task into a task completed today.
struct TodayCompletionEvidence {
    private var latestStatus: [UUID: WorkActivity] = [:]
    private var latestReopenedAt: [UUID: Date] = [:]
    private var localTransitions: [UUID: TodayLocalStatusTransition]

    init(activities: [WorkActivity] = [], localTransitions: [UUID: TodayLocalStatusTransition] = [:]) {
        self.localTransitions = localTransitions
        // SQLite returns timestamp/id order. Preserve the input order for equal
        // timestamps so a reopen and redo in the same millisecond stay ordered.
        for event in activities { record(event) }
    }

    private mutating func record(_ event: WorkActivity) {
        guard event.beforeStatus != event.status, let id = UUID(uuidString: event.taskID) else { return }
        if latestStatus[id].map({ $0.occurredAt <= event.occurredAt }) ?? true { latestStatus[id] = event }
        if event.status != TaskStatus.done.rawValue,
           latestReopenedAt[id].map({ $0 <= event.occurredAt }) ?? true { latestReopenedAt[id] = event.occurredAt }
    }

    mutating func setLocalTransitions(_ transitions: [UUID: TodayLocalStatusTransition]) {
        localTransitions = transitions
    }

    /// Used only after a confirmed repository write if rereading its trigger
    /// event fails. This is the observed transition's timestamp, not a guess
    /// based on an arbitrary task edit. INSERTs do not count as transitions.
    mutating func recordPersistedTransition(from previous: PlannerTask, to task: PlannerTask) {
        guard previous.id == task.id, previous.status != task.status else { return }
        record(WorkActivity(taskID: task.id.uuidString,
                            occurredAt: TodayLocalStatusTransition.persistedTimestamp(task.updatedAt), kind: "状态变化",
                            title: task.title, beforeStatus: previous.status.rawValue, status: task.status.rawValue))
    }

    func completedAt(for task: PlannerTask) -> Date? {
        guard task.status == .done else { return nil }
        let latest = latestStatus[task.id]
        if let latest, latest.status == TaskStatus.done.rawValue, latest.occurredAt <= task.updatedAt,
           let local = localTransitions[task.id], local.status == latest.status, local.occurredAt == latest.occurredAt,
           local.observedCompletedAt == task.completedAt.map(TodayLocalStatusTransition.persistedTimestamp) {
            // An observed Mac completion wins over a timestamp left behind by
            // an older client. A later remote completedAt change invalidates
            // the marker even when this Mac did not observe the remote reopen.
            return latest.occurredAt
        }
        // A remote task can have been completed yesterday and edited today.
        // Its explicit timestamp beats the merge-trigger's updatedAt proxy,
        // unless an observed reopen makes that timestamp stale.
        if let completedAt = task.completedAt, completedAt <= task.updatedAt,
           latestReopenedAt[task.id].map({ completedAt > $0 }) ?? true { return completedAt }
        guard let latest, latest.status == TaskStatus.done.rawValue,
              latest.occurredAt <= task.updatedAt else { return nil }
        return latest.occurredAt
    }
}

/// Presentation only. Focus placements, task dates and shared task order stay
/// unchanged when a task moves between these Today sections.
struct TodayTaskGroups {
    var focus: [PlannerTask]
    var active: [PlannerTask]
    var overdue: [PlannerTask]
    var completed: [PlannerTask]
    let allOverdue: [PlannerTask]
    var overdueCount: Int { allOverdue.count }

    init(tasks: [PlannerTask], focusIDs: [UUID], date: Date, completionEvidence: TodayCompletionEvidence) {
        let day = date.startOfDay
        let alive = tasks.filter { !$0.isDeleted && $0.parentTaskID == nil }
        let byID = Dictionary(alive.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let completedOverdueIDs = Set(alive.compactMap { task -> UUID? in
            guard let completedAt = completionEvidence.completedAt(for: task),
                  completedAt.startOfDay == day, task.end.startOfDay < completedAt.startOfDay else { return nil }
            return task.id
        })
        let focusedIDs = Set(focusIDs)
        var seen: Set<UUID> = []
        focus = focusIDs.compactMap { id in
            guard !completedOverdueIDs.contains(id), seen.insert(id).inserted else { return nil }
            return byID[id]
        }
        let ordinary = alive.filter {
            !focusedIDs.contains($0.id) && $0.start.startOfDay <= day && $0.end.startOfDay >= day
        }
        active = ordinary.filter { $0.status != .done }
        allOverdue = alive.filter { Self.isOverdue($0, on: day) }.sorted(by: Self.overdueOrder)
        overdue = allOverdue.filter { !focusedIDs.contains($0.id) }.sorted(by: Self.overdueOrder)
        completed = ordinary.filter { $0.status == .done } + alive.filter { completedOverdueIDs.contains($0.id) }
    }

    static func isOverdue(_ task: PlannerTask, on date: Date) -> Bool {
        !task.isDeleted && task.parentTaskID == nil && task.status != .done && task.end.startOfDay < date.startOfDay
    }

    static func overdueText(for task: PlannerTask, on date: Date) -> String? {
        guard isOverdue(task, on: date) else { return nil }
        let days = Calendar.planner.dateComponents([.day], from: task.end.startOfDay, to: date.startOfDay).day ?? 0
        return "已逾期 \(max(1, days)) 天"
    }

    private static func overdueOrder(_ lhs: PlannerTask, _ rhs: PlannerTask) -> Bool {
        let ranks: [TaskPriority: Int] = [.high: 0, .medium: 1, .low: 2]
        if lhs.priority != rhs.priority { return ranks[lhs.priority, default: 1] < ranks[rhs.priority, default: 1] }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        if lhs.title != rhs.title { return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
