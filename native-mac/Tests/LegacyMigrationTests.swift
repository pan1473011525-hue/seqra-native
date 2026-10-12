import Foundation
import XCTest

@MainActor
final class LegacyMigrationTests: XCTestCase {
    func testCompletedMigrationCannotResurrectPurgedTasks() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let legacy = LegacyJSONPlannerRepository(dataFileURL: workspace.root.appendingPathComponent("legacy.json"))
        let task = try TestWorkspace.task()
        try legacy.importLegacyJSON(PlannerData(tasks: [task]))
        let first = try PlannerMigration.migrateIfNeeded(legacyRepository: legacy, sqliteRepositoryProvider: { repository })
        XCTAssertEqual(first.status, .migrated)
        XCTAssertTrue(try repository.hasCompletedLegacyJSONMigration())
        try repository.permanentlyDeleteTask(id: task.id)
        try workspace.database.close()
        try workspace.database.open()
        // If the old file were opened again this deliberately invalid JSON would
        // fail startup. The completed marker must win even with no task rows.
        try Data("obsolete invalid JSON".utf8).write(to: legacy.dataFileURL)
        let second = try PlannerMigration.migrateIfNeeded(legacyRepository: legacy, sqliteRepositoryProvider: { repository })
        XCTAssertEqual(second.status, .skippedMigrationAlreadyCompleted)
        XCTAssertTrue(try repository.loadTasks().isEmpty)
        XCTAssertEqual(try String(contentsOf: legacy.dataFileURL, encoding: .utf8), "obsolete invalid JSON")
        print("PASS persisted legacy migration marker prevents resurrection after permanent delete and reopen")
    }

    func testExistingSQLiteAndMissingJSONBothPersistFinalDecision() async throws {
        for hasExistingTask in [false, true] {
            let workspace = try TestWorkspace()
            defer { workspace.cleanUp() }
            let repository = try SQLitePlannerRepository(database: workspace.database)
            let legacy = LegacyJSONPlannerRepository(dataFileURL: workspace.root.appendingPathComponent("legacy.json"))
            let task = try TestWorkspace.task()
            if hasExistingTask {
                try repository.saveTask(task)
                try Data("unreadable obsolete JSON".utf8).write(to: legacy.dataFileURL)
            }
            let first = try PlannerMigration.migrateIfNeeded(legacyRepository: legacy, sqliteRepositoryProvider: { repository })
            XCTAssertEqual(first.status, hasExistingTask ? .skippedSQLiteAlreadyHasData : .skippedLegacyFileMissing)
            XCTAssertTrue(try repository.hasCompletedLegacyJSONMigration())
            try repository.permanentlyDeleteTask(id: task.id)
            try legacy.importLegacyJSON(PlannerData(tasks: [task]))
            XCTAssertEqual(try PlannerMigration.migrateIfNeeded(legacyRepository: legacy, sqliteRepositoryProvider: { repository }).status, .skippedMigrationAlreadyCompleted)
            XCTAssertTrue(try repository.loadTasks().isEmpty)
        }
    }

    func testImportFailureRollsBackTasksAndCompletionMarkerTogether() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        XCTAssertThrowsError(try repository.importLegacyJSON(PlannerData(tasks: [task])) {
            try repository.markLegacyJSONMigrationCompleted()
            throw NSError(domain: "InjectedLegacyBackupFailure", code: 1)
        })
        XCTAssertFalse(try repository.hasCompletedLegacyJSONMigration())
        XCTAssertTrue(try repository.loadTasks().isEmpty)
        print("PASS failed legacy import rolls back tasks and completion marker together")
    }
}
