import Foundation
import SQLite3

final class SQLitePlannerRepository: PlannerRepository, TaskFolderLinkRepository {
    enum RepositoryError: Error {
        case databaseUnavailable
        case prepareFailed(String)
        case stepFailed(String)
        case bindFailed(String)
    }

    private static let localUserID = "local_user"
    private static let localUserName = "我"
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let database: SQLiteDatabase
    private var cachedChangeToken: (generation: UInt64, externalVersion: Int64, localChanges: Int64, value: String)?

    init(database: SQLiteDatabase = SQLiteDatabase()) throws {
        self.database = database
        try database.open()
        try ensureLocalUser()
    }

    func makeBackupService() -> SQLiteBackupService { SQLiteBackupService(database: database) }

    // MARK: - Task CRUD

    func loadWorkActivities() throws -> [WorkActivity] {
        let statement = try prepare("SELECT task_id, occurred_at, kind, title, before_status, status FROM work_activity ORDER BY occurred_at, id")
        defer { sqlite3_finalize(statement) }
        var result: [WorkActivity] = []
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { break }
            guard code == SQLITE_ROW else { throw RepositoryError.stepFailed("读取工作变化记录失败") }
            result.append(WorkActivity(taskID: requiredText(statement, 0), occurredAt: try decodeDate(requiredText(statement, 1)),
                kind: requiredText(statement, 2), title: requiredText(statement, 3), beforeStatus: requiredText(statement, 4), status: requiredText(statement, 5)))
        }
        return result
    }

    func loadTasks() throws -> [PlannerTask] {
        let sql = """
        SELECT id, title, description, status, priority, note_color,
               owner_id, owner_name, project_id, COALESCE(NULLIF(space_id, ''), NULLIF(project_id, '')), space_module_id, cycle_id,
               start_date, due_date, created_at, updated_at,
               deleted_at, version, last_modified_by, sync_status,
               sort_order, parent_task_id, step_order, started_at, completed_at
        FROM tasks
        ORDER BY CASE WHEN parent_task_id IS NULL THEN 0 ELSE 1 END,
                 start_date ASC, sort_order ASC, step_order ASC, title ASC, id ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var tasks: [PlannerTask] = []
        while try nextRow(statement) {
            guard let id = UUID(uuidString: requiredText(statement, 0)) else {
                NSLog("[SQLiteTasks] Skipping invalid task id: %@", requiredText(statement, 0))
                continue
            }
            let task = PlannerTask(
                id: id,
                title: requiredText(statement, 1),
                owner: requiredText(statement, 7),
                start: try decodeDate(requiredText(statement, 12)),
                end: try decodeDate(requiredText(statement, 13)),
                createdAt: try decodeDate(requiredText(statement, 14)),
                order: sqlite3_column_double(statement, 20),
                priority: TaskPriority(rawValue: requiredText(statement, 4)) ?? .medium,
                status: TaskStatus(rawValue: requiredText(statement, 3)) ?? .todo,
                noteColor: NoteColor(rawValue: requiredText(statement, 5)) ?? .paper,
                note: requiredText(statement, 2),
                deletedAt: try optionalText(statement, 16).map(decodeDate),
                updatedAt: try decodeDate(requiredText(statement, 15)),
                version: Int(sqlite3_column_int(statement, 17)),
                syncStatus: SyncStatus(rawValue: requiredText(statement, 19)) ?? .synced,
                lastModifiedBy: requiredText(statement, 18),
                spaceID: optionalText(statement, 9).flatMap(UUID.init(uuidString:)),
                spaceModuleID: optionalText(statement, 10).flatMap(UUID.init(uuidString:)),
                cycleID: optionalText(statement, 11).flatMap(UUID.init(uuidString:)),
                parentTaskID: optionalText(statement, 21).flatMap(UUID.init(uuidString:)),
                stepOrder: sqlite3_column_double(statement, 22),
                startedAt: try optionalText(statement, 23).map(decodeDate),
                completedAt: try optionalText(statement, 24).map(decodeDate)
            )
            tasks.append(task)
        }

        return tasks
    }

    func changeToken() throws -> String {
        guard let connection = database.connection else { throw RepositoryError.databaseUnavailable }
        let versionStatement = try prepare("PRAGMA data_version;")
        defer { sqlite3_finalize(versionStatement) }
        guard sqlite3_step(versionStatement) == SQLITE_ROW else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
        let externalVersion = sqlite3_column_int64(versionStatement, 0)
        guard sqlite3_step(versionStatement) == SQLITE_DONE else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
        let localChanges = sqlite3_total_changes64(connection)
        if let cachedChangeToken,
           cachedChangeToken.generation == database.connectionGeneration,
           cachedChangeToken.externalVersion == externalVersion,
           cachedChangeToken.localChanges == localChanges {
            return cachedChangeToken.value
        }

        // Polling an unchanged database avoids the full tasks scan. Unrelated
        // writes (for example devices.last_seen_at) only refresh this cache;
        // the public task token stays unchanged, so they do not reload tasks.
        // A reopened connection always refreshes after its counters reset.
        let sql = """
        SELECT COUNT(*),
               COALESCE(MAX(updated_at), ''),
               COALESCE(MAX(deleted_at), ''),
               COALESCE(MAX(version), 0)
        FROM tasks;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }

        let token = [
            String(sqlite3_column_int(statement, 0)),
            requiredText(statement, 1),
            requiredText(statement, 2),
            String(sqlite3_column_int(statement, 3))
        ].joined(separator: "|")
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
        cachedChangeToken = (database.connectionGeneration, externalVersion, localChanges, token)
        return token
    }

    func loadModules() throws -> [String] {
        []
    }

    func loadSpaces() throws -> [ProjectRecord] {
        let statement = try prepare("""
        SELECT id, name, description, color, icon, created_at, updated_at, deleted_at, version
        FROM projects
        ORDER BY updated_at DESC, name ASC;
        """)
        defer { sqlite3_finalize(statement) }

        var spaces: [ProjectRecord] = []
        while try nextRow(statement) {
            guard let id = UUID(uuidString: requiredText(statement, 0)) else {
                NSLog("[SQLiteSpaces] Skipping invalid space id: %@", requiredText(statement, 0))
                continue
            }
            spaces.append(ProjectRecord(
                id: id,
                name: requiredText(statement, 1),
                description: optionalText(statement, 2),
                color: optionalText(statement, 3),
                icon: optionalText(statement, 4) ?? "folder",
                createdAt: try decodeDate(requiredText(statement, 5)),
                updatedAt: try decodeDate(requiredText(statement, 6)),
                deletedAt: try optionalText(statement, 7).map(decodeDate),
                version: Int(sqlite3_column_int(statement, 8))
            ))
        }
        return spaces
    }

    func loadSpaceModules(spaceID: UUID? = nil) throws -> [SpaceModuleRecord] {
        let sql = """
        SELECT id, project_id, name, sort_order, created_at, updated_at, deleted_at, version
        FROM space_modules
        \(spaceID == nil ? "" : "WHERE project_id = ?")
        ORDER BY sort_order ASC, name ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        if let spaceID {
            try bind(spaceID.uuidString, to: statement, at: 1)
        }

        var modules: [SpaceModuleRecord] = []
        while try nextRow(statement) {
            guard let id = UUID(uuidString: requiredText(statement, 0)),
                  let parentID = UUID(uuidString: requiredText(statement, 1))
            else {
                NSLog("[SQLiteModules] Skipping invalid module identity: %@", requiredText(statement, 0))
                continue
            }
            modules.append(SpaceModuleRecord(
                id: id,
                spaceID: parentID,
                name: requiredText(statement, 2),
                sortOrder: sqlite3_column_double(statement, 3),
                createdAt: try decodeDate(requiredText(statement, 4)),
                updatedAt: try decodeDate(requiredText(statement, 5)),
                deletedAt: try optionalText(statement, 6).map(decodeDate),
                version: Int(sqlite3_column_int(statement, 7))
            ))
        }
        return modules
    }

    func loadCycles(spaceID: UUID? = nil) throws -> [CycleRecord] {
        let sql = """
        SELECT id, space_id, type, start_date, end_date, created_at, updated_at
        FROM cycles
        \(spaceID == nil ? "" : "WHERE space_id = ?")
        ORDER BY start_date ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        if let spaceID {
            try bind(spaceID.uuidString, to: statement, at: 1)
        }

        var cycles: [CycleRecord] = []
        while try nextRow(statement) {
            guard let id = UUID(uuidString: requiredText(statement, 0)),
                  let sid = UUID(uuidString: requiredText(statement, 1))
            else {
                NSLog("[SQLiteCycles] Skipping invalid cycle identity: %@", requiredText(statement, 0))
                continue
            }
            cycles.append(CycleRecord(
                id: id,
                spaceID: sid,
                type: requiredText(statement, 2),
                startDate: try decodeDate(requiredText(statement, 3)),
                endDate: try decodeDate(requiredText(statement, 4)),
                createdAt: try decodeDate(requiredText(statement, 5)),
                updatedAt: try decodeDate(requiredText(statement, 6))
            ))
        }
        return cycles
    }

    func saveSpace(_ space: ProjectRecord) throws {
        let statement = try prepare("""
        INSERT INTO projects (id, name, description, color, icon, created_at, updated_at, deleted_at, version)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            description = excluded.description,
            color = excluded.color,
            icon = excluded.icon,
            updated_at = excluded.updated_at,
            deleted_at = excluded.deleted_at,
            version = excluded.version;
        """)
        defer { sqlite3_finalize(statement) }
        try bind(space.id.uuidString, to: statement, at: 1)
        try bind(space.name, to: statement, at: 2)
        try bind(space.description, to: statement, at: 3)
        try bind(space.color, to: statement, at: 4)
        try bind(space.icon, to: statement, at: 5)
        try bind(date: space.createdAt, to: statement, at: 6)
        try bind(date: space.updatedAt, to: statement, at: 7)
        try bind(date: space.deletedAt, to: statement, at: 8)
        try bind(space.version, to: statement, at: 9)
        try stepDone(statement)
    }

    func saveSpaceModule(_ module: SpaceModuleRecord) throws {
        let statement = try prepare("""
        INSERT INTO space_modules (id, project_id, name, sort_order, created_at, updated_at, deleted_at, version)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            project_id = excluded.project_id,
            name = excluded.name,
            sort_order = excluded.sort_order,
            updated_at = excluded.updated_at,
            deleted_at = excluded.deleted_at,
            version = excluded.version;
        """)
        defer { sqlite3_finalize(statement) }
        try bind(module.id.uuidString, to: statement, at: 1)
        try bind(module.spaceID.uuidString, to: statement, at: 2)
        try bind(module.name, to: statement, at: 3)
        try bind(module.sortOrder, to: statement, at: 4)
        try bind(date: module.createdAt, to: statement, at: 5)
        try bind(date: module.updatedAt, to: statement, at: 6)
        try bind(date: module.deletedAt, to: statement, at: 7)
        try bind(module.version, to: statement, at: 8)
        try stepDone(statement)
    }

    func saveTask(_ task: PlannerTask) throws {
        try ensureLocalUser()
        try upsertTask(task)
    }

    func saveTasks(_ tasks: [PlannerTask]) throws {
        try transaction {
            try ensureLocalUser()
            for task in tasks {
                try upsertTask(task)
            }
        }
    }

    func saveWorkspaceChanges(
        spaces: [ProjectRecord],
        spaceModules: [SpaceModuleRecord],
        tasks: [PlannerTask]
    ) throws {
        try transaction {
            // Parents must exist before modules, and task writes must see the
            // resulting module state so the database triggers remain valid.
            for space in spaces { try saveSpace(space) }
            for module in spaceModules { try saveSpaceModule(module) }
            if !tasks.isEmpty {
                try ensureLocalUser()
                for task in tasks { try upsertTask(task) }
            }
        }
    }

    func saveTaskChanges(_ tasks: [PlannerTask], previous: [PlannerTask], reason: String) throws {
        try transaction {
            for task in previous { try saveTaskRevision(task, reason: reason) }
            try saveTasks(tasks)
        }
    }

    func saveTaskChange(_ task: PlannerTask, previous: PlannerTask, reason: String) throws {
        // Savepoint also covers the nested revision transaction.
        try transaction {
            try saveTaskRevision(previous, reason: reason)
            try saveTask(task)
        }
    }

    /// Retain the previous state before a destructive or editing write. The
    /// newest 20 snapshots per task are kept locally; this is intentionally
    /// separate from sync data and from the user's normal task list.
    func saveTaskRevision(_ task: PlannerTask, reason: String) throws {
        let snapshot = try String(decoding: JSONEncoder().encode(task), as: UTF8.self)
        try transaction {
            let statement = try prepare("""
            INSERT INTO task_revisions (id, task_id, reason, snapshot_json, created_at)
            VALUES (?, ?, ?, ?, ?);
            """)
            defer { sqlite3_finalize(statement) }
            let now = Date()
            try bind(UUID().uuidString, to: statement, at: 1)
            try bind(task.id.uuidString, to: statement, at: 2)
            try bind(reason, to: statement, at: 3)
            try bind(snapshot, to: statement, at: 4)
            try bind(date: now, to: statement, at: 5)
            try stepDone(statement)

            let trim = try prepare("""
            DELETE FROM task_revisions
            WHERE task_id = ? AND id NOT IN (
                SELECT id FROM task_revisions
                WHERE task_id = ?
                ORDER BY created_at DESC, id DESC
                LIMIT 20
            );
            """)
            defer { sqlite3_finalize(trim) }
            try bind(task.id.uuidString, to: trim, at: 1)
            try bind(task.id.uuidString, to: trim, at: 2)
            try stepDone(trim)
        }
    }

    func deleteTask(id: UUID) throws {
        let sql = """
        UPDATE tasks
        SET deleted_at = ?, updated_at = ?, sync_status = ?, version = version + 1, last_modified_by = ?
        WHERE id = ?;
        """
        let now = Date()
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(date: now, to: statement, at: 1)
        try bind(date: now, to: statement, at: 2)
        try bind(SyncStatus.synced.rawValue, to: statement, at: 3)
        try bind(Self.localUserID, to: statement, at: 4)
        try bind(id.uuidString, to: statement, at: 5)
        try stepDone(statement)
    }

    func permanentlyDeleteTask(id: UUID) throws {
        try permanentlyDeleteTasks(ids: [id])
    }

    func permanentlyDeleteTasks(ids: Set<UUID>) throws {
        guard !ids.isEmpty else { return }
        try transaction {
            try deleteTaskRows(ids: ids.map(\.uuidString))
        }
    }

    /// Call only inside a transaction. These two relation tables predate foreign
    /// keys, so delete their rows before tasks; any failure rolls the unit back.
    private func deleteTaskRows(ids: [String]) throws {
        for (table, column) in [("daily_task_placements", "task_id"), ("task_canvas_items", "task_id"), ("tasks", "id")] {
            let statement = try prepare("DELETE FROM \(table) WHERE \(column) = ?;")
            defer { sqlite3_finalize(statement) }
            for id in ids {
                sqlite3_reset(statement)
                sqlite3_clear_bindings(statement)
                try bind(id, to: statement, at: 1)
                try stepDone(statement)
            }
        }
    }

    // MARK: - Device-local task folders

    func taskFolderURL(for taskID: UUID) throws -> URL? {
        let statement = try prepare("SELECT folder_path FROM task_folder_links WHERE task_id = ?;")
        defer { sqlite3_finalize(statement) }
        try bind(taskID.uuidString, to: statement, at: 1)
        guard try nextRow(statement) else { return nil }
        return URL(fileURLWithPath: requiredText(statement, 0), isDirectory: true)
    }

    func saveTaskFolderURL(_ url: URL, for taskID: UUID) throws {
        let folderURL = url.standardizedFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folderURL.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw RepositoryError.prepareFailed("所选文件夹不可访问，请重新选择")
        }

        let statement = try prepare("""
        INSERT INTO task_folder_links (task_id, folder_path, created_at, updated_at)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(task_id) DO UPDATE SET
            folder_path = excluded.folder_path,
            updated_at = excluded.updated_at;
        """)
        defer { sqlite3_finalize(statement) }
        let now = Date()
        try bind(taskID.uuidString, to: statement, at: 1)
        try bind(folderURL.path, to: statement, at: 2)
        try bind(date: now, to: statement, at: 3)
        try bind(date: now, to: statement, at: 4)
        try stepDone(statement)
    }

    func removeTaskFolderURL(for taskID: UUID) throws {
        let statement = try prepare("DELETE FROM task_folder_links WHERE task_id = ?;")
        defer { sqlite3_finalize(statement) }
        try bind(taskID.uuidString, to: statement, at: 1)
        try stepDone(statement)
    }

    func saveModules(_ modules: [String]) throws {
        // No-op: Seqra 2.0 does not persist string-based modules.
    }

    func exportLegacyJSON() throws -> PlannerData {
        PlannerData(tasks: try loadTasks())
    }

    func hasExistingPlannerData() throws -> Bool {
        try rowCount(in: "tasks") > 0
    }

    func hasCompletedLegacyJSONMigration() throws -> Bool {
        let statement = try prepare("SELECT 1 FROM server_meta WHERE key = 'legacy_json_migration_completed';")
        defer { sqlite3_finalize(statement) }
        return try nextRow(statement)
    }

    func markLegacyJSONMigrationCompleted() throws {
        let statement = try prepare("INSERT INTO server_meta (key, value, updated_at) VALUES ('legacy_json_migration_completed', '1', ?) ON CONFLICT(key) DO NOTHING;")
        defer { sqlite3_finalize(statement) }
        try bind(date: Date(), to: statement, at: 1)
        try stepDone(statement)
    }

    /// Startup migration only: never replace initialized data, even if the user
    /// later empties the task table. Tasks and the completion marker commit together.
    func importInitialLegacyJSON(_ data: PlannerData, beforeCommit: (() throws -> Void)? = nil) throws {
        try transaction {
            guard try !hasCompletedLegacyJSONMigration(), try !hasExistingPlannerData() else {
                throw RepositoryError.stepFailed("旧 JSON 自动迁移只允许在尚未初始化的空库执行")
            }
            try ensureLocalUser()
            try insertImportedTasks(data.tasks)
            try beforeCommit?()
            try markLegacyJSONMigrationCompleted()
        }
    }

    func importLegacyJSON(_ data: PlannerData) throws {
        try importLegacyJSON(data, beforeCommit: nil)
    }

    /// Explicit JSON import keeps its existing replacement semantics. Matching
    /// task IDs are updated in place so their local folder links and activity
    /// history survive; only tasks absent from the imported set are deleted.
    func importLegacyJSON(_ data: PlannerData, beforeCommit: (() throws -> Void)?) throws {
        try transaction {
            let incomingIDs = Set(data.tasks.map(\.id))
            let incomingRawIDs = Set(incomingIDs.map(\.uuidString))
            for task in data.tasks {
                if let parent = task.parentTaskID, !incomingIDs.contains(parent) {
                    throw RepositoryError.stepFailed("导入任务的父任务必须同时包含在导入文件中")
                }
            }
            let statement = try prepare("SELECT id FROM tasks;")
            defer { sqlite3_finalize(statement) }
            var removedIDs: [String] = []
            while try nextRow(statement) {
                let rawID = requiredText(statement, 0)
                if !incomingRawIDs.contains(rawID) { removedIDs.append(rawID) }
            }
            try ensureLocalUser()
            try insertImportedTasks(data.tasks, replacingExisting: true)
            try deleteTaskRows(ids: removedIDs)
            try beforeCommit?()
        }
    }

    private func insertImportedTasks(_ tasks: [PlannerTask], replacingExisting: Bool = false) throws {
        // Insert parents before steps even when the JSON hierarchy is unordered.
        for task in tasks.sorted(by: { ($0.parentTaskID == nil ? 0 : 1) < ($1.parentTaskID == nil ? 0 : 1) }) {
            if replacingExisting {
                try upsertTask(task)
            } else {
                try insertTask(task)
            }
        }
    }

    // MARK: - Default Data

    private func ensureDefaultSpace() throws {
        let existing = try loadSpaces()
        guard existing.isEmpty else { return }

        let now = Date()
        let spaceID = UUID()
        let space = ProjectRecord(
            id: spaceID,
            name: "我的工作",
            description: nil,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
        try saveSpace(space)

        // Create current week cycle
        let calendar = Calendar.planner
        let today = Date().startOfDay
        let weekday = calendar.component(.weekday, from: today)
        let delta = (weekday + 5) % 7
        let weekStart = calendar.date(byAdding: .day, value: -delta, to: today) ?? today
        let weekEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart

        let cycleID = UUID()
        let cycleSQL = """
        INSERT INTO cycles (id, space_id, type, start_date, end_date, created_at, updated_at)
        VALUES (?, ?, 'week', ?, ?, ?, ?);
        """
        let stmt = try prepare(cycleSQL)
        defer { sqlite3_finalize(stmt) }
        try bind(cycleID.uuidString, to: stmt, at: 1)
        try bind(spaceID.uuidString, to: stmt, at: 2)
        try bind(day: weekStart, to: stmt, at: 3)
        try bind(day: weekEnd, to: stmt, at: 4)
        try bind(date: now, to: stmt, at: 5)
        try bind(date: now, to: stmt, at: 6)
        try stepDone(stmt)
    }

    // MARK: - Private

    private func ensureLocalUser() throws {
        let sql = """
        INSERT INTO users (id, display_name, created_at, updated_at)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            display_name = excluded.display_name,
            updated_at = excluded.updated_at;
        """
        let now = Date()
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(Self.localUserID, to: statement, at: 1)
        try bind(Self.localUserName, to: statement, at: 2)
        try bind(date: now, to: statement, at: 3)
        try bind(date: now, to: statement, at: 4)
        try stepDone(statement)
    }

    private func upsertTask(_ task: PlannerTask) throws {
        let sql = """
        INSERT INTO tasks (
            id, title, description, status, priority, note_color,
            owner_id, owner_name, project_id, space_id, space_module_id, cycle_id,
            start_date, due_date, created_at, updated_at,
            deleted_at, version, last_modified_by, sync_status,
            sort_order, parent_task_id, step_order, started_at, completed_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            description = excluded.description,
            status = excluded.status,
            priority = excluded.priority,
            note_color = excluded.note_color,
            owner_id = excluded.owner_id,
            owner_name = excluded.owner_name,
            project_id = excluded.project_id,
            space_id = excluded.space_id,
            space_module_id = excluded.space_module_id,
            cycle_id = excluded.cycle_id,
            start_date = excluded.start_date,
            due_date = excluded.due_date,
            updated_at = excluded.updated_at,
            deleted_at = excluded.deleted_at,
            version = excluded.version,
            last_modified_by = excluded.last_modified_by,
            sync_status = excluded.sync_status,
            sort_order = excluded.sort_order,
            parent_task_id = excluded.parent_task_id,
            step_order = excluded.step_order,
            started_at = excluded.started_at,
            completed_at = excluded.completed_at;
        """
        let record = ScheduleItemRecord(task: task, createdAt: task.createdAt, updatedAt: task.updatedAt)
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var idx: Int32 = 1
        try bind(record.id.uuidString, to: statement, at: idx); idx += 1
        try bind(record.title, to: statement, at: idx); idx += 1
        try bind(record.description, to: statement, at: idx); idx += 1
        try bind(record.status.rawValue, to: statement, at: idx); idx += 1
        try bind(record.priority.rawValue, to: statement, at: idx); idx += 1
        try bind(record.noteColor.rawValue, to: statement, at: idx); idx += 1
        try bind(Self.localUserID, to: statement, at: idx); idx += 1
        try bind(record.ownerName, to: statement, at: idx); idx += 1
        try bind(record.projectID?.uuidString, to: statement, at: idx); idx += 1
        try bind(task.spaceID?.uuidString, to: statement, at: idx); idx += 1
        try bind(task.spaceModuleID?.uuidString, to: statement, at: idx); idx += 1
        try bind(task.cycleID?.uuidString, to: statement, at: idx); idx += 1
        try bind(day: record.startDate, to: statement, at: idx); idx += 1
        try bind(day: record.dueDate, to: statement, at: idx); idx += 1
        try bind(date: record.createdAt, to: statement, at: idx); idx += 1
        try bind(date: record.updatedAt, to: statement, at: idx); idx += 1
        try bind(date: record.deletedAt, to: statement, at: idx); idx += 1
        try bind(record.version, to: statement, at: idx); idx += 1
        try bind(Self.localUserID, to: statement, at: idx); idx += 1
        try bind(record.syncStatus.rawValue, to: statement, at: idx); idx += 1
        try bind(record.sortOrder, to: statement, at: idx); idx += 1
        try bind(record.parentTaskID?.uuidString, to: statement, at: idx); idx += 1
        try bind(record.stepOrder, to: statement, at: idx); idx += 1
        try bind(date: record.startedAt, to: statement, at: idx); idx += 1
        try bind(date: record.completedAt, to: statement, at: idx)
        try stepDone(statement)
    }

    private func insertTask(_ task: PlannerTask) throws {
        let sql = """
        INSERT INTO tasks (
            id, title, description, status, priority, note_color,
            owner_id, owner_name, project_id, space_id, space_module_id, cycle_id,
            start_date, due_date, created_at, updated_at,
            deleted_at, version, last_modified_by, sync_status,
            sort_order, parent_task_id, step_order, started_at, completed_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        let record = ScheduleItemRecord(task: task, createdAt: task.createdAt, updatedAt: task.updatedAt)
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var idx: Int32 = 1
        try bind(record.id.uuidString, to: statement, at: idx); idx += 1
        try bind(record.title, to: statement, at: idx); idx += 1
        try bind(record.description, to: statement, at: idx); idx += 1
        try bind(record.status.rawValue, to: statement, at: idx); idx += 1
        try bind(record.priority.rawValue, to: statement, at: idx); idx += 1
        try bind(record.noteColor.rawValue, to: statement, at: idx); idx += 1
        try bind(Self.localUserID, to: statement, at: idx); idx += 1
        try bind(record.ownerName, to: statement, at: idx); idx += 1
        try bind(record.projectID?.uuidString, to: statement, at: idx); idx += 1
        try bind(task.spaceID?.uuidString, to: statement, at: idx); idx += 1
        try bind(task.spaceModuleID?.uuidString, to: statement, at: idx); idx += 1
        try bind(task.cycleID?.uuidString, to: statement, at: idx); idx += 1
        try bind(day: record.startDate, to: statement, at: idx); idx += 1
        try bind(day: record.dueDate, to: statement, at: idx); idx += 1
        try bind(date: record.createdAt, to: statement, at: idx); idx += 1
        try bind(date: record.updatedAt, to: statement, at: idx); idx += 1
        try bind(date: record.deletedAt, to: statement, at: idx); idx += 1
        try bind(record.version, to: statement, at: idx); idx += 1
        try bind(Self.localUserID, to: statement, at: idx); idx += 1
        try bind(record.syncStatus.rawValue, to: statement, at: idx); idx += 1
        try bind(record.sortOrder, to: statement, at: idx); idx += 1
        try bind(record.parentTaskID?.uuidString, to: statement, at: idx); idx += 1
        try bind(record.stepOrder, to: statement, at: idx); idx += 1
        try bind(date: record.startedAt, to: statement, at: idx); idx += 1
        try bind(date: record.completedAt, to: statement, at: idx)
        try stepDone(statement)
    }

    // MARK: - SQLite Helpers

    private func transaction(_ work: () throws -> Void) throws {
        let savepoint = "seqra_" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        try execute("SAVEPOINT \(savepoint);")
        do {
            try work()
            try execute("RELEASE SAVEPOINT \(savepoint);")
        } catch {
            try? execute("ROLLBACK TO SAVEPOINT \(savepoint);")
            try? execute("RELEASE SAVEPOINT \(savepoint);")
            throw error
        }
    }

    private func execute(_ sql: String) throws {
        try database.execute(sql)
    }

    private func rowCount(in table: String) throws -> Int {
        let statement = try prepare("SELECT COUNT(*) FROM \(table);")
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let connection = database.connection else {
            throw RepositoryError.databaseUnavailable
        }

        var statement: OpaquePointer?
        if sqlite3_prepare_v2(connection, sql, -1, &statement, nil) != SQLITE_OK {
            throw RepositoryError.prepareFailed(lastErrorMessage)
        }

        guard let statement else {
            throw RepositoryError.prepareFailed("SQLite did not return a statement")
        }
        return statement
    }

    private func nextRow(_ statement: OpaquePointer) throws -> Bool {
        let code = sqlite3_step(statement)
        guard code == SQLITE_ROW || code == SQLITE_DONE else {
            throw RepositoryError.stepFailed("SQLite read failed (code \(code)): \(lastErrorMessage)")
        }
        return code == SQLITE_ROW
    }

    private func stepDone(_ statement: OpaquePointer) throws {
        if sqlite3_step(statement) != SQLITE_DONE {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
    }

    private func bind(_ value: String?, to statement: OpaquePointer, at index: Int32) throws {
        let result: Int32
        if let value {
            result = sqlite3_bind_text(statement, index, value, -1, Self.transient)
        } else {
            result = sqlite3_bind_null(statement, index)
        }

        if result != SQLITE_OK {
            throw RepositoryError.bindFailed(lastErrorMessage)
        }
    }

    private func bind(_ value: Int, to statement: OpaquePointer, at index: Int32) throws {
        if sqlite3_bind_int(statement, index, Int32(value)) != SQLITE_OK {
            throw RepositoryError.bindFailed(lastErrorMessage)
        }
    }

    private func bind(_ value: Double, to statement: OpaquePointer, at index: Int32) throws {
        if sqlite3_bind_double(statement, index, value) != SQLITE_OK {
            throw RepositoryError.bindFailed(lastErrorMessage)
        }
    }

    private func bind(day date: Date, to statement: OpaquePointer, at index: Int32) throws {
        try bind(DateFormatter.plannerDay.string(from: date), to: statement, at: index)
    }

    private func bind(date: Date?, to statement: OpaquePointer, at index: Int32) throws {
        try bind(date.map(SyncTimestamp.string(from:)), to: statement, at: index)
    }

    private func requiredText(_ statement: OpaquePointer, _ index: Int32) -> String {
        optionalText(statement, index) ?? ""
    }

    private func optionalText(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let text = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: text)
    }

    private func decodeDate(_ value: String) throws -> Date {
        try SyncTimestamp.dayOrTimestamp(from: value, field: "SQLite.date")
    }

    private var lastErrorMessage: String {
        guard let connection = database.connection, let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }
}
