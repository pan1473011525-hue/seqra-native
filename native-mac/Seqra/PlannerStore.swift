import Foundation

@MainActor
final class PlannerStore: ObservableObject {
    @Published var tasks: [PlannerTask] = []
    @Published var modules: [String] = []

    let defaultModules = ["内容生产", "客户交付", "效率工具", "运营管理", "个人事务"]
    private let trashRetentionDays = 15
    private let repository: PlannerRepository
    private var databaseChangeToken = ""
    private var autoReloadTask: Task<Void, Never>?

    init(repository: PlannerRepository? = nil) {
        self.repository = repository ?? Self.makeDefaultRepository()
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

    func addTask(_ task: PlannerTask) {
        ensureModule(task.module)
        var stamped = task
        stamp(&stamped)
        tasks.append(stamped)
        normalizeOrder()
        save()
    }

    func updateTask(_ task: PlannerTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var stamped = task
        stamp(&stamped)
        tasks[index] = stamped
        ensureModule(stamped.module)
        save()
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

        for (index, taskID) in reorderedIDs.enumerated() {
            guard let taskIndex = tasks.firstIndex(where: { $0.id == taskID }) else { continue }
            tasks[taskIndex].order = Double((index + 1) * 10)
        }

        save()
    }

    func moveToTrash(_ task: PlannerTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[index].deletedAt = Date().startOfDay
        stamp(&tasks[index])
        save()
    }

    func restore(_ task: PlannerTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[index].deletedAt = nil
        stamp(&tasks[index])
        save()
    }

    func permanentlyDelete(_ task: PlannerTask) {
        tasks.removeAll { $0.id == task.id }
        save()
    }

    func ensureModule(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !modules.contains(trimmed) else { return }
        modules.append(trimmed)
        save()
    }

    func renameModule(_ oldName: String, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, oldName != trimmed, !modules.contains(trimmed) else { return }
        modules = modules.map { $0 == oldName ? trimmed : $0 }
        tasks = tasks.map { task in
            var copy = task
            if copy.module == oldName {
                copy.module = trimmed
            }
            return copy
        }
        save()
    }

    func deleteModulePreset(_ name: String, replacingTasksWith replacement: String? = nil) {
        if let replacement {
            tasks = tasks.map { task in
                var copy = task
                if copy.module == name {
                    copy.module = replacement
                }
                return copy
            }
        }
        modules.removeAll { $0 == name }
        save()
    }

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

    func visibleTasks(
        mode: PlannerViewMode,
        quickView: PlannerQuickView,
        anchor: Date,
        activeModule: String,
        query: String,
        showCompletedInCurrent: Bool = true,
        sortMode: TaskSortMode = .manual,
        sortDirection: TaskSortDirection = .ascending
    ) -> [PlannerTask] {
        let range = range(for: mode, anchor: anchor)
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return tasks
            .filter { task in
                switch quickView {
                case .trash:
                    return task.isDeleted
                case .incomplete:
                    return !task.isDeleted
                        && task.status != .done
                        && (mode == .all || taskOverlaps(task, range: range))
                case .done:
                    return !task.isDeleted
                        && task.status == .done
                        && (mode == .all || taskOverlaps(task, range: range))
                case .current:
                    return !task.isDeleted
                        && (showCompletedInCurrent || task.status != .done)
                        && (mode == .all || taskOverlaps(task, range: range))
                }
            }
            .filter { activeModule == "全部" || $0.module == activeModule }
            .filter { task in
                guard !normalizedQuery.isEmpty else { return true }
                return [task.title, task.module, task.owner, task.status.rawValue, task.note]
                    .joined(separator: " ")
                    .lowercased()
                    .contains(normalizedQuery)
            }
            .sorted { isTask($0, orderedBefore: $1, mode: sortMode, direction: sortDirection) }
    }

    private func isTask(
        _ lhs: PlannerTask,
        orderedBefore rhs: PlannerTask,
        mode: TaskSortMode,
        direction: TaskSortDirection
    ) -> Bool {
        guard mode != .manual else {
            return isDefaultTask(lhs, orderedBefore: rhs)
        }

        if let result = primarySortResult(lhs, rhs, mode: mode) {
            return direction == .ascending ? result : !result
        }

        return isDefaultTask(lhs, orderedBefore: rhs)
    }

    private func primarySortResult(_ lhs: PlannerTask, _ rhs: PlannerTask, mode: TaskSortMode) -> Bool? {
        switch mode {
        case .manual:
            return nil
        case .startDate:
            guard lhs.start != rhs.start else { return nil }
            return lhs.start < rhs.start
        case .dueDate:
            guard lhs.end != rhs.end else { return nil }
            return lhs.end < rhs.end
        case .priority:
            let lhsRank = priorityRank(lhs.priority)
            let rhsRank = priorityRank(rhs.priority)
            guard lhsRank != rhsRank else { return nil }
            return lhsRank < rhsRank
        case .status:
            let lhsRank = statusRank(lhs.status)
            let rhsRank = statusRank(rhs.status)
            guard lhsRank != rhsRank else { return nil }
            return lhsRank < rhsRank
        case .module:
            let comparison = lhs.module.localizedStandardCompare(rhs.module)
            guard comparison != .orderedSame else { return nil }
            return comparison == .orderedAscending
        case .owner:
            let comparison = lhs.owner.localizedStandardCompare(rhs.owner)
            guard comparison != .orderedSame else { return nil }
            return comparison == .orderedAscending
        }
    }

    private func isDefaultTask(_ lhs: PlannerTask, orderedBefore rhs: PlannerTask) -> Bool {
        if lhs.order != rhs.order { return lhs.order < rhs.order }
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }

    private func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }

    private func statusRank(_ status: TaskStatus) -> Int {
        switch status {
        case .todo: return 0
        case .planning: return 1
        case .active: return 2
        case .done: return 3
        }
    }

    func summary(for tasks: [PlannerTask], quickView: PlannerQuickView, mode: PlannerViewMode) -> String {
        if quickView == .trash {
            return tasks.isEmpty ? "回收站暂无任务。误删的任务会在这里保留 15 天。" : "回收站中有 \(tasks.count) 项任务，可快速恢复。"
        }

        guard !tasks.isEmpty else {
            return mode == .all ? "当前没有任务。可以点击右下角添加新的工作。" : "当前范围暂无任务。可以切换模块、日期或添加新的工作。"
        }

        let active = tasks.filter { $0.status == .active }.count
        let done = tasks.filter { $0.status == .done }.count
        let modules = Array(Set(tasks.map(\.module))).sorted().joined(separator: "、")
        let high = tasks.filter { $0.priority == .high }.map(\.title).joined(separator: "、")
        if mode == .all {
            return "全览 共 \(tasks.count) 项任务，覆盖 \(modules)。推进中 \(active) 项，已完成 \(done) 项。重点关注 \(high.isEmpty ? "常规事项" : high)。"
        }
        return "\(mode.rawValue)排期 共 \(tasks.count) 项任务，覆盖 \(modules)。推进中 \(active) 项，已完成 \(done) 项。重点关注 \(high.isEmpty ? "常规事项" : high)。"
    }

    private func load() {
        do {
            let loadedTasks = try repository.loadTasks()
            tasks = loadedTasks
            modules = unique(try repository.loadModules() + loadedTasks.map(\.module) + defaultModules)
        } catch {
            tasks = Self.seedTasks
            modules = defaultModules
            save()
        }
    }

    private func stamp(_ task: inout PlannerTask) {
        task.updatedAt = Date()
        task.version += 1
        task.lastModifiedBy = "local_user"
    }

    func save() {
        do {
            try repository.importLegacyJSON(PlannerData(tasks: tasks, modules: modules))
            refreshDatabaseChangeToken()
        } catch {
            NSLog("Failed to save planner data: \(error.localizedDescription)")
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
                try? await Task.sleep(for: .seconds(2))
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

    func exportData(to url: URL) {
        do {
            save()
            try repository.exportLegacyJSON(to: url)
        } catch {
            NSLog("Failed to export planner data: \(error.localizedDescription)")
        }
    }

    func importData(from url: URL) {
        do {
            try repository.importLegacyJSON(from: url)
            let loadedTasks = try repository.loadTasks()
            tasks = loadedTasks
            modules = unique(try repository.loadModules() + loadedTasks.map(\.module) + defaultModules)
            cleanExpiredTrash()
            save()
        } catch {
            NSLog("Failed to import planner data: \(error.localizedDescription)")
        }
    }

    private func cleanExpiredTrash() {
        let calendar = Calendar.planner
        let cutoff = calendar.date(byAdding: .day, value: -trashRetentionDays, to: Date().startOfDay) ?? Date().startOfDay
        let cleaned = tasks.filter { task in
            guard let deletedAt = task.deletedAt else { return true }
            return deletedAt >= cutoff
        }
        if cleaned.count != tasks.count {
            tasks = cleaned
            save()
        }
    }

    private func normalizeOrder() {
        tasks = tasks
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return lhs.order < rhs.order
            }
            .enumerated()
            .map { index, task in
                var copy = task
                copy.order = Double((index + 1) * 10)
                return copy
            }
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }
    }

    private static func makeDefaultRepository() -> PlannerRepository {
        do {
            return try SQLitePlannerRepository()
        } catch {
            NSLog("Failed to initialize SQLite planner repository, falling back to legacy JSON: \(error.localizedDescription)")
            return LegacyJSONPlannerRepository()
        }
    }

    static let seedTasks: [PlannerTask] = [
        PlannerTask(
            id: UUID(),
            title: "短视频素材排期",
            module: "内容生产",
            owner: "我",
            start: DateFormatter.plannerDay.date(from: "2026-06-15") ?? Date(),
            end: DateFormatter.plannerDay.date(from: "2026-06-18") ?? Date(),
            order: 10,
            priority: .high,
            status: .active,
            noteColor: .sage,
            note: "优先确认脚本和封面风格，周三前冻结选题。",
            deletedAt: nil
        ),
        PlannerTask(
            id: UUID(),
            title: "客户复盘报告",
            module: "客户交付",
            owner: "我",
            start: DateFormatter.plannerDay.date(from: "2026-06-19") ?? Date(),
            end: DateFormatter.plannerDay.date(from: "2026-06-24") ?? Date(),
            order: 20,
            priority: .medium,
            status: .todo,
            noteColor: .sky,
            note: "整理过程数据，拆成问题、动作、结果三段。",
            deletedAt: nil
        ),
        PlannerTask(
            id: UUID(),
            title: "自动化表格模板",
            module: "效率工具",
            owner: "我",
            start: DateFormatter.plannerDay.date(from: "2026-07-01") ?? Date(),
            end: DateFormatter.plannerDay.date(from: "2026-07-12") ?? Date(),
            order: 30,
            priority: .high,
            status: .planning,
            noteColor: .lavender,
            note: "先做最小可用版，减少手工重复录入。",
            deletedAt: nil
        )
    ]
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
