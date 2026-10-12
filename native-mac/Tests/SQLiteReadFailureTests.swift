import Foundation
import SQLite3
import XCTest

@MainActor
final class SQLiteReadFailureTests: XCTestCase {
    func testInterruptedScansThrowInsteadOfReturningPartialLists() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let database = workspace.database
        let planner = try SQLitePlannerRepository(database: database)
        let daily = try SQLiteDailyBoardRepository(database: database)
        let canvas = try SQLiteTaskCanvasRepository(database: database)
        let day = try TestWorkspace.date(2026, 8, 24)
        var tasks: [PlannerTask] = []
        for index in 0..<80 { tasks.append(try TestWorkspace.task(title: "Scan \(index)")) }
        try planner.saveTasks(tasks)
        let canvasTask = try XCTUnwrap(tasks.first)
        var statements = "BEGIN;"
        for task in tasks {
            let spaceID = UUID().uuidString
            statements += """
            INSERT INTO projects (id, name, created_at, updated_at) VALUES ('\(spaceID)', 'Scan', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            INSERT INTO space_modules (id, project_id, name, created_at, updated_at) VALUES ('\(UUID().uuidString)', '\(spaceID)', 'Scan', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            INSERT INTO cycles (id, space_id, type, start_date, end_date, created_at, updated_at) VALUES ('\(UUID().uuidString)', '\(spaceID)', 'week', '2026-08-24', '2026-08-30', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            INSERT INTO daily_task_placements (id, date, task_id, created_at, updated_at) VALUES ('\(UUID().uuidString)', '2026-08-24', '\(task.id.uuidString)', '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            INSERT INTO task_canvas_items (id, task_id, item_type, x, y, width, height, created_at, updated_at) VALUES ('\(UUID().uuidString)', '\(canvasTask.id.uuidString)', 'text', 0, 0, 120, 80, '2026-08-24T00:00:00Z', '2026-08-24T00:00:00Z');
            """
        }
        try database.execute(statements + "COMMIT;")
        let connection = try XCTUnwrap(database.connection)
        try assertLateInterrupt(connection, name: "tasks") { try planner.loadTasks().count }
        try assertLateInterrupt(connection, name: "spaces") { try planner.loadSpaces().count }
        try assertLateInterrupt(connection, name: "modules") { try planner.loadSpaceModules(spaceID: nil).count }
        try assertLateInterrupt(connection, name: "cycles") { try planner.loadCycles(spaceID: nil).count }
        try assertLateInterrupt(connection, name: "daily placements") { try daily.fetchDailyPlacements(date: day).count }
        try assertLateInterrupt(connection, name: "daily task lookup") { try daily.fetchDailyTaskItems(date: day).count }
        try assertLateInterrupt(connection, name: "canvas items") { try canvas.loadItems(taskId: canvasTask.id).count }
        print("PASS seven SQLite scans reject late SQLITE_INTERRUPT instead of returning truncated lists")
    }

    func testFailedOptionalReadDoesNotLookLikeMissingFolder() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let planner = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try planner.saveTask(task)
        try planner.saveTaskFolderURL(workspace.root, for: task.id)
        let connection = try XCTUnwrap(workspace.database.connection)
        sqlite3_progress_handler(connection, 1, { _ in 1 }, nil)
        defer { sqlite3_progress_handler(connection, 0, nil, nil) }
        XCTAssertThrowsError(try planner.taskFolderURL(for: task.id))
    }

    private func assertLateInterrupt(_ connection: OpaquePointer, name: String, read: () throws -> Int) throws {
        let counters = UnsafeMutablePointer<Int>.allocate(capacity: 2)
        counters.initialize(repeating: 0, count: 2)
        defer {
            sqlite3_progress_handler(connection, 0, nil, nil)
            counters.deinitialize(count: 2)
            counters.deallocate()
        }
        sqlite3_progress_handler(connection, 1, { context in
            guard let context else { return 0 }
            let state = context.assumingMemoryBound(to: Int.self)
            state[0] += 1
            return state[1] > 0 && state[0] >= state[1] ? 1 : 0
        }, counters)
        XCTAssertEqual(try read(), 80, name)
        let totalSteps = counters[0]
        XCTAssertGreaterThan(totalSteps, 20, name)
        // Re-run the same deterministic query, interrupting in its last VM steps
        // after most rows have been read. Returning a partial array is a failure.
        counters[0] = 0
        counters[1] = totalSteps - 10
        XCTAssertThrowsError(try read(), name)
        XCTAssertEqual(sqlite3_errcode(connection), SQLITE_INTERRUPT, name)
    }
}
