import Foundation
import AppKit

enum TaskFolderLinkError: LocalizedError {
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .storageUnavailable: return "本机文件夹存储暂不可用"
        }
    }
}

enum DailyFocusInheritanceResult: Equatable {
    case inherited(count: Int)
    case nothingToInherit
    case alreadyInherited
    case failed(message: String)
}

/// The exact local values sent in this push, used to acknowledge only those
/// edits. Newer UI edits must keep their content and remain queued for retry.
@MainActor
struct WorkspacePushSnapshot {
    let tasks: [UUID: PlannerTask]
    let spaces: [UUID: ProjectRecord]
    let spaceModules: [UUID: SpaceModuleRecord]

    init(tasks: [PlannerTask], spaces: [ProjectRecord], spaceModules: [SpaceModuleRecord]) {
        self.tasks = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        self.spaces = Dictionary(spaces.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        self.spaceModules = Dictionary(spaceModules.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }
}

@MainActor
final class PlannerStore: ObservableObject {
    @Published var tasks: [PlannerTask] = [] {
        didSet { rebuildTaskIndexes() }
    }
    /// Frequently rendered surfaces (Today, Task and Space canvas) only need
    /// executable, non-deleted tasks. Keep that projection current when the
    /// source collection changes instead of rebuilding it in every view body.
    /// Compare one revision in the canvas body. Notes and sync bookkeeping do
    /// not affect card layout and must not animate the whole workspace.
    private(set) var canvasTaskLayoutRevision: UInt64 = 0
    private var canvasTaskLayout: [CanvasTaskLayoutItem] = []

    @MainActor
    private struct CanvasTaskLayoutItem: Equatable {
        let id: UUID
        let title: String
        let order: Double
        let createdAt: Date
        let priority: TaskPriority
        let status: TaskStatus
        let end: Date
        let spaceID: UUID?
        let moduleID: UUID?

        init(_ task: PlannerTask) {
            id = task.id
            title = task.title
            order = task.order
            createdAt = task.createdAt
            priority = task.priority
            status = task.status
            end = task.end
            spaceID = task.spaceID
            moduleID = task.spaceModuleID
        }
    }

    private var todayCompletionEvidence = TodayCompletionEvidence()
    private var localTodayStatusTransitions: [UUID: TodayLocalStatusTransition] = [:]
    private static let localTodayStatusTransitionsKey = "seqra.today.localStatusTransitions.v1"
    private var executionTasksIndex: [PlannerTask] = []
    private var executionTasksByModuleID: [UUID: [PlannerTask]] = [:]
    private var executionTasksBySpaceID: [UUID: [PlannerTask]] = [:]
    private var unclassifiedExecutionTasksIndex: [PlannerTask] = []

    /// Global, session-only history. We deliberately store minimal task snapshots
    /// rather than a database snapshot, so undo never overwrites unrelated sync
    /// changes that may have arrived after the original action.
    @Published private(set) var undoActionName: String?
    @Published private(set) var redoActionName: String?
    private var undoHistory: [TaskHistoryEntry] = []
    private var redoHistory: [TaskHistoryEntry] = []
    private let historyLimit = 20

    // MARK: - Seqra 2.0 Workspace State

    /// Product-level Spaces. Persisted in the projects table.
    @Published var spaces: [ProjectRecord] = []
    /// One-level Space Modules across all Spaces.
    @Published var spaceModules: [SpaceModuleRecord] = []
    /// Execution cycles across all Spaces.
    @Published var cycles: [CycleRecord] = []
    /// Default Space used when the UI has no explicit selection.
    @Published var currentSpaceID: UUID?
    /// Default Cycle used when the UI has no explicit selection.
    @Published var currentCycleID: UUID?
    /// 今日重点任务 ID（P0-4，持久化在 daily_task_placements 表，重启保留）。
    @Published private(set) var todayFocusTaskIDs: [UUID] = []
    /// Ordinary Today order is a device-local, per-day presentation preference.
    /// Publishing a revision refreshes Today without changing any task record.
    @Published private(set) var regularTodayOrderRevision: UInt64 = 0
    private static let regularTodayOrderKey = "seqra.today.regularTaskOrder.v1"
    private var regularTodayOrders: [String: [UUID]] = [:]

    private static let demoSeedKey = "seqra2_seed_data_v2"
    private let trashRetentionDays = 15
    private let statusPreferences: UserDefaults
    // Device-local conflict markers survive restarts without changing the wire
    // contract. A rejected local edit must not be overwritten by the next pull.
    private var rejectedSpaceIDs: Set<UUID>
    private var rejectedModuleIDs: Set<UUID>
    private var pendingSpaceIDs: Set<UUID>
    private var pendingModuleIDs: Set<UUID>

    func hasPendingSpaceSync(_ id: UUID) -> Bool { pendingSpaceIDs.contains(id) }
    func hasPendingModuleSync(_ id: UUID) -> Bool { pendingModuleIDs.contains(id) }

    var pendingWorkspaceSyncMessage: String? {
        guard !pendingSpaceIDs.isEmpty || !pendingModuleIDs.isEmpty else { return nil }
        return "同步期间的新修改已保留；仍有 \(pendingSpaceIDs.count) 项空间、\(pendingModuleIDs.count) 项分支待同步。"
    }

    private func persistPendingWorkspaceSync() {
        statusPreferences.set(pendingSpaceIDs.map(\.uuidString), forKey: "seqra.sync.pendingSpaceIDs")
        statusPreferences.set(pendingModuleIDs.map(\.uuidString), forKey: "seqra.sync.pendingModuleIDs")
    }

    var unresolvedWorkspaceSyncMessage: String? {
        let spaces = rejectedSpaceIDs.count
        let modules = rejectedModuleIDs.count
        guard spaces > 0 || modules > 0 else { return nil }
        return "仍有 \(spaces) 项空间、\(modules) 项分支同步冲突未解决；本地修改已保留。"
    }
    private let repository: PlannerRepository
    private let dailyBoardRepository: DailyBoardRepository?
    /// A once-per-day safety checkpoint before task writes. It is unavailable
    /// for legacy-only repositories.
    private let safetyBackupService: SQLiteBackupService?
    private var databaseChangeToken = ""
    private var autoReloadTask: Task<Void, Never>?

    private let writeFailureReporter: ((String) -> Void)?

    init(repository: PlannerRepository, dailyBoardRepository: DailyBoardRepository? = nil,
         writeFailureReporter: ((String) -> Void)? = nil, statusPreferences: UserDefaults = .standard) {
        self.statusPreferences = statusPreferences
        if let data = statusPreferences.data(forKey: Self.localTodayStatusTransitionsKey),
           let transitions = try? JSONDecoder().decode([UUID: TodayLocalStatusTransition].self, from: data) {
            self.localTodayStatusTransitions = transitions
        }
        if let data = statusPreferences.data(forKey: Self.regularTodayOrderKey),
           let orders = try? JSONDecoder().decode([String: [UUID]].self, from: data) {
            self.regularTodayOrders = orders
        }
        self.rejectedSpaceIDs = Set((statusPreferences.stringArray(forKey: "seqra.sync.rejectedSpaceIDs") ?? []).compactMap(UUID.init(uuidString:)))
        self.rejectedModuleIDs = Set((statusPreferences.stringArray(forKey: "seqra.sync.rejectedModuleIDs") ?? []).compactMap(UUID.init(uuidString:)))
        self.pendingSpaceIDs = Set((statusPreferences.stringArray(forKey: "seqra.sync.pendingSpaceIDs") ?? []).compactMap(UUID.init(uuidString:)))
        self.pendingModuleIDs = Set((statusPreferences.stringArray(forKey: "seqra.sync.pendingModuleIDs") ?? []).compactMap(UUID.init(uuidString:)))
        self.manualStatusIDs = Set(statusPreferences.stringArray(forKey: "seqra.manualStatusIDs") ?? [])
        self.writeFailureReporter = writeFailureReporter
        self.repository = repository
        self.dailyBoardRepository = dailyBoardRepository
        self.safetyBackupService = (self.repository as? SQLitePlannerRepository)?.makeBackupService()
        load()
        cleanExpiredTrash()
        refreshDatabaseChangeToken()
        startAutoReloadingExternalChanges()

        NotificationCenter.default.addObserver(
            forName: .seqraSyncCompleted,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reloadFromDatabase()
            }
        }
    }

    var dataFileURL: URL {
        LegacyJSONPlannerRepository.defaultDataFileURL
    }

    // Mac-local preference: sync changes the shared status, never this override.
    @Published private(set) var manualStatusIDs: Set<String> = []
    @Published var progressNotice: String?
    @Published var noteDrafts: [UUID: String] = [:]

    func followsProgress(_ id: UUID) -> Bool { !manualStatusIDs.contains(id.uuidString) }

    func setFollowsProgress(_ enabled: Bool, taskID: UUID) {
        if enabled { manualStatusIDs.remove(taskID.uuidString) }
        else { manualStatusIDs.insert(taskID.uuidString) }
        statusPreferences.set(Array(manualStatusIDs), forKey: "seqra.manualStatusIDs")
        if enabled, let task = tasks.first(where: { $0.id == taskID }), task.status != .done {
            let children = steps(for: task)
            let target: TaskStatus = children.contains { $0.status == .active || $0.status == .done }
                ? .active : (!children.isEmpty || !task.note.isEmpty ? .planning : .todo)
            if let advanced = advancing(task, toward: target) {
                _ = updateTask(advanced, actionName: "恢复跟随进度", automaticStatus: true)
            }
        }
    }

    private func advancing(_ task: PlannerTask, toward status: TaskStatus) -> PlannerTask? {
        guard followsProgress(task.id), !task.isDeleted, task.status != .done else { return nil }
        let rank: [TaskStatus: Int] = [.todo: 0, .planning: 1, .active: 2, .done: 3]
        guard rank[status, default: 0] > rank[task.status, default: 0] else { return nil }
        var result = task
        result.status = status
        stamp(&result)
        return result
    }

    @discardableResult
    func updateNote(taskID: UUID, note: String) -> Bool {
        guard var task = tasks.first(where: { $0.id == taskID && !$0.isDeleted }) else { return false }
        let value = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard task.note != value else { return true }
        task.note = value
        return updateTask(task, actionName: "修改备注")
    }

    func setTaskStatus(taskID: UUID, status: TaskStatus) {
        guard var task = tasks.first(where: { $0.id == taskID && !$0.isDeleted }) else { return }
        task.status = status
        if updateTask(task, actionName: "修改任务状态") { setFollowsProgress(false, taskID: taskID) }
    }

    func summaryActivities() throws -> [WorkActivity] { try repository.loadWorkActivities() }

    /// The focus cache is loaded by the date navigation before Today renders.
    /// All completion evidence is cached after persistence, never read by body.
    func todayTaskGroups(date: Date) -> TodayTaskGroups {
        orderedTodayTaskGroups(date: date, focusIDs: focusDate == date.startOfDay ? todayFocusTaskIDs : [])
    }

    private func orderedTodayTaskGroups(date: Date, focusIDs: [UUID]) -> TodayTaskGroups {
        var groups = TodayTaskGroups(tasks: executionTasks(), focusIDs: focusIDs, date: date,
                                     completionEvidence: todayCompletionEvidence)
        groups.active = regularTodayTasks(date: date, tasks: groups.active)
        groups.overdue = regularTodayTasks(date: date, tasks: groups.overdue)
        groups.completed = regularTodayTasks(date: date, tasks: groups.completed)
        return groups
    }

    @discardableResult
    private func refreshTodayCompletionEvidence() -> Bool {
        do {
            todayCompletionEvidence = TodayCompletionEvidence(activities: try repository.loadWorkActivities(),
                                                               localTransitions: localTodayStatusTransitions)
            return true
        } catch {
            // Retain the last good index; an activity read failure does not mean
            // that an already committed task edit failed to save.
            let message = "暂时无法读取任务完成记录，已保留可确认的完成归类，请稍后重新加载。\n" + error.localizedDescription
            if let writeFailureReporter { writeFailureReporter(message) }
            else {
                NSLog("[TodayCompletion] %@", message)
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.messageText = "未能读取完成记录"
                    alert.informativeText = message
                    alert.addButton(withTitle: "知道了")
                    if let window = NSApp.keyWindow { alert.beginSheetModal(for: window) }
                    else { alert.runModal() }
                }
            }
            return false
        }
    }

    private func persistLocalTodayStatusTransitions() {
        todayCompletionEvidence.setLocalTransitions(localTodayStatusTransitions)
        if let data = try? JSONEncoder().encode(localTodayStatusTransitions) {
            statusPreferences.set(data, forKey: Self.localTodayStatusTransitionsKey)
        }
    }

    /// Call only after an explicit local operation has committed. Remote merge
    /// and push receipts share replaceTasks, so they must not create provenance.
    private func recordLocalTodayStatusTransitions(_ updated: [PlannerTask], previous: [PlannerTask]) {
        let before = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = false
        for task in updated {
            guard let old = before[task.id], old.status != task.status else { continue }
            localTodayStatusTransitions[task.id] = TodayLocalStatusTransition(task: task)
            todayCompletionEvidence.recordPersistedTransition(from: old, to: task)
            changed = true
        }
        if changed { persistLocalTodayStatusTransitions() }
    }

    private func removeLocalTodayStatusTransitions(ids: Set<UUID>) {
        guard ids.contains(where: { localTodayStatusTransitions[$0] != nil }) else { return }
        for id in ids { localTodayStatusTransitions.removeValue(forKey: id) }
        persistLocalTodayStatusTransitions()
    }

    // MARK: - Task CRUD

    @discardableResult
    func addTask(_ task: PlannerTask) -> Bool {
        var stamped = task
        // A new row has no server revision yet. It must remain version 1 until
        // the server accepts it; incrementing here would make the next edit use
        // a version the server has never issued.
        stamped.syncStatus = .pendingCreate
        stamp(&stamped)
        normalizeDates(&stamped)
        if stamped.parentTaskID == nil {
            stamped.order = (executionTasks().map(\.order).max() ?? 0) + 10
        } else if stamped.stepOrder == 0, let parentID = stamped.parentTaskID {
            stamped.stepOrder = (tasks.filter { $0.parentTaskID == parentID }.map(\.stepOrder).max() ?? 0) + 10
        }
        stamped = normalizedTaskRelations(for: stamped)

        var changes = [stamped]
        var notice: String?
        var before: [UUID: PlannerTask?] = [stamped.id: nil]
        if let parentID = stamped.parentTaskID,
           let parent = tasks.first(where: { $0.id == parentID }),
           let advanced = advancing(parent, toward: .planning) {
            changes.append(advanced)
            before[parentID] = parent
        }
        guard persistTasks({ try $0.saveTaskChanges(changes, previous: before.values.compactMap { $0 }, reason: "添加任务") }) else { return false }
        recordLocalTodayStatusTransitions(changes, previous: before.values.compactMap { $0 })
        replaceTasks(changes)
        for parent in changes.dropFirst() {
            notice = "已根据子任务安排切换为\(parent.status.rawValue)"
        }
        registerHistory(.init(name: stamped.parentTaskID == nil ? "新建任务" : "新建子任务", before: before,
                              after: Dictionary(uniqueKeysWithValues: changes.map { ($0.id, Optional($0)) })))
        progressNotice = notice
        return true
    }

    @discardableResult
    func updateTask(_ task: PlannerTask, actionName: String = "编辑任务", automaticStatus: Bool = false) -> Bool {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else {
            reportWriteFailure("任务已被删除或更新，请保留草稿并重新加载任务。")
            return false
        }
        let previous = tasks[index]
        var stamped = task
        let manualChange = task.parentTaskID == nil && task.status != previous.status && !automaticStatus
        applyStepTimingTransition(from: previous, to: &stamped)
        stamp(&stamped)
        normalizeDates(&stamped)
        stamped = normalizedTaskRelations(for: stamped)
        var notice: String?
        if !manualChange && task.parentTaskID == nil && task.note != previous.note,
           let advanced = advancing(stamped, toward: .planning) {
            stamped = advanced
            notice = "已根据备注更新切换为规划中"
        }
        var changes = [stamped]
        var old = [previous]
        if let parentID = task.parentTaskID,
           let parent = tasks.first(where: { $0.id == parentID }) {
            let executing = task.status != previous.status && (task.status == .active || task.status == .done)
            let planning = task.note != previous.note
            if let advanced = advancing(parent, toward: executing ? .active : (planning ? .planning : .todo)) {
                changes.append(advanced); old.append(parent)
                notice = "已根据子任务进展切换为\(advanced.status.rawValue)"
            }
        }
        guard persistTasks({ try $0.saveTaskChanges(changes, previous: old, reason: actionName) }) else { return false }
        recordLocalTodayStatusTransitions(changes, previous: old)
        replaceTasks(changes)
        let followedBefore = followsProgress(task.id)
        if manualChange { setFollowsProgress(false, taskID: task.id) }
        registerHistory(.init(name: actionName, before: Dictionary(uniqueKeysWithValues: old.map { ($0.id, Optional($0)) }),
                              after: Dictionary(uniqueKeysWithValues: changes.map { ($0.id, Optional($0)) }),
                              followingBefore: manualChange ? [task.id: followedBefore] : [:],
                              followingAfter: manualChange ? [task.id: false] : [:]))
        progressNotice = notice
        return true
    }

    func startStep(_ step: PlannerTask) {
        guard step.parentTaskID != nil, step.status != .done else { return }
        var updated = step
        updated.status = .active
        if updated.startedAt == nil { updated.startedAt = Date() }
        updateTask(updated, actionName: "开始子任务")
    }

    func completeStep(_ step: PlannerTask) {
        guard step.parentTaskID != nil else { return }
        var updated = step
        updated.status = .done
        updateTask(updated, actionName: "完成子任务")
    }

    func reopenStep(_ step: PlannerTask) {
        guard step.parentTaskID != nil, step.status == .done else { return }
        var updated = step
        updated.status = .todo
        updateTask(updated, actionName: "重新打开子任务")
    }

    // MARK: - Device-local task folders

    func taskFolderURL(for taskID: UUID) -> URL? {
        do {
            return try (repository as? TaskFolderLinkRepository)?.taskFolderURL(for: taskID)
        } catch {
            NSLog("[TaskFolder] 读取任务文件夹失败: \(error.localizedDescription)")
            return nil
        }
    }

    func linkTaskFolder(_ url: URL, to taskID: UUID) throws {
        guard let folderRepository = repository as? TaskFolderLinkRepository else {
            throw TaskFolderLinkError.storageUnavailable
        }
        try folderRepository.saveTaskFolderURL(url, for: taskID)
    }

    func removeTaskFolder(from taskID: UUID) throws {
        guard let folderRepository = repository as? TaskFolderLinkRepository else {
            throw TaskFolderLinkError.storageUnavailable
        }
        try folderRepository.removeTaskFolderURL(for: taskID)
    }

    /// Changes a task's Space / branch. A nil module represents the visible
    /// "未分配分支" column. Drops into a Space also classify previously
    /// unclassified tasks into that Space.
    func moveTask(_ taskID: UUID, within spaceID: UUID, toModuleID moduleID: UUID?) {
        guard let task = tasks.first(where: { $0.id == taskID && !$0.isDeleted && $0.parentTaskID == nil }) else { return }
        guard task.spaceID != spaceID || task.spaceModuleID != moduleID else { return }
        guard moduleID == nil || spaceModules.contains(where: { $0.id == moduleID && $0.spaceID == spaceID && $0.deletedAt == nil }) else { return }
        let destination = moduleID.flatMap { id in spaceModules.first(where: { $0.id == id })?.name } ?? "未分配分支"
        var updated = task
        updated.spaceID = spaceID
        updated.spaceModuleID = moduleID
        updateTask(updated, actionName: "移动任务至「\(destination)」")
    }

    /// 写入层兜底（K1）：归一化起止日期，保证 end >= start。
    /// 倒挂时直接取 end = start（end 当天时分无意义）。
    private func normalizeDates(_ task: inout PlannerTask) {
        if task.end < task.start { task.end = task.start }
    }

    /// Soft-deletes a task. Alias for `moveToTrash` kept for CRUD symmetry.
    func deleteTask(_ task: PlannerTask) {
        moveToTrash(task)
    }

    func reorderTasks(visibleTasks: [PlannerTask], dragging draggedTaskID: UUID, target targetTaskID: UUID) {
        guard draggedTaskID != targetTaskID else { return }

        var reorderedIDs = visibleTasks.map(\.id)
        guard
            let fromIndex = reorderedIDs.firstIndex(of: draggedTaskID),
            let toIndex = reorderedIDs.firstIndex(of: targetTaskID)
        else { return }

        let movedID = reorderedIDs.remove(at: fromIndex)
        reorderedIDs.insert(movedID, at: toIndex)

        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var affected: [PlannerTask] = []
        for (index, taskID) in reorderedIDs.enumerated() {
            guard var task = tasksByID[taskID] else { continue }
            task.order = Double((index + 1) * 10)
            stamp(&task)
            affected.append(task)
        }

        guard persistTasks({ try $0.saveTasks(affected) }) else { return }
        replaceTasks(affected)
    }

    /// Projects the ordinary tasks already filtered by Today. Saved identities
    /// come first; newly visible tasks follow the stable default priority order.
    /// Nothing is persisted while rendering, so hidden/completed/focused tasks
    /// can return to their former position without rewriting other dates.
    func regularTodayTasks(date: Date, tasks: [PlannerTask]) -> [PlannerTask] {
        let key = DateFormatter.plannerDay.string(from: date.startOfDay)
        var rank: [UUID: Int] = [:]
        for id in regularTodayOrders[key] ?? [] where rank[id] == nil {
            rank[id] = rank.count
        }
        return tasks.sorted { lhs, rhs in
            switch (rank[lhs.id], rank[rhs.id]) {
            case let (left?, right?): return left < right
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return Self.regularTodayDefaultOrder(lhs, rhs)
            }
        }
    }

    /// Reorders one visible subset (for example unfinished tasks) in its current
    /// slots, retaining all other identities and dates. This deliberately does
    /// not use reorderTasks: task.order is shared by other pages and sync.
    @discardableResult
    func saveRegularTodayOrder(date: Date, orderedIDs: [UUID], visibleIDs: [UUID]) -> Bool {
        let visibleSet = Set(visibleIDs)
        guard !visibleIDs.isEmpty, visibleSet.count == visibleIDs.count,
              orderedIDs.count == visibleIDs.count, Set(orderedIDs) == visibleSet else { return false }

        let day = date.startOfDay
        let focusIDs: Set<UUID>
        do {
            if let dailyBoardRepository {
                focusIDs = Set(try dailyBoardRepository.fetchDailyPlacements(date: day)
                    .compactMap { UUID(uuidString: $0.taskId) })
            } else {
                focusIDs = focusDate == day ? Set(todayFocusTaskIDs) : []
            }
        } catch {
            NSLog("Failed to validate ordinary Today order: \(error.localizedDescription)")
            return false
        }
        let groups = orderedTodayTaskGroups(date: day, focusIDs: Array(focusIDs))
        let eligibleIDs = Set((groups.active + groups.overdue + groups.completed).map(\.id))
        let eligible = executionTasks().filter { eligibleIDs.contains($0.id) }
            .sorted { Self.regularTodayDefaultOrder($0, $1) }
        guard visibleSet.isSubset(of: Set(eligible.map(\.id))) else { return false }

        let key = DateFormatter.plannerDay.string(from: day)
        var seen: Set<UUID> = []
        var combined = ((regularTodayOrders[key] ?? []) + eligible.map(\.id))
            .filter { seen.insert($0).inserted }
        var replacementIndex = 0
        for index in combined.indices where visibleSet.contains(combined[index]) {
            combined[index] = orderedIDs[replacementIndex]
            replacementIndex += 1
        }
        guard replacementIndex == orderedIDs.count else { return false }
        guard combined != regularTodayOrders[key] else { return true }
        var updated = regularTodayOrders
        updated[key] = combined
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        statusPreferences.set(data, forKey: Self.regularTodayOrderKey)
        regularTodayOrders = updated
        regularTodayOrderRevision &+= 1
        return true
    }

    private static func regularTodayDefaultOrder(_ lhs: PlannerTask, _ rhs: PlannerTask) -> Bool {
        func priorityRank(_ priority: TaskPriority) -> Int {
            switch priority {
            case .high: return 0
            case .medium: return 1
            case .low: return 2
            }
        }
        // Swift's stable sort preserves the existing execution-task order for
        // equal priorities; introducing another tie-break changes untouched days.
        return priorityRank(lhs.priority) < priorityRank(rhs.priority)
    }

    /// 对同一父任务下的子任务重新排序。重排后的 stepOrder 使用间隔值，便于
    /// 后续插入；全部受影响子任务作为一个批次落库，确保同步端看到完整顺序。
    func reorderSteps(
        parentID: UUID,
        dragging draggedStepID: UUID,
        target targetStepID: UUID,
        placingAfterTarget: Bool
    ) {
        guard draggedStepID != targetStepID else { return }

        let currentSteps = steps(forParentID: parentID)
        var orderedIDs = currentSteps.map(\.id)
        guard
            let fromIndex = orderedIDs.firstIndex(of: draggedStepID)
        else { return }

        let movedID = orderedIDs.remove(at: fromIndex)
        guard let targetIndex = orderedIDs.firstIndex(of: targetStepID) else { return }
        let insertionIndex = targetIndex + (placingAfterTarget ? 1 : 0)
        orderedIDs.insert(movedID, at: insertionIndex)

        let previous = Dictionary(uniqueKeysWithValues: currentSteps.map { ($0.id, Optional($0)) })
        var updatedSteps: [PlannerTask] = []
        for (index, stepID) in orderedIDs.enumerated() {
            guard let original = currentSteps.first(where: { $0.id == stepID }) else { continue }
            var updated = original
            updated.stepOrder = Double((index + 1) * 10)
            stamp(&updated)
            updated = normalizedTaskRelations(for: updated)
            updatedSteps.append(updated)
        }

        guard persistTasks({ try $0.saveTasks(updatedSteps) }) else { return }
        replaceTasks(updatedSteps)
        registerHistory(.init(
            name: "调整子任务顺序",
            before: previous,
            after: Dictionary(uniqueKeysWithValues: updatedSteps.map { ($0.id, Optional($0)) })
        ))
    }

    func moveToTrash(_ task: PlannerTask) {
        guard tasks.contains(where: { $0.id == task.id }) else { return }
        let now = Date()
        let affectedIDs = Set([task.id] + tasks
            .filter { $0.parentTaskID == task.id && !$0.isDeleted }
            .map(\.id))
        let previous = Dictionary(uniqueKeysWithValues: tasks.filter { affectedIDs.contains($0.id) }.map { ($0.id, Optional($0)) })
        var updated = tasks.filter { affectedIDs.contains($0.id) }
        for itemIndex in updated.indices {
            updated[itemIndex].deletedAt = now
            updated[itemIndex].syncStatus = .pendingDelete
            stamp(&updated[itemIndex])
        }
        guard persistTasks({ repository in
            for item in previous.values.compactMap({ $0 }) {
                try repository.saveTaskRevision(item, reason: "移入回收站")
            }
            try repository.saveTasks(updated)
        }) else { return }
        replaceTasks(updated)
        registerHistory(.init(name: task.parentTaskID == nil ? "移入回收站" : "移除子任务", before: previous, after: Dictionary(uniqueKeysWithValues: updated.map { ($0.id, Optional($0)) })))
    }

    func restore(_ task: PlannerTask) {
        guard tasks.contains(where: { $0.id == task.id }) else { return }
        // Steps are an inseparable part of their parent in the UI. Restoring a
        // parent therefore restores its deleted direct steps in the same SQLite
        // transaction, preventing invisible active children.
        let affectedIDs = Set([task.id] + tasks
            .filter { $0.parentTaskID == task.id && $0.isDeleted }
            .map(\.id))
        let previous = Dictionary(uniqueKeysWithValues: tasks.filter { affectedIDs.contains($0.id) }.map { ($0.id, Optional($0)) })
        var updated = tasks.filter { affectedIDs.contains($0.id) }
        for itemIndex in updated.indices {
            updated[itemIndex].deletedAt = nil
            stamp(&updated[itemIndex])
        }
        guard persistTasks({ repository in
            for item in previous.values.compactMap({ $0 }) {
                try repository.saveTaskRevision(item, reason: "恢复任务")
            }
            try repository.saveTasks(updated)
        }) else { return }
        replaceTasks(updated)
        registerHistory(.init(name: task.parentTaskID == nil ? "恢复任务" : "恢复子任务", before: previous, after: Dictionary(uniqueKeysWithValues: updated.map { ($0.id, Optional($0)) })))
    }

    var canUndo: Bool { !undoHistory.isEmpty }
    var canRedo: Bool { !redoHistory.isEmpty }

    private var activeTextEditor: NSTextView? {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable else { return nil }
        return editor
    }
    var isEditingText: Bool { activeTextEditor != nil }
    var canUndoFromInterface: Bool {
        if let editor = activeTextEditor { return editor.undoManager?.canUndo ?? false }; return canUndo
    }
    var canRedoFromInterface: Bool {
        if let editor = activeTextEditor { return editor.undoManager?.canRedo ?? false }; return canRedo
    }
    func undoFromInterface() {
        if let editor = activeTextEditor { editor.undoManager?.undo() }
        else { undoLastOperation() }
    }
    func redoFromInterface() {
        if let editor = activeTextEditor { editor.undoManager?.redo() }
        else { redoLastOperation() }
    }

    func undoLastOperation() {
        guard let entry = undoHistory.last, applyHistory(entry.before) else { return }
        restoreFollowing(entry.followingBefore)
        progressNotice = nil
        undoHistory.removeLast()
        redoHistory.append(entry)
        refreshHistoryLabels()
    }

    func redoLastOperation() {
        guard let entry = redoHistory.last, applyHistory(entry.after) else { return }
        restoreFollowing(entry.followingAfter)
        progressNotice = nil
        redoHistory.removeLast()
        undoHistory.append(entry)
        refreshHistoryLabels()
    }

    func permanentlyDelete(_ task: PlannerTask) {
        let affectedIDs = Set([task.id] + tasks.filter { $0.parentTaskID == task.id }.map(\.id))
        guard persistTasks({ try $0.permanentlyDeleteTasks(ids: affectedIDs) }) else { return }
        removeLocalTodayStatusTransitions(ids: affectedIDs)
        tasks.removeAll { affectedIDs.contains($0.id) }
    }

    /// 单任务/小批量增量写库。绝不在失败时用内存快照覆盖整库：那会在
    /// 多进程或外部同步变更后丢失数据。失败后重新读取持久化状态。
    @discardableResult
    private func persistTasks(_ write: (PlannerRepository) throws -> Void) -> Bool {
        do {
            createDailySafetyBackupIfNeeded()
            try write(repository)
            refreshDatabaseChangeToken()
            return true
        } catch {
            reportWriteFailure(error.localizedDescription)
            NSLog("Incremental task save failed; preserving database and reloading: \(String(reflecting: error))")
            load()
            refreshDatabaseChangeToken()
            return false
        }
    }

    private func reportWriteFailure(_ message: String) {
        if let writeFailureReporter { writeFailureReporter(message); return }
        NSLog("[PlannerWrite] %@", message)
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "未能保存修改"
            alert.informativeText = "修改没有成功写入。请保留草稿，排除存储问题后重试。\n" + message
            alert.addButton(withTitle: "知道了")
            if let window = NSApp.keyWindow {
                alert.beginSheetModal(for: window)
            } else {
                alert.runModal()
            }
        }
    }

    /// Frequent writes do not create frequent files: the backup service returns
    /// early once today's automatic snapshot already exists.
    private func createDailySafetyBackupIfNeeded() {
        guard AppSettings.automaticDailyBackup, let safetyBackupService else { return }
        let result = safetyBackupService.createDailyBackupIfNeeded(keepLatest: AppSettings.backupRetentionCount)
        if result.status == .failed {
            NSLog("[PlannerBackup] Daily safety checkpoint failed: \(result.message)")
        }
    }

    // MARK: - Session Undo / Redo

    private struct TaskHistoryEntry {
        let name: String
        /// `nil` means the task did not exist at that point in history.
        let before: [UUID: PlannerTask?]
        let after: [UUID: PlannerTask?]
        var followingBefore: [UUID: Bool] = [:]
        var followingAfter: [UUID: Bool] = [:]
    }

    private func registerHistory(_ entry: TaskHistoryEntry) {
        progressNotice = nil
        undoHistory.append(entry)
        if undoHistory.count > historyLimit { undoHistory.removeFirst() }
        redoHistory.removeAll()
        refreshHistoryLabels()
    }

    private func restoreFollowing(_ values: [UUID: Bool]) {
        for (id, enabled) in values {
            if enabled { manualStatusIDs.remove(id.uuidString) }
            else { manualStatusIDs.insert(id.uuidString) }
        }
        statusPreferences.set(Array(manualStatusIDs), forKey: "seqra.manualStatusIDs")
    }

    private func refreshHistoryLabels() {
        undoActionName = undoHistory.last?.name
        redoActionName = redoHistory.last?.name
    }

    /// Applies a task-only snapshot without registering a new action. Every
    /// restored task is stamped as a fresh local update, preserving the normal
    /// SQLite and LAN-sync versioning contract.
    @discardableResult
    private func applyHistory(_ snapshot: [UUID: PlannerTask?]) -> Bool {
        let removals = Set(snapshot.compactMap { id, task in task == nil ? id : nil })
        var saved: [PlannerTask] = []
        for (_, savedTask) in snapshot {
            guard var task = savedTask else { continue }
            stamp(&task)
            normalizeDates(&task)
            saved.append(task)
        }

        do {
            if !removals.isEmpty { try repository.permanentlyDeleteTasks(ids: removals) }
            if !saved.isEmpty { try repository.saveTasks(saved) }
            recordLocalTodayStatusTransitions(saved, previous: tasks)
            removeLocalTodayStatusTransitions(ids: removals)
            replaceTasks(saved, removing: removals)
            refreshDatabaseChangeToken()
            return true
        } catch {
            NSLog("History action failed; reloading persisted state: \(String(reflecting: error))")
            load()
            refreshDatabaseChangeToken()
            return false
        }
    }

    // MARK: - Space / Module Management

    @discardableResult
    func addSpace(name: String, description: String? = nil, color: String? = nil, icon: String = "folder") -> ProjectRecord? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let now = Date()
        let space = ProjectRecord(
            id: UUID(),
            name: trimmed,
            description: description,
            color: color,
            icon: icon,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )

        do {
            try repository.saveSpace(space)
            spaces.append(space)
            pendingSpaceIDs.insert(space.id)
            persistPendingWorkspaceSync()
            if currentSpaceID == nil {
                currentSpaceID = space.id
            }
            refreshDatabaseChangeToken()
            return space
        } catch {
            NSLog("Failed to add space: \(error.localizedDescription)")
            return nil
        }
    }

    /// 重命名 Space。
    func renameSpace(_ id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = spaces.firstIndex(where: { $0.id == id }) else { return }

        var updated = spaces[index]
        updated.name = trimmed
        updated.updatedAt = Date()
        do {
            try repository.saveSpace(updated)
            spaces[index] = updated
            pendingSpaceIDs.insert(id)
            persistPendingWorkspaceSync()
            refreshDatabaseChangeToken()
        } catch {
            NSLog("Failed to rename space: \(error.localizedDescription)")
        }
    }

    /// 删除 Space（软删，遵循 repository deleted_at 惯例）：
    /// 其下任务改为"暂不分类"（spaceID 置 nil、分支关联解除），其下分支一并软删。
    func deleteSpace(_ id: UUID) {
        guard let index = spaces.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()

        var deletedSpace = spaces[index]
        deletedSpace.deletedAt = now
        deletedSpace.updatedAt = now

        let deletedModules = spaceModules
            .filter { $0.spaceID == id && $0.deletedAt == nil }
            .map { module -> SpaceModuleRecord in
                var updated = module
                updated.deletedAt = now
                updated.updatedAt = now
                return updated
            }

        let affectedTasks = tasks
            .filter { $0.spaceID == id }
            .map { task -> PlannerTask in
                var updated = task
                updated.spaceID = nil
                updated.spaceModuleID = nil
                stamp(&updated)
                return updated
            }

        do {
            try repository.saveWorkspaceChanges(
                spaces: [deletedSpace],
                spaceModules: deletedModules,
                tasks: affectedTasks
            )
            spaces[index] = deletedSpace
            pendingSpaceIDs.insert(id)
            pendingModuleIDs.formUnion(deletedModules.map(\.id))
            persistPendingWorkspaceSync()
            replaceSpaceModules(deletedModules)
            replaceTasks(affectedTasks)
            refreshDatabaseChangeToken()
            normalizeWorkspaceSelection()
        } catch {
            NSLog("Failed to delete space: \(error.localizedDescription)")
        }
    }

    /// 重命名分支（Space Module）。
    func renameSpaceModule(_ id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = spaceModules.firstIndex(where: { $0.id == id }) else { return }

        var updated = spaceModules[index]
        updated.name = trimmed
        updated.updatedAt = Date()
        do {
            try repository.saveSpaceModule(updated)
            spaceModules[index] = updated
            pendingModuleIDs.insert(id)
            persistPendingWorkspaceSync()
            refreshDatabaseChangeToken()
        } catch {
            NSLog("Failed to rename space module: \(error.localizedDescription)")
        }
    }

    /// 删除分支（软删）：其下任务 moduleID 置 nil（保留 Space 归属）。
    func deleteSpaceModule(_ id: UUID) {
        guard let index = spaceModules.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()

        var deletedModule = spaceModules[index]
        deletedModule.deletedAt = now
        deletedModule.updatedAt = now

        let affectedTasks = tasks
            .filter { $0.spaceModuleID == id }
            .map { task -> PlannerTask in
                var updated = task
                updated.spaceModuleID = nil
                stamp(&updated)
                return updated
            }

        do {
            try repository.saveWorkspaceChanges(
                spaces: [],
                spaceModules: [deletedModule],
                tasks: affectedTasks
            )
            spaceModules[index] = deletedModule
            pendingModuleIDs.insert(id)
            persistPendingWorkspaceSync()
            replaceTasks(affectedTasks)
            refreshDatabaseChangeToken()
        } catch {
            NSLog("Failed to delete space module: \(error.localizedDescription)")
        }
    }

    @discardableResult
    func addSpaceModule(name: String, to spaceID: UUID) -> SpaceModuleRecord? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let now = Date()
        let siblings = spaceModules.filter { $0.spaceID == spaceID && $0.deletedAt == nil }
        let nextOrder = (siblings.map(\.sortOrder).max() ?? 0) + 10
        let module = SpaceModuleRecord(
            id: UUID(),
            spaceID: spaceID,
            name: trimmed,
            sortOrder: nextOrder,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )

        do {
            try repository.saveSpaceModule(module)
            spaceModules.append(module)
            pendingModuleIDs.insert(module.id)
            persistPendingWorkspaceSync()
            refreshDatabaseChangeToken()
            return module
        } catch {
            NSLog("Failed to add space module: \(error.localizedDescription)")
            return nil
        }
    }

    /// Merges Space and Space Module records pulled from a sync server into
    /// the local workspace. Last-writer-wins by `updatedAt`; unknown records
    /// are inserted as-is.
    func mergeRemoteWorkspace(
        spaces remoteSpaces: [ProjectRecord],
        spaceModules remoteModules: [SpaceModuleRecord]
    ) {
        let spacesToMerge = remoteSpaces.filter { remote in
            guard !rejectedSpaceIDs.contains(remote.id), !pendingSpaceIDs.contains(remote.id) else { return false }
            guard let local = spaces.first(where: { $0.id == remote.id }) else { return true }
            return remote.updatedAt > local.updatedAt
        }
        let modulesToMerge = remoteModules.filter { remote in
            guard !rejectedModuleIDs.contains(remote.id), !pendingModuleIDs.contains(remote.id) else { return false }
            guard let local = spaceModules.first(where: { $0.id == remote.id }) else { return true }
            return remote.updatedAt > local.updatedAt
        }
        guard !spacesToMerge.isEmpty || !modulesToMerge.isEmpty else { return }
        do {
            try repository.saveWorkspaceChanges(spaces: spacesToMerge, spaceModules: modulesToMerge, tasks: [])
            replaceSpaces(spacesToMerge)
            replaceSpaceModules(modulesToMerge)
            normalizeWorkspaceSelection()
            refreshDatabaseChangeToken()
        } catch {
            reportWriteFailure("同步空间写入失败：" + error.localizedDescription)
        }
    }

    /// Apply a successfully persisted subset without exposing an intermediate
    /// half-updated workspace to SwiftUI.
    private func replaceTasks(_ updated: [PlannerTask], removing removedIDs: Set<UUID> = []) {
        guard !updated.isEmpty || !removedIDs.isEmpty else { return }
        var next = removedIDs.isEmpty ? tasks : tasks.filter { !removedIDs.contains($0.id) }
        var indices = Dictionary(next.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        for task in updated {
            if let index = indices[task.id] {
                next[index] = task
            } else {
                indices[task.id] = next.count
                next.append(task)
            }
        }
        // Status evidence changes only on status/identity changes. Reordering
        // and note edits must not scan the activity history on every keystroke.
        let previousByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if !removedIDs.isEmpty || updated.contains(where: { previousByID[$0.id]?.status != $0.status }) {
            if !refreshTodayCompletionEvidence() {
                for task in updated {
                    if let previous = previousByID[task.id] {
                        todayCompletionEvidence.recordPersistedTransition(from: previous, to: task)
                    }
                }
            }
        }
        // Publish once after persistence, so one batch rebuilds the full task
        // indexes once and observers never receive intermediate task arrays.
        tasks = next
    }

    private func replaceSpaces(_ updated: [ProjectRecord]) {
        for space in updated {
            if let index = spaces.firstIndex(where: { $0.id == space.id }) {
                spaces[index] = space
            } else {
                spaces.append(space)
            }
        }
    }

    private func replaceSpaceModules(_ updated: [SpaceModuleRecord]) {
        for module in updated {
            if let index = spaceModules.firstIndex(where: { $0.id == module.id }) {
                spaceModules[index] = module
            } else {
                spaceModules.append(module)
            }
        }
    }

    private func normalizedTaskRelations(
        for task: PlannerTask,
        parentLookup: (UUID) -> PlannerTask? = { _ in nil }
    ) -> PlannerTask {
        var normalized = task

        if let moduleID = normalized.spaceModuleID,
           let module = spaceModules.first(where: { $0.id == moduleID && $0.deletedAt == nil }) {
            normalized.spaceID = module.spaceID
        } else if normalized.spaceModuleID != nil {
            normalized.spaceModuleID = nil
        }

        if let parentID = normalized.parentTaskID,
           let parent = parentLookup(parentID) ?? tasks.first(where: { $0.id == parentID && !$0.isDeleted }) {
            normalized.spaceID = parent.spaceID
            normalized.spaceModuleID = parent.spaceModuleID
        }

        return normalized
    }

    /// Applies a server-authoritative task snapshot without touching the
    /// device-local folder-link table. Pending local edits are deliberately
    /// retained so the server can reject them through optimistic locking rather
    /// than a pull silently overwriting work made on this Mac.
    func mergeRemoteTasks(_ remoteTasks: [PlannerTask]) {
        var changed: [PlannerTask] = []
        let localByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let remoteByID = Dictionary(remoteTasks.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })

        for remote in remoteTasks {
            if let local = localByID[remote.id], local.syncStatus != .synced {
                continue
            }
            let remoteWithLocalTiming = preservingLocalStepTiming(remote, local: localByID[remote.id])
            changed.append(normalizedTaskRelations(for: remoteWithLocalTiming, parentLookup: { parentID in
                remoteByID[parentID] ?? localByID[parentID]
            }))
        }

        guard !changed.isEmpty, persistTasks({ try $0.saveTasks(changed) }) else { return }
        replaceTasks(changed)
    }

    /// Replaces local task revisions with the versions accepted by the server
    /// and marks stale edits as explicit conflicts. This keeps `version` as the
    /// last server-issued optimistic-lock token rather than a local counter.
    func applySyncPushResult(_ result: SyncPushResultDTO, sent: WorkspacePushSnapshot? = nil) throws {
        var changed: [PlannerTask] = []
        var acceptedSpaces: [ProjectRecord] = []
        var acceptedModules: [SpaceModuleRecord] = []
        var remainingPendingSpaces = pendingSpaceIDs
        var remainingPendingModules = pendingModuleIDs
        let acceptedByID = Dictionary(try result.accepted.compactMap { item -> (UUID, PlannerTask)? in
            guard let task = try item.task?.toPlannerTaskSkippingInvalidID() else { return nil }
            return (task.id, task)
        }, uniquingKeysWith: { _, latest in latest })

        for item in result.accepted {
            guard let remote = try item.task?.toPlannerTaskSkippingInvalidID(), let local = tasks.first(where: { $0.id == remote.id }) else { continue }
            if let sentTask = sent?.tasks[remote.id], local != sentTask {
                var newerLocal = local
                newerLocal.version = remote.version
                newerLocal.syncStatus = newerLocal.isDeleted ? .pendingDelete : .pendingUpdate
                changed.append(newerLocal)
                continue
            }
            let remoteWithLocalTiming = preservingLocalStepTiming(remote, local: local)
            changed.append(normalizedTaskRelations(for: remoteWithLocalTiming, parentLookup: { parentID in
                acceptedByID[parentID] ?? tasks.first(where: { $0.id == parentID && !$0.isDeleted })
            }))
        }
        for item in result.rejected where item.reason == "version_conflict" {
            guard let id = UUID(uuidString: item.id), var local = tasks.first(where: { $0.id == id }) else { continue }
            local.syncStatus = .conflict
            if let serverVersion = item.serverVersion { local.version = serverVersion }
            changed.append(local)
        }
        do {
            for item in result.spaceAccepted ?? [] {
                guard let rawID = item.id, let id = UUID(uuidString: rawID), let version = item.version, version > 0 else {
                    throw CocoaError(.coderInvalidValue, userInfo: [NSLocalizedDescriptionKey: "空间同步回执缺少有效标识或版本"])
                }
                guard var local = spaces.first(where: { $0.id == id }) else { continue }
                if let sentSpace = sent?.spaces[id], local != sentSpace {
                    remainingPendingSpaces.insert(id)
                } else {
                    remainingPendingSpaces.remove(id)
                }
                local.version = version
                acceptedSpaces.append(local)
            }
            for item in result.moduleAccepted ?? [] {
                guard let rawID = item.id, let id = UUID(uuidString: rawID), let version = item.version, version > 0 else {
                    throw CocoaError(.coderInvalidValue, userInfo: [NSLocalizedDescriptionKey: "分支同步回执缺少有效标识或版本"])
                }
                guard var local = spaceModules.first(where: { $0.id == id }) else { continue }
                if let sentModule = sent?.spaceModules[id], local != sentModule {
                    remainingPendingModules.insert(id)
                } else {
                    remainingPendingModules.remove(id)
                }
                local.version = version
                acceptedModules.append(local)
            }
            if !changed.isEmpty || !acceptedSpaces.isEmpty || !acceptedModules.isEmpty {
                try repository.saveWorkspaceChanges(spaces: acceptedSpaces, spaceModules: acceptedModules, tasks: changed)
                replaceTasks(changed)
                replaceSpaces(acceptedSpaces)
                replaceSpaceModules(acceptedModules)
                refreshDatabaseChangeToken()
            }
            pendingSpaceIDs = remainingPendingSpaces
            pendingModuleIDs = remainingPendingModules
            persistPendingWorkspaceSync()
            rejectedSpaceIDs.subtract(acceptedSpaces.map(\.id))
            rejectedModuleIDs.subtract(acceptedModules.map(\.id))
            rejectedSpaceIDs.formUnion((result.spaceRejected ?? []).compactMap { $0.id.flatMap(UUID.init(uuidString:)) })
            rejectedModuleIDs.formUnion((result.moduleRejected ?? []).compactMap { $0.id.flatMap(UUID.init(uuidString:)) })
            statusPreferences.set(rejectedSpaceIDs.map(\.uuidString), forKey: "seqra.sync.rejectedSpaceIDs")
            statusPreferences.set(rejectedModuleIDs.map(\.uuidString), forKey: "seqra.sync.rejectedModuleIDs")
        } catch {
            reportWriteFailure("同步回执保存失败：" + error.localizedDescription)
            throw error
        }
    }

    func mergeRemoteDailyFocus(_ placements: [DailyTaskPlacement]) {
        guard let dailyBoardRepository else { return }
        do {
            try dailyBoardRepository.mergeRemoteDailyPlacements(placements)
            loadTodayFocus(date: focusDate)
        } catch {
            NSLog("[PlannerSync] Failed to merge daily focus: \(error.localizedDescription)")
        }
    }

    // MARK: - Today Focus (P0-4)

    /// 当前今日重点所对应的日期（随 loadTodayFocus 更新，供数据刷新时按原日期重载）。
    private(set) var focusDate: Date = Date().startOfDay

    /// 从 daily_task_placements 表加载指定日期的今日重点。
    func loadTodayFocus(date: Date = Date()) {
        focusDate = date.startOfDay
        guard let dailyBoardRepository else {
            todayFocusTaskIDs = []
            return
        }
        do {
            let placements = try dailyBoardRepository.fetchDailyPlacements(date: date)
            todayFocusTaskIDs = placements.compactMap { UUID(uuidString: $0.taskId) }
        } catch {
            NSLog("Failed to load today focus: \(error.localizedDescription)")
            todayFocusTaskIDs = []
        }
    }

    func isFocus(_ taskID: UUID) -> Bool {
        todayFocusTaskIDs.contains(taskID)
    }

    /// 设为 / 取消今日重点，写入 daily_task_placements 表。
    func toggleFocus(taskID: UUID, date: Date) {
        guard let dailyBoardRepository else { return }
        do {
            if isFocus(taskID) {
                try dailyBoardRepository.removeTaskFromDailyBoard(taskId: taskID.uuidString, date: date)
            } else {
                try dailyBoardRepository.addTaskToDailyBoard(taskId: taskID.uuidString, date: date)
            }
        } catch {
            // 重复添加等幂等冲突视为成功，仅记录日志。
            NSLog("Failed to toggle today focus: \(error.localizedDescription)")
        }
        loadTodayFocus(date: date)
    }

    /// 对当前日期的今日重点重新排序。排序只改变 daily_task_placements 的
    /// sort_order，不改变任务本身的 order，因此不会影响任务页和空间页的顺序。
    func reorderTodayFocus(
        date: Date = Date(),
        dragging draggedTaskID: UUID,
        target targetTaskID: UUID,
        placingAfterTarget: Bool
    ) {
        guard let dailyBoardRepository, draggedTaskID != targetTaskID else { return }

        var orderedIDs = todayFocusTaskIDs
        guard let fromIndex = orderedIDs.firstIndex(of: draggedTaskID) else { return }
        let movedID = orderedIDs.remove(at: fromIndex)
        guard let targetIndex = orderedIDs.firstIndex(of: targetTaskID) else { return }

        let insertionIndex = targetIndex + (placingAfterTarget ? 1 : 0)
        orderedIDs.insert(movedID, at: min(insertionIndex, orderedIDs.count))
        guard orderedIDs != todayFocusTaskIDs else { return }

        do {
            try dailyBoardRepository.updateDailyOrder(
                date: date,
                orderedTaskIds: orderedIDs.map(\.uuidString)
            )
            todayFocusTaskIDs = orderedIDs
        } catch {
            NSLog("Failed to reorder today focus: \(error.localizedDescription)")
            // 失败时以数据库为准，避免 UI 留下未持久化的顺序。
            loadTodayFocus(date: date)
        }
    }

    /// Adds the previous calendar day's unfinished Focus tasks to the target
    /// date. Current selections are preserved, duplicates are skipped, and the
    /// inherited tasks retain their previous-day order.
    func inheritPreviousDayFocus(to targetDate: Date) -> DailyFocusInheritanceResult {
        guard let dailyBoardRepository else {
            return .failed(message: "重点任务存储暂不可用")
        }
        guard let sourceDate = Calendar.planner.date(
            byAdding: .day,
            value: -1,
            to: targetDate.startOfDay
        ) else {
            return .failed(message: "无法读取前一天的日期")
        }

        do {
            let sourcePlacements = try dailyBoardRepository.fetchDailyPlacements(date: sourceDate)
            let taskByID = Dictionary(uniqueKeysWithValues: executionTasks().map { ($0.id, $0) })
            let eligibleSourceIDs = sourcePlacements.compactMap { placement -> UUID? in
                guard let taskID = UUID(uuidString: placement.taskId),
                      let task = taskByID[taskID],
                      task.status != .done
                else { return nil }
                return taskID
            }
            guard !eligibleSourceIDs.isEmpty else { return .nothingToInherit }

            let currentIDs = Set(
                try dailyBoardRepository.fetchDailyPlacements(date: targetDate)
                    .compactMap { UUID(uuidString: $0.taskId) }
            )
            let inheritedIDs = eligibleSourceIDs.filter { !currentIDs.contains($0) }
            guard !inheritedIDs.isEmpty else { return .alreadyInherited }

            try dailyBoardRepository.addTasksToDailyBoard(
                taskIds: inheritedIDs.map(\.uuidString),
                date: targetDate
            )
            loadTodayFocus(date: targetDate)
            return .inherited(count: inheritedIDs.count)
        } catch {
            NSLog("Failed to inherit previous daily focus: \(error.localizedDescription)")
            loadTodayFocus(date: targetDate)
            return .failed(message: "继承失败，请稍后重试")
        }
    }

    // MARK: - Cycle Queries

    /// 自然周期派生（P0-3）：统计统一走 DateInterval，且只统计执行任务（过滤子任务）。
    func cycleStats(for cycle: CycleRecord) -> (total: Int, done: Int, overdue: Int) {
        cycleStats(in: DateInterval(start: cycle.startDate.startOfDay, end: cycle.endDate.startOfDay))
    }

    /// 给定日期范围内的执行任务（parentTaskID == nil），未删除。
    func tasks(in interval: DateInterval) -> [PlannerTask] {
        let range = interval.start.startOfDay...interval.end.startOfDay
        return tasks.filter { !$0.isDeleted && isExecutionTask($0) && taskOverlaps($0, range: range) }
    }

    /// 给定日期范围的周期统计（过滤子任务）。
    func cycleStats(in interval: DateInterval) -> (total: Int, done: Int, overdue: Int) {
        let related = tasks(in: interval)
        let done = related.filter { $0.status == .done }.count
        let today = Date().startOfDay
        let overdue = related.filter { $0.status != .done && $0.end.startOfDay < today }.count
        return (related.count, done, overdue)
    }

    /// 上一期同一范围的统计（用于"较上周 ±x%"等趋势对比）。
    func cycleStats(mode: CycleMode, anchor: Date) -> (current: (total: Int, done: Int, overdue: Int), previous: (total: Int, done: Int, overdue: Int)) {
        let derived = CycleDerivation.derive(mode: mode, anchor: anchor)
        let previous = CycleDerivation.derive(mode: mode, anchor: derived.previousAnchor)
        return (cycleStats(in: derived.interval), cycleStats(in: previous.interval))
    }

    // MARK: - Task Filtering (2.0)

    /// 指定 Space 下的所有未删除任务。
    func tasks(in space: ProjectRecord) -> [PlannerTask] {
        tasks.filter { !$0.isDeleted && $0.spaceID == space.id }
    }

    /// 指定 Space Module 下的所有未删除任务。
    func tasks(in module: SpaceModuleRecord) -> [PlannerTask] {
        tasks.filter { !$0.isDeleted && $0.spaceModuleID == module.id }
    }

    /// 指定 Cycle 日期范围内的所有未删除任务。
    func tasks(in cycle: CycleRecord) -> [PlannerTask] {
        let range = cycle.startDate.startOfDay...cycle.endDate.startOfDay
        return tasks.filter { !$0.isDeleted && taskOverlaps($0, range: range) }
    }

    /// Space 级别统计。
    func spaceStats(for space: ProjectRecord) -> (total: Int, active: Int, done: Int) {
        let ts = tasks(in: space).filter(isExecutionTask)
        return (ts.count, ts.filter { $0.status == .active }.count, ts.filter { $0.status == .done }.count)
    }

    // MARK: - Execution / Step Helpers

    /// Task 是唯一执行对象；Task Step 是子任务，不进入任务列表。
    func isExecutionTask(_ task: PlannerTask) -> Bool {
        task.parentTaskID == nil
    }

    func executionTasks(from source: [PlannerTask]? = nil) -> [PlannerTask] {
        guard let source else { return executionTasksIndex }
        return source.filter(isExecutionTask)
    }

    func executionTasks(inSpace spaceID: UUID) -> [PlannerTask] {
        executionTasksBySpaceID[spaceID] ?? []
    }

    func executionTasks(inModule moduleID: UUID) -> [PlannerTask] {
        executionTasksByModuleID[moduleID] ?? []
    }

    func unclassifiedExecutionTasks() -> [PlannerTask] {
        unclassifiedExecutionTasksIndex
    }

    /// 子任务（Task Step）列表。
    func steps(for task: PlannerTask) -> [PlannerTask] {
        steps(forParentID: task.id)
    }

    private func steps(forParentID parentID: UUID) -> [PlannerTask] {
        tasks.filter { !$0.isDeleted && $0.parentTaskID == parentID }
            .sorted { lhs, rhs in
                if lhs.stepOrder != rhs.stepOrder { return lhs.stepOrder < rhs.stepOrder }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
    }

    func stepProgress(for task: PlannerTask) -> (completed: Int, total: Int) {
        let s = steps(for: task)
        return (s.filter { $0.status == .done }.count, s.count)
    }


    // MARK: - Date Ranges

    func range(for mode: PlannerViewMode, anchor: Date) -> ClosedRange<Date> {
        let calendar = Calendar.planner
        let start: Date
        let end: Date

        switch mode {
        case .week:
            let weekday = calendar.component(.weekday, from: anchor)
            let delta = (weekday + 5) % 7
            start = calendar.date(byAdding: .day, value: -delta, to: anchor.startOfDay) ?? anchor.startOfDay
            end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        case .month:
            let components = calendar.dateComponents([.year, .month], from: anchor)
            start = calendar.date(from: components) ?? anchor.startOfDay
            end = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? start
        case .quarter:
            let year = calendar.component(.year, from: anchor)
            let month = calendar.component(.month, from: anchor)
            let quarterStartMonth = ((month - 1) / 3) * 3 + 1
            start = calendar.date(from: DateComponents(year: year, month: quarterStartMonth, day: 1)) ?? anchor.startOfDay
            end = calendar.date(byAdding: DateComponents(month: 3, day: -1), to: start) ?? start
        case .all:
            start = calendar.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? anchor.startOfDay
            end = calendar.date(from: DateComponents(year: 2100, month: 12, day: 31)) ?? anchor.startOfDay
        }

        return start.startOfDay...end.startOfDay
    }

    func dateLabel(_ date: Date) -> String {
        DateFormatter.plannerDay.string(from: date)
    }

    func shortDateLabel(_ date: Date) -> String {
        DateFormatter.plannerShortDay.string(from: date)
    }

    func taskOverlaps(_ task: PlannerTask, range: ClosedRange<Date>) -> Bool {
        task.start.startOfDay <= range.upperBound && task.end.startOfDay >= range.lowerBound
    }

    // MARK: - Task Queries

    /// Resolves the Space Module display name for a task, or "" when unset.
    func moduleName(for task: PlannerTask) -> String {
        guard let moduleID = task.spaceModuleID else { return "" }
        return spaceModules.first { $0.id == moduleID }?.name ?? ""
    }

    // MARK: - Persistence

    private func load() {
        do {
            let loadedTasks = try repository.loadTasks()
            let loadedSpaces = try repository.loadSpaces()
            let loadedModules = try repository.loadSpaceModules(spaceID: nil)
            let loadedCycles = try repository.loadCycles(spaceID: nil)
            removeLocalTodayStatusTransitions(ids: Set(localTodayStatusTransitions.keys).subtracting(loadedTasks.map(\.id)))
            refreshTodayCompletionEvidence()
            tasks = loadedTasks
            spaces = loadedSpaces
            spaceModules = loadedModules
            cycles = loadedCycles
        } catch {
            // A malformed date must not publish a partial or empty snapshot.
            reportWriteFailure("无法读取排期数据，已保留现有内容：" + error.localizedDescription)
            return
        }
        repairInvertedDates()
        repairOrphanedSteps()
        rebuildTaskIndexes()
        normalizeWorkspaceSelection()
        loadTodayFocus(date: focusDate)
    }

    /// 存量修正（K1）：扫描全部任务（含子任务），对 end < start 的倒挂记录
    /// 修正为 end = start 并立即持久化，保证重启后数据干净。返回修正条数。
    @discardableResult
    private func repairInvertedDates() -> Int {
        var fixed: [PlannerTask] = []
        for index in tasks.indices where tasks[index].end < tasks[index].start {
            tasks[index].end = tasks[index].start
            fixed.append(tasks[index])
        }
        guard !fixed.isEmpty else { return 0 }
        NSLog("[PlannerStore] Repaired \(fixed.count) task(s) with inverted dates (end < start), persisting fixes.")
        persistLoadedRepairs(fixed)
        return fixed.count
    }

    /// Pre-v5 databases could contain an active Step whose parent was already
    /// soft-deleted (or permanently absent). Such a Step is not renderable in
    /// the UI and appears to users as data loss. Quarantine it into Trash once,
    /// retaining its content for recovery instead of discarding it.
    @discardableResult
    private func repairOrphanedSteps() -> Int {
        let taskMap = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        var repaired: [PlannerTask] = []
        for index in tasks.indices where !tasks[index].isDeleted {
            guard let parentID = tasks[index].parentTaskID else { continue }
            guard let parent = taskMap[parentID], !parent.isDeleted else {
                tasks[index].deletedAt = taskMap[parentID]?.deletedAt ?? Date()
                stamp(&tasks[index])
                repaired.append(tasks[index])
                continue
            }
        }
        guard !repaired.isEmpty else { return 0 }
        NSLog("[PlannerStore] Quarantining \(repaired.count) active orphaned task step(s) into Trash.")
        persistLoadedRepairs(repaired)
        return repaired.count
    }

    /// Startup repairs run while `load()` is already on the stack. They must not
    /// use the normal failure handler because that handler safely reloads the
    /// UI for interactive writes, which would recurse during launch.
    private func persistLoadedRepairs(_ repaired: [PlannerTask]) {
        do {
            try repository.saveTasks(repaired)
            refreshDatabaseChangeToken()
        } catch {
            NSLog("[PlannerStore] Startup repair could not be persisted: \(String(reflecting: error))")
        }
    }

    private func stamp(_ task: inout PlannerTask) {
        task.updatedAt = Date()
        task.lastModifiedBy = "local_user"
        // `version` is an optimistic-lock token issued by the server. A local
        // edit changes sync state, not the server version expected by push.
        if task.syncStatus != .pendingCreate && task.syncStatus != .pendingDelete {
            task.syncStatus = .pendingUpdate
        }
    }

    private func applyStepTimingTransition(from previous: PlannerTask, to task: inout PlannerTask) {
        guard task.parentTaskID != nil else { return }
        let now = Date()

        if task.status == .active && previous.status != .active && task.startedAt == nil {
            task.startedAt = now
        }

        if task.status == .done && previous.status != .done {
            if task.startedAt == nil { task.startedAt = now }
            task.completedAt = now
        }

        if task.status != .done && previous.status == .done {
            task.completedAt = nil
        }
    }

    /// 时间节点属于当前 Mac 的本地扩展字段；旧服务端返回的任务没有这些字段时，
    /// 保留本机已有记录，避免同步确认/拉取把本地汇报数据清空。
    private func preservingLocalStepTiming(_ remote: PlannerTask, local: PlannerTask?) -> PlannerTask {
        guard remote.parentTaskID != nil, let local else { return remote }
        var preserved = remote
        if preserved.startedAt == nil { preserved.startedAt = local.startedAt }
        if preserved.completedAt == nil { preserved.completedAt = local.completedAt }
        return preserved
    }

    func save() {
        do {
            try repository.importLegacyJSON(PlannerData(tasks: tasks))
            refreshTodayCompletionEvidence()
            refreshDatabaseChangeToken()
        } catch {
            NSLog("Failed to save planner data: \(String(reflecting: error))")
        }
    }

    func reloadFromDatabase() {
        load()
        refreshDatabaseChangeToken()
    }

    private func startAutoReloadingExternalChanges() {
        autoReloadTask?.cancel()
        autoReloadTask = Task { [weak self] in
            while !Task.isCancelled {
                // External writes are uncommon; a five-second cadence avoids
                // repeatedly querying SQLite on the main actor while a user is
                // actively editing, while still converging promptly.
                try? await Task.sleep(for: .seconds(5))
                await MainActor.run {
                    self?.reloadIfDatabaseChangedExternally()
                }
            }
        }
    }

    private func reloadIfDatabaseChangedExternally() {
        do {
            let latestToken = try repository.changeToken()
            guard !databaseChangeToken.isEmpty, latestToken != databaseChangeToken else { return }
            load()
            databaseChangeToken = latestToken
        } catch {
            NSLog("Failed to check planner database changes: \(error.localizedDescription)")
        }
    }

    private func refreshDatabaseChangeToken() {
        databaseChangeToken = (try? repository.changeToken()) ?? ""
    }

    private func rebuildTaskIndexes() {
        let execution = tasks.filter { !$0.isDeleted && isExecutionTask($0) }
        let layout = execution.map(CanvasTaskLayoutItem.init)
        if layout != canvasTaskLayout {
            canvasTaskLayout = layout
            canvasTaskLayoutRevision &+= 1
        }
        executionTasksIndex = execution
        var byModule: [UUID: [PlannerTask]] = [:]
        var bySpace: [UUID: [PlannerTask]] = [:]
        for task in execution {
            if let moduleID = task.spaceModuleID {
                byModule[moduleID, default: []].append(task)
            }
            if let spaceID = task.spaceID {
                bySpace[spaceID, default: []].append(task)
            }
        }
        executionTasksByModuleID = byModule
        executionTasksBySpaceID = bySpace
        unclassifiedExecutionTasksIndex = execution.filter { $0.spaceID == nil }
    }

    @discardableResult
    func exportData(to url: URL) -> Bool {
        do {
            try repository.exportLegacyJSON(to: url)
            return true
        } catch {
            reportWriteFailure("JSON 导出失败：" + error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func importData(from url: URL) -> Bool {
        do {
            // Replacement requires a snapshot of this repository's database,
            // including custom/QA stores, never a different default database.
            if let safetyBackupService {
                let backup = safetyBackupService.createManualBackup(keepLatest: AppSettings.backupRetentionCount)
                guard backup.status == .created else {
                    reportWriteFailure("导入已取消，保护备份失败：" + backup.message)
                    return false
                }
            }
            try repository.importLegacyJSON(from: url)
            let importedTasks = try repository.loadTasks()
            removeLocalTodayStatusTransitions(ids: Set(localTodayStatusTransitions.keys).subtracting(importedTasks.map(\.id)))
            refreshTodayCompletionEvidence()
            tasks = importedTasks
            undoHistory.removeAll()
            redoHistory.removeAll()
            refreshHistoryLabels()
            repairInvertedDates()
            cleanExpiredTrash()
            loadTodayFocus(date: focusDate)
            refreshDatabaseChangeToken()
            return true
        } catch {
            reportWriteFailure("JSON 导入失败：" + error.localizedDescription)
            return false
        }
    }

    private func cleanExpiredTrash() {
        let calendar = Calendar.planner
        let cutoff = calendar.date(byAdding: .day, value: -trashRetentionDays, to: Date().startOfDay) ?? Date().startOfDay
        let expired = tasks.filter { task in
            guard let deletedAt = task.deletedAt else { return false }
            return deletedAt < cutoff
        }
        guard !expired.isEmpty else { return }
        tasks.removeAll { task in expired.contains { $0.id == task.id } }
        persistTasks { repository in
            for task in expired {
                try repository.permanentlyDeleteTask(id: task.id)
            }
        }
    }

    /// Keeps `currentSpaceID` / `currentCycleID` pointing at records that
    /// still exist after a load or merge.
    private func normalizeWorkspaceSelection() {
        let activeSpaces = spaces.filter { $0.deletedAt == nil }
        if currentSpaceID == nil || !activeSpaces.contains(where: { $0.id == currentSpaceID }) {
            currentSpaceID = activeSpaces.first?.id
        }

        if currentCycleID == nil || !cycles.contains(where: { $0.id == currentCycleID }) {
            let today = Date().startOfDay
            let containingToday = cycles.first {
                $0.startDate.startOfDay <= today && today <= $0.endDate.startOfDay
            }
            currentCycleID = (containingToday ?? cycles.first)?.id
        }
    }

    // MARK: - Demo Data

    /// Seeds two demo Spaces (with Space Modules) and six tasks bound to the
    /// default cycle. Safe to call repeatedly: it runs at most once per
    /// installation and only while the workspace holds no user-created Space.
    func seedDemoData() {
        guard !UserDefaults.standard.bool(forKey: Self.demoSeedKey) else { return }
        guard spaces.count <= 1 else {
            UserDefaults.standard.set(true, forKey: Self.demoSeedKey)
            return
        }
        // ── Space 1: Seqra 2.0 产品升级 ──
        var beforeCount = spaces.count
        addSpace(name: "Seqra 2.0 产品升级", description: "Mac 端 2.0 架构重构与功能升级")
        guard spaces.count > beforeCount, let space1ID = spaces.last?.id else { return }

        addSpaceModule(name: "产品设计", to: space1ID)
        addSpaceModule(name: "开发实现", to: space1ID)
        addSpaceModule(name: "测试发布", to: space1ID)
        let mods1 = spaceModules.filter { $0.spaceID == space1ID && $0.deletedAt == nil }

        // ── Space 2: 小马可 IP 体系 ──
        beforeCount = spaces.count
        addSpace(name: "小马可 IP 体系", description: "品牌 IP 形象设计与内容生产")
        guard spaces.count > beforeCount, let space2ID = spaces.last?.id else { return }

        addSpaceModule(name: "形象设计", to: space2ID)
        addSpaceModule(name: "内容生产", to: space2ID)
        addSpaceModule(name: "商业应用", to: space2ID)
        let mods2 = spaceModules.filter { $0.spaceID == space2ID && $0.deletedAt == nil }

        guard mods1.count >= 3, mods2.count >= 3 else {
            UserDefaults.standard.set(true, forKey: Self.demoSeedKey)
            return
        }

        let derivedWeek = CycleDerivation.derive(mode: .week, anchor: Date().startOfDay)
        let weekStart = derivedWeek.interval.start.startOfDay
        let weekEnd = Calendar.planner.date(byAdding: .day, value: -1, to: derivedWeek.interval.end)?.startOfDay ?? weekStart

        let demoTasks: [(title: String, note: String, status: TaskStatus, priority: TaskPriority, color: NoteColor, spaceID: UUID, moduleID: UUID, startOffset: Int, endOffset: Int)] = [
            ("完成新版 Dashboard 设计", "本轮聚焦信息层级、今日重点入口、任务卡密度和右侧上下文面板。截图演示用任务，包含备注与子任务，用于展示选中任务后的完整工作流。", .active, .high, .sage, space1ID, mods1[0].id, 0, 5),
            ("整理 2.1.5 README 展示结构", "把版本状态、实机截图、隐私说明和构建方式收敛到 README 首屏。", .active, .medium, .paper, space1ID, mods1[0].id, 0, 2),
            ("确认周期导航文案", "检查周、月、季度和全览的日期表达是否统一。", .done, .low, .wheat, space1ID, mods1[0].id, -3, 0),
            ("完成 SQLite 同步改造", "将 Sync 层从 JSON 迁移到 SQLite 直读，保留本地优先与同步冲突字段。", .planning, .high, .sky, space1ID, mods1[1].id, 0, 5),
            ("接入每日重点持久化", "daily_task_placements 支持按天隔离、重启恢复、排序和移动端同步读取。", .active, .high, .lavender, space1ID, mods1[1].id, 1, 4),
            ("清理旧画布数据入口", "保留数据层兼容，主界面转向空间-分支-任务画布。", .todo, .medium, .sage, space1ID, mods1[1].id, 2, 5),
            ("完成 Beta 测试准备", "整理测试用例，准备内部 Beta 环境。", .todo, .medium, .lavender, space1ID, mods1[2].id, 1, 5),
            ("打包 2.1.5 DMG 验证", "确认 app 版本、签名、LAN server runtime 和 hdiutil verify。", .planning, .high, .peach, space1ID, mods1[2].id, 2, 5),
            ("记录隐私隔离检查", "确认 Debug 数据、截图数据和 Release 个人数据完全隔离。", .done, .medium, .sage, space1ID, mods1[2].id, -1, 0),
            ("新版角色卡优化", "优化角色卡布局和交互细节。", .active, .high, .peach, space2ID, mods2[0].id, 0, 5),
            ("角色表情规范整理", "确定角色卡在不同场景中的表情、色彩和留白规范。", .planning, .medium, .lavender, space2ID, mods2[0].id, 1, 4),
            ("表情包系列制作", "制作 12 款日常表情包。", .planning, .medium, .wheat, space2ID, mods2[1].id, 0, 5),
            ("短视频脚本拆分", "把内容主题拆成开场、冲突、转折和收束四段。", .todo, .medium, .sky, space2ID, mods2[1].id, 2, 5),
            ("门店展示方案设计", "为线下门店设计 IP 展示方案。", .todo, .low, .paper, space2ID, mods2[2].id, 1, 5),
            ("商业合作素材包", "整理合作提案所需的角色图、海报和场景说明。", .done, .medium, .sage, space2ID, mods2[2].id, -4, -1)
        ]

        let baseOrder = tasks.map(\.order).max() ?? 0
        for (index, item) in demoTasks.enumerated() {
            let task = PlannerTask(
                id: UUID(),
                title: item.title,
                owner: "我",
                start: Calendar.planner.date(byAdding: .day, value: item.startOffset, to: weekStart) ?? weekStart,
                end: Calendar.planner.date(byAdding: .day, value: item.endOffset, to: weekStart) ?? weekEnd,
                order: baseOrder + Double((index + 1) * 10),
                priority: item.priority,
                status: item.status,
                noteColor: item.color,
                note: item.note,
                deletedAt: nil,
                spaceID: item.spaceID,
                spaceModuleID: item.moduleID,
                cycleID: nil
            )
            tasks.append(task)
        }
        seedDemoSteps()

        save()
        seedDemoDailyFocus()
        UserDefaults.standard.set(true, forKey: Self.demoSeedKey)
        NSLog("[PlannerStore] Seeded demo workspace: \(spaces.count) spaces, \(tasks.count) tasks.")
    }

    private func seedDemoSteps() {
        guard let parent = tasks.first(where: { $0.title == "完成新版 Dashboard 设计" }) else { return }
        let stepTitles: [(String, TaskStatus)] = [
            ("梳理首页信息层级与右侧上下文面板字段", .done),
            ("补齐任务卡备注、优先级和空间标签展示", .active),
            ("检查今日重点与周期甘特的视觉一致性", .planning),
            ("截取 README 对外展示图并做隐私复核", .todo)
        ]
        let baseOrder = parent.stepOrder
        for (index, item) in stepTitles.enumerated() {
            tasks.append(PlannerTask(
                id: UUID(),
                title: item.0,
                owner: parent.owner,
                start: parent.start,
                end: parent.end,
                order: 0,
                priority: parent.priority,
                status: item.1,
                noteColor: parent.noteColor,
                note: "",
                deletedAt: nil,
                spaceID: parent.spaceID,
                spaceModuleID: parent.spaceModuleID,
                cycleID: nil,
                parentTaskID: parent.id,
                stepOrder: baseOrder + Double((index + 1) * 10)
            ))
        }
    }

    private func seedDemoDailyFocus() {
        guard let dailyBoardRepository else { return }
        let today = Date().startOfDay
        for task in tasks.filter({ !$0.isDeleted }).prefix(3) {
            do {
                try dailyBoardRepository.addTaskToDailyBoard(taskId: task.id.uuidString, date: today)
            } catch {
                NSLog("[PlannerStore] Failed to seed demo daily focus: \(error.localizedDescription)")
            }
        }
        loadTodayFocus(date: today)
    }


}

extension Notification.Name {
    static let seqraSyncCompleted = Notification.Name("seqra.sync.completed")
}

extension JSONEncoder {
    static var planner: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .formatted(.plannerDay)
        return encoder
    }
}

extension JSONDecoder {
    static var planner: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .formatted(.plannerDay)
        return decoder
    }
}
