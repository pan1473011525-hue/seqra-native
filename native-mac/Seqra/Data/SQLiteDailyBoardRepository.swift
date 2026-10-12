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
        while try nextRow(statement) {
            placements.append(try decodePlacement(statement))
        }
        return placements
    }

    /// Server and local entries share the date+task identity. A newer server row wins
    /// only when it represents the same relation, so a remote Focus never creates a duplicate.
    func mergeRemoteDailyPlacements(_ placements: [DailyTaskPlacement]) throws {
        try transaction {
            for placement in placements {
                guard let local = try findPlacement(date: placement.date, taskId: placement.taskId), local.updatedAt > placement.updatedAt else {
                    let sql = """
                    INSERT INTO daily_task_placements (id, date, task_id, sort_order, created_at, updated_at, deleted_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(date, task_id) DO UPDATE SET
                        id = excluded.id,
                        sort_order = excluded.sort_order,
                        updated_at = excluded.updated_at,
                        deleted_at = excluded.deleted_at;
                    """
                    let statement = try prepare(sql)
                    defer { sqlite3_finalize(statement) }
                    try bind(placement.id, to: statement, at: 1)
                    try bind(placement.date, to: statement, at: 2)
                    try bind(placement.taskId, to: statement, at: 3)
                    try bind(placement.sortOrder, to: statement, at: 4)
                    try bind(date: placement.createdAt, to: statement, at: 5)
                    try bind(date: placement.updatedAt, to: statement, at: 6)
                    try bind(placement.deletedAt.map { SyncTimestamp.string(from: $0) }, to: statement, at: 7)
                    try stepDone(statement)
                    continue
                }
            }
        }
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
            let sortOrder = try maxSortOrder(for: dayString) + 10
            if try insertOrRestorePlacement(
                taskId: taskId,
                dayString: dayString,
                sortOrder: sortOrder,
                now: now
            ) == false {
                throw RepositoryError.duplicatePlacement(
                    "Task \(taskId) is already on the daily board for \(dayString)"
                )
            }
        }
        if let placement = try findPlacement(date: dayString, taskId: taskId) {
            DailyFocusMutationQueue.enqueue(DailyFocusMutation(operation: .add, placement: placement))
        }
    }

    /// Adds several placements as one database operation. Existing active
    /// placements are skipped, while soft-deleted placements are restored at
    /// the end of the current list. The input order is preserved.
    func addTasksToDailyBoard(taskIds: [String], date: Date) throws {
        var seenTaskIDs: Set<String> = []
        let uniqueTaskIDs = taskIds.filter { seenTaskIDs.insert($0).inserted }
        guard !uniqueTaskIDs.isEmpty else { return }

        let dayString = DateFormatter.plannerDay.string(from: date)
        let now = Date()
        var addedTaskIDs: [String] = []

        try transaction {
            var nextSortOrder = try maxSortOrder(for: dayString)
            for taskID in uniqueTaskIDs {
                let proposedSortOrder = nextSortOrder + 10
                if try insertOrRestorePlacement(
                    taskId: taskID,
                    dayString: dayString,
                    sortOrder: proposedSortOrder,
                    now: now
                ) {
                    nextSortOrder = proposedSortOrder
                    addedTaskIDs.append(taskID)
                }
            }
        }

        guard !addedTaskIDs.isEmpty else { return }
        let addedIDSet = Set(addedTaskIDs)
        for placement in try fetchDailyPlacements(date: date) where addedIDSet.contains(placement.taskId) {
            DailyFocusMutationQueue.enqueue(DailyFocusMutation(operation: .add, placement: placement))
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
        if let placement = try findPlacement(date: dayString, taskId: taskId) {
            DailyFocusMutationQueue.enqueue(DailyFocusMutation(operation: .remove, placement: placement))
        }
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
        let orderItems = try fetchDailyPlacements(date: date).map {
            DailyFocusMutation.OrderItem(id: $0.id, sortOrder: $0.sortOrder)
        }
        DailyFocusMutationQueue.enqueue(DailyFocusMutation(
            operation: .reorder,
            date: dayString,
            orderItems: orderItems
        ))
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

        guard try nextRow(statement) else { return nil }
        return try decodePlacement(statement)
    }

    private func fetchTasks(ids: [String]) throws -> [String: PlannerTask] {
        guard !ids.isEmpty else { return [:] }

        let placeholders = ids.map { _ in "?" }.joined(separator: ",")
        let sql = """
        SELECT id, title, description, status, priority, note_color,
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
        while try nextRow(statement) {
            guard let id = UUID(uuidString: requiredText(statement, 0)) else {
                NSLog("[SQLiteTasks] Skipping invalid task id: %@", requiredText(statement, 0))
                continue
            }
            let task = PlannerTask(
                id: id,
                title: requiredText(statement, 1),
                owner: requiredText(statement, 7),
                start: try decodeDate(requiredText(statement, 9)),
                end: try decodeDate(requiredText(statement, 10)),
                createdAt: try decodeDate(requiredText(statement, 11)),
                order: sqlite3_column_double(statement, 17),
                priority: TaskPriority(rawValue: requiredText(statement, 4)) ?? .medium,
                status: TaskStatus(rawValue: requiredText(statement, 3)) ?? .todo,
                noteColor: NoteColor(rawValue: requiredText(statement, 5)) ?? .paper,
                note: requiredText(statement, 2),
                deletedAt: try optionalText(statement, 13).map(decodeDate),
                updatedAt: try decodeDate(requiredText(statement, 12)),
                version: Int(sqlite3_column_int(statement, 14)),
                syncStatus: SyncStatus(rawValue: requiredText(statement, 16)) ?? .synced,
                lastModifiedBy: requiredText(statement, 15)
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

        guard try nextRow(statement) else {
            return 0
        }
        return Int(sqlite3_column_int(statement, 0))
    }

    /// Returns true when a placement was inserted or restored, and false when
    /// an active placement already existed for the same date and task.
    private func insertOrRestorePlacement(
        taskId: String,
        dayString: String,
        sortOrder: Int,
        now: Date
    ) throws -> Bool {
        if let existing = try findPlacement(date: dayString, taskId: taskId) {
            guard existing.deletedAt != nil else { return false }

            let sql = """
            UPDATE daily_task_placements
            SET deleted_at = NULL, updated_at = ?, sort_order = ?
            WHERE id = ?;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }

            try bind(date: now, to: statement, at: 1)
            try bind(sortOrder, to: statement, at: 2)
            try bind(existing.id, to: statement, at: 3)
            try stepDone(statement)
            return true
        }

        let id = UUID().uuidString
        let sql = """
        INSERT INTO daily_task_placements (id, date, task_id, sort_order, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?);
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(id, to: statement, at: 1)
        try bind(dayString, to: statement, at: 2)
        try bind(taskId, to: statement, at: 3)
        try bind(sortOrder, to: statement, at: 4)
        try bind(date: now, to: statement, at: 5)
        try bind(date: now, to: statement, at: 6)

        let result = sqlite3_step(statement)
        if result == SQLITE_CONSTRAINT {
            throw RepositoryError.duplicatePlacement(
                "Task \(taskId) is already on the daily board for \(dayString)"
            )
        }
        guard result == SQLITE_DONE else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
        return true
    }

    private func decodePlacement(_ statement: OpaquePointer) throws -> DailyTaskPlacement {
        DailyTaskPlacement(
            id: requiredText(statement, 0),
            date: requiredText(statement, 1),
            taskId: requiredText(statement, 2),
            sortOrder: Int(sqlite3_column_int(statement, 3)),
            createdAt: try decodeTimestamp(requiredText(statement, 4)),
            updatedAt: try decodeTimestamp(requiredText(statement, 5)),
            deletedAt: try optionalText(statement, 6).map(decodeTimestamp)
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

    private func bind(date: Date, to statement: OpaquePointer, at index: Int32) throws {
        try bind(SyncTimestamp.string(from: date), to: statement, at: index)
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

    private func decodeTimestamp(_ value: String) throws -> Date {
        try SyncTimestamp.date(from: value, field: "SQLite.timestamp")
    }

    private var lastErrorMessage: String {
        guard let connection = database.connection, let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }
}
