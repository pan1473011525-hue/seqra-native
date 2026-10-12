import Foundation
import SQLite3
import XCTest

@MainActor
final class InvalidIdentityTests: XCTestCase {
    func testInvalidStoredIDsAreSkippedWithoutCreatingNewIdentities() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let database = workspace.database
        let repository = try SQLitePlannerRepository(database: database)
        let daily = try SQLiteDailyBoardRepository(database: database)
        let canvas = try SQLiteTaskCanvasRepository(database: database)
        let valid = try TestWorkspace.task(title: "Keep identity")
        let malformed = try TestWorkspace.task(title: "Invalid identity")
        try repository.saveTasks([valid, malformed])
        try database.execute("UPDATE tasks SET id = 'invalid-task-id' WHERE id = '\(malformed.id.uuidString)';")
        let canvasID = UUID()
        try database.execute("""
        INSERT INTO daily_task_placements (id, date, task_id, created_at, updated_at)
        VALUES ('valid-placement', '2026-08-24', '\(valid.id.uuidString)', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z'),
               ('invalid-placement', '2026-08-24', 'invalid-task-id', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
        INSERT INTO task_canvas_items (id, task_id, item_type, x, y, width, height, created_at, updated_at)
        VALUES ('\(canvasID.uuidString)', '\(valid.id.uuidString)', 'text', 0, 0, 120, 80, '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z'),
               ('invalid-canvas-id', '\(valid.id.uuidString)', 'text', 0, 0, 120, 80, '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
        """)
        let day = try TestWorkspace.date(2026, 8, 24)
        for _ in 0..<2 {
            XCTAssertEqual(try repository.loadTasks().map(\.id), [valid.id])
            XCTAssertEqual(try daily.fetchDailyTaskItems(date: day).map(\.task.id), [valid.id])
            XCTAssertEqual(try canvas.loadItems(taskId: valid.id).map(\.id), [canvasID])
        }
        try repository.saveTasks(repository.loadTasks())
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        XCTAssertEqual(sqlite3_prepare_v2(database.connection, "SELECT COUNT(*) FROM tasks;", -1, &statement, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
        XCTAssertEqual(sqlite3_column_int(statement, 0), 2, "Read and save must not create replacement task identities")
        print("PASS invalid SQLite task/canvas identities are logged and skipped on repeated reads without adding rows")
    }
}
