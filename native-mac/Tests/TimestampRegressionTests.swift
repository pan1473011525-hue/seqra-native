import Foundation
import XCTest

@MainActor
final class TimestampRegressionTests: XCTestCase {
    func testFractionalWholeSecondAndOffsetTimestamps() async throws {
        let utc = try SyncTimestamp.date(from: "2026-10-12T13:31:00.123Z", field: "test")
        let offset = try SyncTimestamp.date(from: "2026-10-12T21:31:00.123+08:00", field: "test")
        let whole = try SyncTimestamp.date(from: "2026-10-12T13:31:00Z", field: "test")
        let wholeOffset = try SyncTimestamp.date(from: "2026-10-12T21:31:00+08:00", field: "test")
        XCTAssertEqual(utc, offset)
        XCTAssertEqual(whole, wholeOffset)
        XCTAssertEqual(utc.timeIntervalSince(whole), 0.123, accuracy: 0.000001)
        XCTAssertEqual(SyncTimestamp.string(from: utc), "2026-10-12T13:31:00.123Z")
        XCTAssertEqual(try SyncTimestamp.date(from: SyncTimestamp.string(from: utc), field: "roundtrip"), utc)
    }

    func testTaskResponseKeepsPreciseUpdateAndDeletionTimes() async throws {
        var dto = ServerTaskDTO.from(try TestWorkspace.task())
        dto.created_at = "2026-10-12T13:30:00.001Z"
        dto.updated_at = "2026-10-12T13:31:00.123Z"
        dto.deleted_at = "2026-10-12T13:31:00.123Z"
        let response = try JSONEncoder().encode(dto)
        let received = try JSONDecoder().decode(ServerTaskDTO.self, from: response)
        let expected = try SyncTimestamp.date(from: dto.updated_at, field: "expected")
        let task = try received.toPlannerTask()
        XCTAssertEqual(task.updatedAt, expected)
        XCTAssertEqual(task.deletedAt, expected)
        XCTAssertTrue(task.isDeleted)
        let roundtrip = try ServerTaskDTO.from(task).toPlannerTask()
        XCTAssertEqual(roundtrip.updatedAt, expected)
        XCTAssertEqual(roundtrip.deletedAt, expected)
        dto.created_at = nil
        XCTAssertEqual(try dto.toPlannerTask().createdAt, expected, "Missing legacy created_at uses validated updated_at, never the wall clock")
        dto.deleted_at = "invalid-but-nonempty"
        XCTAssertThrowsError(try dto.toPlannerTask())
        dto.deleted_at = nil
        dto.updated_at = "invalid-but-nonempty"
        XCTAssertThrowsError(try dto.toPlannerTask())
        print("PASS millisecond response preserves exact updated_at and deleted_at; invalid semantic dates throw")
    }

    func testWorkspaceAndDailyPlacementTimestampsRejectInvalidTombstones() async throws {
        let raw = "2026-10-12T13:31:00.123Z"
        let expected = try SyncTimestamp.date(from: raw, field: "expected")
        var space = ServerSpaceDTO(id: UUID().uuidString, name: "Space", description: nil, icon: nil,
                                   created_at: raw, updated_at: raw, deleted_at: raw, version: 1)
        var module = ServerSpaceModuleDTO(id: UUID().uuidString, project_id: space.id, name: "Module", sort_order: 10,
                                         created_at: raw, updated_at: raw, deleted_at: raw, version: 1)
        var placement = ServerDailyPlacementDTO(id: UUID().uuidString, date: "2026-10-12", task_id: UUID().uuidString,
                                               sort_order: 10, created_at: raw, updated_at: raw, deleted_at: raw)
        XCTAssertEqual(try space.toProjectRecord()?.deletedAt, expected)
        XCTAssertEqual(try module.toSpaceModuleRecord()?.deletedAt, expected)
        XCTAssertEqual(try placement.toDailyTaskPlacement()?.deletedAt, expected)
        space.deleted_at = "broken"
        module.deleted_at = "broken"
        placement.deleted_at = "broken"
        XCTAssertThrowsError(try space.toProjectRecord())
        XCTAssertThrowsError(try module.toSpaceModuleRecord())
        XCTAssertThrowsError(try placement.toDailyTaskPlacement())
    }

    func testRemoteTombstoneRemainsDeletedAfterMergeAndSQLiteReload() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var task = try TestWorkspace.task()
        task.syncStatus = .synced
        try repository.saveTask(task)
        let suiteName = "seqra.timestamp-merge.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        var response = ServerTaskDTO.from(task)
        response.updated_at = "2026-10-12T13:31:00.123Z"
        response.deleted_at = "2026-10-12T13:31:00.123Z"
        response.version = 2
        let remote = try response.toPlannerTask()
        store.mergeRemoteTasks([remote])
        let merged = try XCTUnwrap(store.tasks.first(where: { $0.id == task.id }))
        XCTAssertTrue(merged.isDeleted)
        XCTAssertEqual(merged.deletedAt, remote.deletedAt)
        XCTAssertEqual(merged.updatedAt, remote.updatedAt)
        try workspace.database.close()
        try workspace.database.open()
        let reloaded = try XCTUnwrap(repository.loadTasks().first(where: { $0.id == task.id }))
        XCTAssertTrue(reloaded.isDeleted)
        XCTAssertEqual(reloaded.deletedAt, remote.deletedAt)
        XCTAssertEqual(reloaded.updatedAt, remote.updatedAt)
        try workspace.database.execute("UPDATE tasks SET deleted_at = 'broken-date' WHERE id = '\(task.id.uuidString)'")
        XCTAssertThrowsError(try repository.loadTasks(), "Invalid persisted tombstones must not become active tasks")
        print("PASS remote millisecond tombstone survives mergeRemoteTasks and SQLite close/reopen")
    }
}
