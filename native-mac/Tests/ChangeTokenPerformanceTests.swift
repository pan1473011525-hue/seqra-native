import Foundation
import XCTest

@MainActor
final class ChangeTokenPerformanceTests: XCTestCase {
    func testTokenMeasurement() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        try workspace.database.execute("""
        WITH RECURSIVE rows(n) AS (VALUES(1) UNION ALL SELECT n + 1 FROM rows WHERE n < 20000)
        INSERT INTO tasks (id, title, status, priority, note_color, start_date, due_date, created_at, updated_at)
        SELECT printf('00000000-0000-0000-0000-%012d', n), 'Token task ' || n, '待开始', '中', 'paper',
               '2030-01-02', '2030-01-02', '2030-01-02T00:00:00.000Z', '2030-01-02T00:00:00.000Z' FROM rows;
        INSERT INTO devices (id, device_name, platform, created_at) VALUES ('phone', 'Fixture iPhone', 'ios', '2030-01-02T00:00:00.000Z');
        """)
        let writer = SQLiteDatabase(databaseURL: workspace.database.databaseURL)
        try writer.open()
        defer {
            do { try writer.close() }
            catch { XCTFail("Writer cleanup failed: \(error)") }
        }
        let initialToken = try repository.changeToken()
        let quietStart = Date.timeIntervalSinceReferenceDate
        var token = ""
        for _ in 0..<200 { token = try repository.changeToken() }
        print(String(format: "E9_MEASURE quiet rows=20000 reads=200 milliseconds=%.3f", (Date.timeIntervalSinceReferenceDate - quietStart) * 1000))
        XCTAssertEqual(token, initialToken)
        let activeStart = Date.timeIntervalSinceReferenceDate
        var tokenChanges = 0
        for heartbeat in 0..<200 {
            try writer.execute("UPDATE devices SET last_seen_at = '\(heartbeat)' WHERE id = 'phone';")
            let next = try repository.changeToken()
            if next != token { tokenChanges += 1 }
            token = next
        }
        print(String(format: "E9_MEASURE heartbeat rows=20000 writesAndReads=200 milliseconds=%.3f tokenChanges=%d", (Date.timeIntervalSinceReferenceDate - activeStart) * 1000, tokenChanges))
        XCTAssertEqual(tokenChanges, 0, "Device heartbeat must not cause PlannerStore's task token to change")
    }

    func testCacheInvalidatesForOwnExternalAndReopenedConnections() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let local = try SQLitePlannerRepository(database: workspace.database)
        let otherDatabase = SQLiteDatabase(databaseURL: workspace.database.databaseURL)
        defer {
            do { try otherDatabase.close() }
            catch { XCTFail("Other connection cleanup failed: \(error)") }
        }
        let other = try SQLitePlannerRepository(database: otherDatabase)
        var task = try TestWorkspace.task()
        try local.saveTask(task)
        var token = try local.changeToken()
        XCTAssertEqual(try local.changeToken(), token, "A read must not invalidate the token")
        task.updatedAt = task.updatedAt.addingTimeInterval(10)
        try other.saveTask(task)
        XCTAssertNotEqual(try local.changeToken(), token, "Another connection's committed task changes must invalidate the cache")
        token = try local.changeToken()
        task.updatedAt = task.updatedAt.addingTimeInterval(10)
        try local.saveTask(task)
        XCTAssertNotEqual(try local.changeToken(), token, "This connection's own writes must invalidate the cache")
        token = try local.changeToken()
        try workspace.database.close()
        XCTAssertThrowsError(try local.changeToken())
        try other.permanentlyDeleteTask(id: task.id)
        try workspace.database.open()
        XCTAssertNotEqual(try local.changeToken(), token, "Reopening must discard cache state even when SQLite counters reset")
        print("PASS cache preserves task change detection across own writes, external writes, close/reopen and deletions")
    }
}
