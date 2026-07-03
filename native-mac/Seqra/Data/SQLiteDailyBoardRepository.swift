import Foundation
import SQLite3

final class SQLiteDailyBoardRepository: DailyBoardRepository {
    enum RepositoryError: Error {
        case databaseUnavailable
        case prepareFailed(String)
        case stepFailed(String)
        case bindFailed(String)
        case taskNotFound(String)
        case duplicatePlacement(String)
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let database: SQLiteDatabase
    private let timestampFormatter = ISO8601DateFormatter()

    init(database: SQLiteDatabase = SQLiteDatabase()) throws {
        self.database = database
        try database.open()
    }

    // MARK: - DailyBoardRepository

    func fetchDailyPlacements(date: Date) throws -> [DailyTaskPlacement] {
        let dayString = DateFormatter.plannerDay.string(from: date)
        let sql = """
        SELECT id, date, task_id, sort_order, created_at, updated_at, deleted_at
        FROM daily_task_placements
        WHERE date = ? AND deleted_at IS NULL
        ORDER BY sort_order ASC, created_at ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(dayString, to: statement, at: 1)

        var placements: [DailyTaskPlacement] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            placements.append(decodePlacement(statement))
        }
        return placements
    }

    func fetchDailyTaskItems(date: Date) throws -> [DailyTaskItem] {
        let placements = try fetchDailyPlacements(date: date)
        guard !placements.isEmpty else { return [] }

        let taskIds = placements.map { $0.taskId }
        let tasks = try fetchTasks(ids: taskIds)

        return placements.compactMap { placement in
            guard let task = tasks[placement.taskId] else { return nil }
            return DailyTaskItem(placement: placement, task: task)
        }
    }

    func addTaskToDailyBoard(taskId: String, date: Date) throws {
        let dayString = DateFormatter.plannerDay.string(from: date)
        let now = Date()

        try transaction {
            // Check if a placement already exists for this date+task
            let existing = try findPlacement(date: dayString, taskId: taskId)

            if let existing {
                if existing.deletedAt == nil {
                    throw RepositoryError.duplicatePlacement(
                        "Task \(taskId) is already on the daily board for \(dayString)"
                    )
                }
                // Soft-deleted placement exists — restore it
                let sql = """
                UPDATE daily_task_placements
                SET deleted_at = NULL, updated_at = ?, sort_order = ?
                WHERE id = ?;
                """
                let statement = try prepare(sql)
                defer { sqlite3_finalize(statement) }

                let maxOrder = try maxSortOrder(for: dayString)
                try bind(date: now, to: statement, at: 1)
                try bind(maxOrder + 10, to: statement, at: 2)
                try bind(existing.id, to: statement, at: 3)
                try stepDone(statement)
            } else {
                // No existing placement — insert new
                let id = UUID().uuidString
                let sql = """
                INSERT INTO daily_task_placements (id, date, task_id, sort_order, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?);
                """
                let statement = try prepare(sql)
                defer { sqlite3_finalize(statement) }

                let maxOrder = try maxSortOrder(for: dayString)
                try bind(id, to: statement, at: 1)
                try bind(dayString, to: statement, at: 2)
                try bind(taskId, to: statement, at: 3)
                try bind(maxOrder + 10, to: statement, at: 4)
                try bind(date: now, to: statement, at: 5)
                try bind(date: now, to: statement, at: 6)

                let result = sqlite3_step(statement)
                if result == SQLITE_CONSTRAINT {
                    // Race: another concurrent insert beat us
                    throw RepositoryError.duplicatePlacement(
                        "Task \(taskId) is already on the daily board for \(dayString)"
                    )
                }
                if result != SQLITE_DONE {
                    throw RepositoryError.stepFailed(lastErrorMessage)
                }
            }
        }
    }

    func removeTaskFromDailyBoard(taskId: String, date: Date) throws {
        let dayString = DateFormatter.plannerDay.string(from: date)
        let now = Date()

        let sql = """
        UPDATE daily_task_placements
        SET deleted_at = ?, updated_at = ?
        WHERE date = ? AND task_id = ? AND deleted_at IS NULL;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(date: now, to: statement, at: 1)
        try bind(date: now, to: statement, at: 2)
        try bind(dayString, to: statement, at: 3)
        try bind(taskId, to: statement, at: 4)
        try stepDone(statement)
    }

    func updateDailyOrder(date: Date, orderedTaskIds: [String]) throws {
        let dayString = DateFormatter.plannerDay.string(from: date)
        let now = Date()

        try transaction {
            for (index, taskId) in orderedTaskIds.enumerated() {
                let sortOrder = (index + 1) * 10
                let sql = """
                UPDATE daily_task_placements
                SET sort_order = ?, updated_at = ?
                WHERE date = ? AND task_id = ? AND deleted_at IS NULL;
                """
                let statement = try prepare(sql)
                defer { sqlite3_finalize(statement) }

                try bind(sortOrder, to: statement, at: 1)
                try bind(date: now, to: statement, at: 2)
                try bind(dayString, to: statement, at: 3)
                try bind(taskId, to: statement, at: 4)
                try stepDone(statement)
            }
        }
    }

    // MARK: - Private Helpers

    private func findPlacement(date: String, taskId: String) throws -> DailyTaskPlacement? {
        let sql = """
        SELECT id, date, task_id, sort_order, created_at, updated_at, deleted_at
        FROM daily_task_placements
        WHERE date = ? AND task_id = ?;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(date, to: statement, at: 1)
        try bind(taskId, to: statement, at: 2)

        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return decodePlacement(statement)
    }

    private func fetchTasks(ids: [String]) throws -> [String: PlannerTask] {
        guard !ids.isEmpty else { return [:] }

        let placeholders = ids.map { _ in "?" }.joined(separator: ",")
        let sql = """
        SELECT id, title, description, module, status, priority, note_color,
               owner_id, owner_name, project_id, start_date, due_date,
               created_at, updated_at, deleted_at, version, last_modified_by,
               sync_status, sort_order
        FROM tasks
        WHERE id IN (\(placeholders)) AND deleted_at IS NULL;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        for (index, id) in ids.enumerated() {
            try bind(id, to: statement, at: Int32(index + 1))
        }

        var tasks: [String: PlannerTask] = [:]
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
            tasks[task.id.uuidString] = task
        }
        return tasks
    }

    private func maxSortOrder(for date: String) throws -> Int {
        let sql = """
        SELECT COALESCE(MAX(sort_order), 0)
        FROM daily_task_placements
        WHERE date = ? AND deleted_at IS NULL;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(date, to: statement, at: 1)

        guard sqlite3_step(statement) == SQLITE_ROW else {
            return 0
        }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func decodePlacement(_ statement: OpaquePointer) -> DailyTaskPlacement {
        DailyTaskPlacement(
            id: requiredText(statement, 0),
            date: requiredText(statement, 1),
            taskId: requiredText(statement, 2),
            sortOrder: Int(sqlite3_column_int(statement, 3)),
            createdAt: decodeTimestamp(requiredText(statement, 4)),
            updatedAt: decodeTimestamp(requiredText(statement, 5)),
            deletedAt: optionalText(statement, 6).map(decodeTimestamp)
        )
    }

    // MARK: - SQLite Primitives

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

    private func bind(date: Date, to statement: OpaquePointer, at index: Int32) throws {
        try bind(timestampFormatter.string(from: date), to: statement, at: index)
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

    private func decodeTimestamp(_ value: String) -> Date {
        timestampFormatter.date(from: value) ?? Date()
    }

    private var lastErrorMessage: String {
        guard let connection = database.connection, let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }
}
