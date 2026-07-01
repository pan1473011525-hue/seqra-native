import Foundation
import SQLite3

final class SQLitePlannerRepository: PlannerRepository {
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
    private let timestampFormatter = ISO8601DateFormatter()

    init(database: SQLiteDatabase = SQLiteDatabase()) throws {
        self.database = database
        try database.open()
        try ensureLocalUser()
    }

    func loadTasks() throws -> [PlannerTask] {
        let sql = """
        SELECT id, title, description, module, status, priority, note_color,
               owner_id, owner_name, project_id, start_date, due_date,
               created_at, updated_at, deleted_at, version, last_modified_by,
               sync_status, sort_order
        FROM tasks
        ORDER BY start_date ASC, sort_order ASC, title ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var tasks: [PlannerTask] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let task = PlannerTask(
                id: UUID(uuidString: requiredText(statement, 0)) ?? UUID(),
                title: requiredText(statement, 1),
                module: requiredText(statement, 3),
                owner: requiredText(statement, 8),
                start: decodeDate(requiredText(statement, 10)),
                end: decodeDate(requiredText(statement, 11)),
                createdAt: decodeDate(requiredText(statement, 12)),
                order: sqlite3_column_double(statement, 18),
                priority: TaskPriority(rawValue: requiredText(statement, 5)) ?? .medium,
                status: TaskStatus(rawValue: requiredText(statement, 4)) ?? .todo,
                noteColor: NoteColor(rawValue: requiredText(statement, 6)) ?? .paper,
                note: requiredText(statement, 2),
                deletedAt: optionalText(statement, 14).map(decodeDate),
                updatedAt: decodeDate(requiredText(statement, 13)),
                version: Int(sqlite3_column_int(statement, 15)),
                syncStatus: SyncStatus(rawValue: requiredText(statement, 17)) ?? .synced,
                lastModifiedBy: requiredText(statement, 16)
            )
            tasks.append(task)
        }

        return tasks
    }

    func changeToken() throws -> String {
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

        return [
            String(sqlite3_column_int(statement, 0)),
            requiredText(statement, 1),
            requiredText(statement, 2),
            String(sqlite3_column_int(statement, 3))
        ].joined(separator: "|")
    }

    func loadModules() throws -> [String] {
        let sql = """
        SELECT name
        FROM modules
        WHERE deleted_at IS NULL
        ORDER BY sort_order ASC, name ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var modules: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            modules.append(requiredText(statement, 0))
        }
        return modules
    }

    func saveTask(_ task: PlannerTask) throws {
        try ensureLocalUser()
        try upsertModule(task.module, sortOrder: task.order)
        try upsertTask(task)
    }

    func saveTasks(_ tasks: [PlannerTask]) throws {
        try transaction {
            try execute("DELETE FROM tasks;")
            try ensureLocalUser()
            for task in tasks {
                try upsertModule(task.module, sortOrder: task.order)
                try insertTask(task)
            }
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

    func saveModules(_ modules: [String]) throws {
        try transaction {
            try execute("DELETE FROM modules;")
            for (index, module) in unique(modules).enumerated() {
                try upsertModule(module, sortOrder: Double((index + 1) * 10))
            }
        }
    }

    func exportLegacyJSON() throws -> PlannerData {
        PlannerData(tasks: try loadTasks(), modules: try loadModules())
    }

    func hasExistingPlannerData() throws -> Bool {
        try rowCount(in: "tasks") > 0 || rowCount(in: "modules") > 0
    }

    func importLegacyJSON(_ data: PlannerData) throws {
        try importLegacyJSON(data, beforeCommit: nil)
    }

    func importLegacyJSON(_ data: PlannerData, beforeCommit: (() throws -> Void)?) throws {
        try transaction {
            try execute("DELETE FROM tasks;")
            try execute("DELETE FROM modules;")
            try ensureLocalUser()

            for (index, module) in unique(data.modules + data.tasks.map(\.module)).enumerated() {
                try upsertModule(module, sortOrder: Double((index + 1) * 10))
            }
            for task in data.tasks {
                try insertTask(task)
            }

            try beforeCommit?()
        }
    }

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

    private func upsertModule(_ name: String, sortOrder: Double) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let sql = """
        INSERT INTO modules (id, name, sort_order, created_at, updated_at, deleted_at)
        VALUES (?, ?, ?, ?, ?, NULL)
        ON CONFLICT(name) DO UPDATE SET
            sort_order = excluded.sort_order,
            updated_at = excluded.updated_at,
            deleted_at = NULL;
        """
        let now = Date()
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(UUID().uuidString, to: statement, at: 1)
        try bind(trimmed, to: statement, at: 2)
        try bind(sortOrder, to: statement, at: 3)
        try bind(date: now, to: statement, at: 4)
        try bind(date: now, to: statement, at: 5)
        try stepDone(statement)
    }

    private func upsertTask(_ task: PlannerTask) throws {
        let sql = """
        INSERT INTO tasks (
            id, title, description, module, status, priority, note_color,
            owner_id, owner_name, project_id, start_date, due_date,
            created_at, updated_at, deleted_at, version, last_modified_by,
            sync_status, sort_order
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            description = excluded.description,
            module = excluded.module,
            status = excluded.status,
            priority = excluded.priority,
            note_color = excluded.note_color,
            owner_id = excluded.owner_id,
            owner_name = excluded.owner_name,
            project_id = excluded.project_id,
            start_date = excluded.start_date,
            due_date = excluded.due_date,
            updated_at = excluded.updated_at,
            deleted_at = excluded.deleted_at,
            version = tasks.version + 1,
            last_modified_by = excluded.last_modified_by,
            sync_status = excluded.sync_status,
            sort_order = excluded.sort_order;
        """
        try bindTask(task, to: sql, syncStatus: .synced)
    }

    private func insertTask(_ task: PlannerTask) throws {
        let sql = """
        INSERT INTO tasks (
            id, title, description, module, status, priority, note_color,
            owner_id, owner_name, project_id, start_date, due_date,
            created_at, updated_at, deleted_at, version, last_modified_by,
            sync_status, sort_order
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        try bindTask(task, to: sql, syncStatus: .synced)
    }

    private func bindTask(_ task: PlannerTask, to sql: String, syncStatus: SyncStatus) throws {
        let now = Date()
        let record = ScheduleItemRecord(task: task, createdAt: task.createdAt, updatedAt: now)
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(record.id.uuidString, to: statement, at: 1)
        try bind(record.title, to: statement, at: 2)
        try bind(record.description, to: statement, at: 3)
        try bind(record.module, to: statement, at: 4)
        try bind(record.status.rawValue, to: statement, at: 5)
        try bind(record.priority.rawValue, to: statement, at: 6)
        try bind(record.noteColor.rawValue, to: statement, at: 7)
        try bind(Self.localUserID, to: statement, at: 8)
        try bind(record.ownerName, to: statement, at: 9)
        try bind(record.projectID?.uuidString, to: statement, at: 10)
        try bind(day: record.startDate, to: statement, at: 11)
        try bind(day: record.dueDate, to: statement, at: 12)
        try bind(date: record.createdAt, to: statement, at: 13)
        try bind(date: record.updatedAt, to: statement, at: 14)
        try bind(date: record.deletedAt, to: statement, at: 15)
        try bind(record.version, to: statement, at: 16)
        try bind(Self.localUserID, to: statement, at: 17)
        try bind(syncStatus.rawValue, to: statement, at: 18)
        try bind(record.sortOrder, to: statement, at: 19)
        try stepDone(statement)
    }

    private func transaction(_ work: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try work()
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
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
        try bind(date.map(timestampFormatter.string(from:)), to: statement, at: index)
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

    private func decodeDate(_ value: String) -> Date {
        DateFormatter.plannerDay.date(from: value)
            ?? timestampFormatter.date(from: value)
            ?? Date()
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }
    }

    private var lastErrorMessage: String {
        guard let connection = database.connection, let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }
}
