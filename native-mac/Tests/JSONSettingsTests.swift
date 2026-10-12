import Foundation
import XCTest

@MainActor
final class JSONSettingsTests: XCTestCase {
    func testSettingsImportUsesActualRepositorySnapshotAndReportsFailures() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let original = try TestWorkspace.task(title: "Before import")
        try repository.saveTask(original)
        var errors: [String] = []
        let store = PlannerStore(repository: repository, writeFailureReporter: { errors.append($0) })
        let exported = workspace.root.appendingPathComponent("export.json")
        XCTAssertTrue(store.exportData(to: exported))
        XCTAssertEqual(try JSONDecoder.planner.decode(PlannerData.self, from: Data(contentsOf: exported)).tasks.map(\.id), [original.id])
        let incoming = try TestWorkspace.task(title: "Imported")
        let imported = workspace.root.appendingPathComponent("import.json")
        try JSONEncoder.planner.encode(PlannerData(tasks: [incoming])).write(to: imported)
        XCTAssertTrue(store.importData(from: imported))
        XCTAssertEqual(try repository.loadTasks().map(\.id), [incoming.id])
        let backup = repository.makeBackupService()
        let saved = try XCTUnwrap(backup.listBackups().first)
        XCTAssertEqual(saved.url.deletingLastPathComponent().resolvingSymlinksInPath(), workspace.root.appendingPathComponent("backups", isDirectory: true).resolvingSymlinksInPath())
        XCTAssertEqual(backup.validateBackup(at: saved.url).taskCount, 1)
        XCTAssertTrue(errors.isEmpty)
        XCTAssertFalse(store.exportData(to: workspace.root.appendingPathComponent("missing/output.json")))
        XCTAssertTrue(errors.last?.contains("JSON 导出失败") == true)
        try Data("invalid JSON".utf8).write(to: imported)
        XCTAssertFalse(store.importData(from: imported))
        XCTAssertTrue(errors.last?.contains("JSON 导入失败") == true)
        XCTAssertEqual(try repository.loadTasks().map(\.id), [incoming.id])
        print("PASS Settings JSON actions use injected database snapshot and surface read/write failures")
    }

    func testFailedProtectionBackupPreventsImport() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try repository.saveTask(task)
        let backupPath = workspace.root.appendingPathComponent("backups")
        try Data("block backup directory".utf8).write(to: backupPath)
        let url = workspace.root.appendingPathComponent("empty.json")
        try JSONEncoder.planner.encode(PlannerData(tasks: [])).write(to: url)
        var errors: [String] = []
        let store = PlannerStore(repository: repository, writeFailureReporter: { errors.append($0) })
        XCTAssertFalse(store.importData(from: url))
        XCTAssertEqual(try repository.loadTasks().map(\.id), [task.id])
        XCTAssertTrue(errors.last?.contains("保护备份失败") == true)
    }
}
