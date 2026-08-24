import Foundation

@main
struct DailyFocusRepositoryValidation {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("seqra-daily-focus-\(UUID().uuidString)", isDirectory: true)
        let databaseURL = root.appendingPathComponent("validation.sqlite")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations")
        defer { UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations") }

        let firstTaskID = UUID()
        let secondTaskID = UUID()
        let firstDate = date(2026, 8, 24)
        let secondDate = date(2026, 8, 25)

        let database = SQLiteDatabase(databaseURL: databaseURL)
        try database.open()
        try database.execute("""
        INSERT INTO users (id, display_name, created_at, updated_at)
        VALUES ('local_user', '我', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
        """)
        try insertTask(firstTaskID, into: database)
        try insertTask(secondTaskID, into: database)
        let repository = try SQLiteDailyBoardRepository(database: database)

        try repository.addTaskToDailyBoard(taskId: firstTaskID.uuidString, date: firstDate)
        try repository.addTaskToDailyBoard(taskId: secondTaskID.uuidString, date: firstDate)
        try require(try repository.fetchDailyPlacements(date: firstDate).map(\.taskId) == [
            firstTaskID.uuidString,
            secondTaskID.uuidString
        ], "Daily Focus add/order failed")

        try repository.updateDailyOrder(
            date: firstDate,
            orderedTaskIds: [secondTaskID.uuidString, firstTaskID.uuidString]
        )
        try require(try repository.fetchDailyPlacements(date: firstDate).map(\.taskId) == [
            secondTaskID.uuidString,
            firstTaskID.uuidString
        ], "Daily Focus reorder failed")

        try repository.addTaskToDailyBoard(taskId: firstTaskID.uuidString, date: secondDate)
        try repository.removeTaskFromDailyBoard(taskId: secondTaskID.uuidString, date: firstDate)
        try require(try repository.fetchDailyPlacements(date: firstDate).map(\.taskId) == [firstTaskID.uuidString],
                "Daily Focus remove failed")
        try require(try repository.fetchDailyPlacements(date: secondDate).map(\.taskId) == [firstTaskID.uuidString],
                "Daily Focus date isolation failed")

        let operations = DailyFocusMutationQueue.load().map(\.operation)
        try require(operations.contains(.add) && operations.contains(.remove) && operations.contains(.reorder),
                "Daily Focus mutations were not queued for LAN sync")

        try database.close()
        print("Daily Focus repository validation passed: add, remove, reorder, date isolation and sync mutation queue")
    }

    private static func insertTask(_ id: UUID, into database: SQLiteDatabase) throws {
        let day = "2026-08-24"
        let timestamp = "2026-08-24T00:00:00Z"
        try database.execute("""
        INSERT INTO tasks (
            id, title, description, status, priority, note_color,
            owner_id, owner_name, start_date, due_date, created_at,
            updated_at, version, last_modified_by, sync_status, sort_order
        ) VALUES (
            '\(id.uuidString)', 'Validation task', '', '待开始', '中', 'paper',
            'local_user', '我', '\(day)', '\(day)', '\(timestamp)',
            '\(timestamp)', 1, 'validation', 'synced', 0
        );
        """)
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.planner.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else {
            throw ValidationError.failed(message)
        }
    }

    private enum ValidationError: Error {
        case failed(String)
    }
}
