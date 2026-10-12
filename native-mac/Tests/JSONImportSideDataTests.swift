import Foundation
import SQLite3
import XCTest

@MainActor
final class JSONImportSideDataTests: XCTestCase {
    func testExplicitReplacementRetainsMatchingTaskSideData() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var kept = try TestWorkspace.task(title: "Keep")
        let removed = try TestWorkspace.task(title: "Remove")
        let added = try TestWorkspace.task(title: "New")
        try repository.saveTasks([kept, removed])
        try repository.saveTaskFolderURL(workspace.root, for: kept.id)
        kept.note = "Existing activity"
        try repository.saveTask(kept)
        let history = try repository.loadWorkActivities()
        XCTAssertEqual(history.count, 1)
        try workspace.database.execute("""
        INSERT INTO daily_task_placements (id, date, task_id, created_at, updated_at) VALUES ('removed-placement', '2026-08-24', '\(removed.id.uuidString)', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
        INSERT INTO task_canvas_items (id, task_id, item_type, x, y, width, height, created_at, updated_at) VALUES ('removed-canvas', '\(removed.id.uuidString)', 'text', 0, 0, 120, 80, '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
        """)
        kept.title = "Updated in place"
        try repository.importLegacyJSON(PlannerData(tasks: [kept, added]))
        XCTAssertEqual(Set(try repository.loadTasks().map(\.id)), [kept.id, added.id], "Import remains replacement, not merge")
        XCTAssertEqual(try repository.taskFolderURL(for: kept.id)?.standardizedFileURL, workspace.root.standardizedFileURL)
        XCTAssertEqual(try repository.loadWorkActivities().count, history.count)
        XCTAssertEqual(try repository.loadWorkActivities().first?.taskID, history.first?.taskID)
        XCTAssertEqual(try count("daily_task_placements", database: workspace.database), 0)
        XCTAssertEqual(try count("task_canvas_items", database: workspace.database), 0)
        print("PASS JSON replacement preserves matching folder/activity data and removes only absent tasks and relations")
    }

    func testInitialImportCannotRunAgainAfterTasksArePurged() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try repository.importInitialLegacyJSON(PlannerData(tasks: [task]))
        XCTAssertTrue(try repository.hasCompletedLegacyJSONMigration())
        XCTAssertThrowsError(try repository.importInitialLegacyJSON(PlannerData(tasks: [task])))
        try repository.permanentlyDeleteTask(id: task.id)
        XCTAssertThrowsError(try repository.importInitialLegacyJSON(PlannerData(tasks: [task])))
        XCTAssertTrue(try repository.loadTasks().isEmpty)
        // An explicit user import remains supported after automatic migration closes.
        try repository.importLegacyJSON(PlannerData(tasks: [task]))
        XCTAssertEqual(try repository.loadTasks().map(\.id), [task.id])
    }

    func testReplacementFailurePreservesExistingRowsAndFolderLinks() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try repository.saveTask(task)
        try repository.saveTaskFolderURL(workspace.root, for: task.id)
        XCTAssertThrowsError(try repository.importLegacyJSON(PlannerData(tasks: [])) {
            throw NSError(domain: "InjectedImportCommitFailure", code: 1)
        })
        XCTAssertEqual(try repository.loadTasks().map(\.id), [task.id])
        XCTAssertNotNil(try repository.taskFolderURL(for: task.id))
    }

    private func count(_ table: String, database: SQLiteDatabase) throws -> Int {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database.connection, "SELECT COUNT(*) FROM \(table);", -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else { throw NSError(domain: "JSONImportSideDataTests.query", code: 1) }
        return Int(sqlite3_column_int(statement, 0))
    }
}
