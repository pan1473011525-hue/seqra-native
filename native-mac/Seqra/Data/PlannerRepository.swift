import Foundation

protocol PlannerRepository {
    func loadWorkActivities() throws -> [WorkActivity]
    func loadTasks() throws -> [PlannerTask]
    func loadTasksChangedSince(_ date: Date) throws -> [PlannerTask]
    func changeToken() throws -> String
    func loadModules() throws -> [String]
    func loadSpaces() throws -> [ProjectRecord]
    func loadSpaceModules(spaceID: UUID?) throws -> [SpaceModuleRecord]
    func loadCycles(spaceID: UUID?) throws -> [CycleRecord]

    func saveTask(_ task: PlannerTask) throws
    func saveTasks(_ tasks: [PlannerTask]) throws
    func saveTaskChanges(_ tasks: [PlannerTask], previous: [PlannerTask], reason: String) throws
    func saveTaskChange(_ task: PlannerTask, previous: PlannerTask, reason: String) throws
    func saveTaskRevision(_ task: PlannerTask, reason: String) throws
    func deleteTask(id: UUID) throws
    func permanentlyDeleteTask(id: UUID) throws
    func permanentlyDeleteTasks(ids: Set<UUID>) throws
    func saveSpace(_ space: ProjectRecord) throws
    func saveSpaceModule(_ module: SpaceModuleRecord) throws
    /// Persists a related Space / Module / Task change as one unit. SQLite
    /// repositories override this with a single transaction; fallback stores
    /// retain their best-effort sequential behavior.
    func saveWorkspaceChanges(
        spaces: [ProjectRecord],
        spaceModules: [SpaceModuleRecord],
        tasks: [PlannerTask]
    ) throws

    func saveModules(_ modules: [String]) throws
    func exportLegacyJSON() throws -> PlannerData
    func exportLegacyJSON(to url: URL) throws
    func importLegacyJSON(_ data: PlannerData) throws
    func importLegacyJSON(from url: URL) throws
}

/// A device-local task-to-folder association. This intentionally sits outside
/// `PlannerTask` and all sync DTOs: folder paths are meaningful only on the
/// Mac that chose them and must survive task syncs from other devices.
protocol TaskFolderLinkRepository: AnyObject {
    func taskFolderURL(for taskID: UUID) throws -> URL?
    func saveTaskFolderURL(_ url: URL, for taskID: UUID) throws
    func removeTaskFolderURL(for taskID: UUID) throws
}

extension PlannerRepository {
    func loadWorkActivities() throws -> [WorkActivity] { [] }
    func saveTaskChanges(_ tasks: [PlannerTask], previous: [PlannerTask], reason: String) throws {
        for task in previous { try saveTaskRevision(task, reason: reason) }
        try saveTasks(tasks)
    }

    func saveTaskChange(_ task: PlannerTask, previous: PlannerTask, reason: String) throws {
        try saveTaskRevision(previous, reason: reason)
        try saveTask(task)
    }
    func saveWorkspaceChanges(
        spaces: [ProjectRecord],
        spaceModules: [SpaceModuleRecord],
        tasks: [PlannerTask]
    ) throws {
        for space in spaces { try saveSpace(space) }
        for module in spaceModules { try saveSpaceModule(module) }
        if !tasks.isEmpty { try saveTasks(tasks) }
    }
    func saveTaskRevision(_ task: PlannerTask, reason: String) throws {
        // Non-SQLite fallback repositories preserve their existing behavior.
    }

    func permanentlyDeleteTask(id: UUID) throws {
        throw CocoaError(.featureUnsupported)
    }

    func permanentlyDeleteTasks(ids: Set<UUID>) throws {
        for id in ids { try permanentlyDeleteTask(id: id) }
    }

    func loadSpaces() throws -> [ProjectRecord] { [] }

    func loadSpaceModules(spaceID: UUID? = nil) throws -> [SpaceModuleRecord] { [] }

    func loadCycles(spaceID: UUID? = nil) throws -> [CycleRecord] { [] }

    func saveSpace(_ space: ProjectRecord) throws {
        throw CocoaError(.featureUnsupported)
    }

    func saveSpaceModule(_ module: SpaceModuleRecord) throws {
        throw CocoaError(.featureUnsupported)
    }

    func changeToken() throws -> String {
        let tasks = try loadTasks()
        let latestUpdate = tasks.map(\.updatedAt).max()?.timeIntervalSince1970 ?? 0
        let latestDelete = tasks.compactMap(\.deletedAt).max()?.timeIntervalSince1970 ?? 0
        let latestVersion = tasks.map(\.version).max() ?? 0
        return "\(tasks.count)|\(latestUpdate)|\(latestDelete)|\(latestVersion)"
    }

    func loadTasksChangedSince(_ date: Date) throws -> [PlannerTask] {
        try loadTasks().filter { $0.updatedAt >= date }
    }

    func exportLegacyJSON(to url: URL) throws {
        let data = try JSONEncoder.planner.encode(try exportLegacyJSON())
        try data.write(to: url, options: .atomic)
    }

    func importLegacyJSON(_ data: PlannerData) throws {
        try saveTasks(data.tasks)
    }

    func importLegacyJSON(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder.planner.decode(PlannerData.self, from: data)
        try importLegacyJSON(decoded)
    }
}
