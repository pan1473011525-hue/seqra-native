import Foundation
import SQLite3
import XCTest

@MainActor
final class PermanentDeletionTests: XCTestCase {
    func testSingleAndBatchDeletionRemoveDependentRows() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let first = try TestWorkspace.task(title: "First")
        let second = try TestWorkspace.task(title: "Second")
        try repository.saveTasks([first, second])
        try addRelations(for: [first, second], database: workspace.database)
        try repository.permanentlyDeleteTask(id: first.id)
        for table in ["tasks", "daily_task_placements", "task_canvas_items"] {
            XCTAssertEqual(try count(table, database: workspace.database), 1, table)
        }
        try repository.permanentlyDeleteTasks(ids: [second.id])
        for table in ["tasks", "daily_task_placements", "task_canvas_items"] {
            XCTAssertEqual(try count(table, database: workspace.database), 0, table)
        }
        print("PASS single and batch permanent deletion leave no placement or canvas orphan rows")
    }

    func testFailedTaskDeleteRollsBackDependentRowRemoval() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try repository.saveTask(task)
        try addRelations(for: [task], database: workspace.database)
        try workspace.database.execute("CREATE TRIGGER injected_delete_failure BEFORE DELETE ON tasks BEGIN SELECT RAISE(ABORT, 'injected delete failure'); END;")
        XCTAssertThrowsError(try repository.permanentlyDeleteTask(id: task.id))
        for table in ["tasks", "daily_task_placements", "task_canvas_items"] {
            XCTAssertEqual(try count(table, database: workspace.database), 1, table)
        }
        print("PASS failed task delete restores placement and canvas rows in the same transaction")
    }

    private func addRelations(for tasks: [PlannerTask], database: SQLiteDatabase) throws {
        for task in tasks {
            try database.execute("""
            INSERT INTO daily_task_placements (id, date, task_id, created_at, updated_at) VALUES ('\(UUID().uuidString)', '2026-08-24', '\(task.id.uuidString)', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            INSERT INTO task_canvas_items (id, task_id, item_type, x, y, width, height, created_at, updated_at) VALUES ('\(UUID().uuidString)', '\(task.id.uuidString)', 'text', 0, 0, 120, 80, '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            """)
        }
    }

    private func count(_ table: String, database: SQLiteDatabase) throws -> Int {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database.connection, "SELECT COUNT(*) FROM \(table);", -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else {
            throw NSError(domain: "PermanentDeletionTests.query", code: 1)
        }
        return Int(sqlite3_column_int(statement, 0))
    }
}
