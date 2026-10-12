import Foundation
import SQLite3
import XCTest

@MainActor
final class BackupRestoreSafetyTests: XCTestCase {
    func testRestorePreservesWALInSafetyBackupAndKeepsFourConnectionsOnOneFile() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let original = try TestWorkspace.task(title: "snapshot task")
        try repository.saveTask(original)
        let service = SQLiteBackupService(database: workspace.database)
        let snapshot = service.createManualBackup()
        XCTAssertEqual(snapshot.status, .created)
        let snapshotURL = try XCTUnwrap(snapshot.backupURL)
        var others: [SQLiteDatabase] = []
        defer { closeAll(others) }
        for _ in 0..<3 {
            let connection = SQLiteDatabase(databaseURL: workspace.database.databaseURL)
            try connection.open()
            others.append(connection)
        }
        let writer = try XCTUnwrap(others.first)
        try writer.execute("PRAGMA wal_autocheckpoint = 0;")
        let newTask = try TestWorkspace.task(title: "committed only in WAL before restore")
        try SQLitePlannerRepository(database: writer).saveTask(newTask)
        let walURL = URL(fileURLWithPath: workspace.database.databaseURL.path + "-wal")
        let walSize = try FileManager.default.attributesOfItem(atPath: walURL.path)[.size] as? NSNumber
        XCTAssertGreaterThan(try XCTUnwrap(walSize).intValue, 0)
        let inode = try fileNumber(workspace.database.databaseURL)

        let result = service.restoreFromBackup(at: snapshotURL)
        XCTAssertEqual(result.status, .restored, result.message)
        XCTAssertEqual(try fileNumber(workspace.database.databaseURL), inode)
        let protectedURL = try XCTUnwrap(result.preRestoreBackupURL)
        let protectedConnection = try openRaw(protectedURL, readOnly: true)
        defer { XCTAssertEqual(sqlite3_close(protectedConnection), SQLITE_OK) }
        XCTAssertEqual(try scalar(protectedConnection, "SELECT COUNT(*) FROM tasks;"), "2")
        XCTAssertEqual(try scalar(protectedConnection, "SELECT title FROM tasks WHERE id='\(newTask.id.uuidString)';"), newTask.title)
        XCTAssertEqual(try scalar(protectedConnection, "PRAGMA integrity_check;"), "ok")
        for database in [workspace.database] + others {
            let connection = try XCTUnwrap(database.connection)
            XCTAssertEqual(try scalar(connection, "SELECT COUNT(*) FROM tasks;"), "1")
            XCTAssertEqual(try scalar(connection, "SELECT title FROM tasks;"), original.title)
            XCTAssertEqual(try scalar(connection, "PRAGMA integrity_check;"), "ok")
        }
    }

    func testOldSelectedBackupAndSafetyBackupSurviveFilenameBasedRetention() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        try repository.saveTask(TestWorkspace.task())
        let service = SQLiteBackupService(database: workspace.database)
        let source = try XCTUnwrap(service.createManualBackup().backupURL)
        let selected = service.backupDirectoryURL.appendingPathComponent("seqra-manual-20000101-000000.sqlite")
        try FileManager.default.copyItem(at: source, to: selected)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: selected.path)
        for day in 1...20 {
            let file = service.backupDirectoryURL.appendingPathComponent(String(format: "seqra-manual-200101%02d-000000.sqlite", day))
            try FileManager.default.copyItem(at: source, to: file)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: file.path)
        }
        let oldTouchedFile = service.backupDirectoryURL.appendingPathComponent("seqra-manual-19990101-000000.sqlite")
        try FileManager.default.copyItem(at: source, to: oldTouchedFile)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(86400)], ofItemAtPath: oldTouchedFile.path)
        XCTAssertGreaterThan(service.listBackups().count, 15)

        let result = service.restoreFromBackup(at: selected)
        XCTAssertEqual(result.status, .restored, result.message)
        XCTAssertTrue(FileManager.default.fileExists(atPath: selected.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(result.preRestoreBackupURL).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldTouchedFile.path), "Touching an old file must not defeat retention order")
        XCTAssertEqual(service.listBackups().last?.fileName, selected.lastPathComponent)
        XCTAssertEqual(try scalar(try XCTUnwrap(workspace.database.connection), "PRAGMA integrity_check;"), "ok")
    }

    func testSameSecondRetentionUsesNumericFilenameSuffix() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        _ = try SQLitePlannerRepository(database: workspace.database)
        let service = SQLiteBackupService(database: workspace.database)
        let source = try XCTUnwrap(service.createManualBackup().backupURL)
        for number in 1...17 {
            let suffix = number == 1 ? "" : "-\(number)"
            let file = service.backupDirectoryURL.appendingPathComponent("seqra-manual-20990101-000000\(suffix).sqlite")
            try FileManager.default.copyItem(at: source, to: file)
        }
        try service.pruneBackups(keepLatest: 2)
        XCTAssertEqual(service.listBackups().map(\.fileName), [
            "seqra-manual-20990101-000000-17.sqlite", "seqra-manual-20990101-000000-16.sqlite"
        ])
    }

    func testIncompleteSQLiteBackupRollsBackWithoutReplacingMainFile() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var task = try TestWorkspace.task(title: "snapshot")
        try repository.saveTask(task)
        let service = SQLiteBackupService(database: workspace.database)
        let snapshot = try XCTUnwrap(service.createManualBackup().backupURL)
        task.title = "live data must survive an interrupted copy"
        try repository.saveTask(task)
        let inode = try fileNumber(workspace.database.databaseURL)
        let source = try openRaw(snapshot, readOnly: true)
        defer { XCTAssertEqual(sqlite3_close(source), SQLITE_OK) }
        let destination = try openRaw(workspace.database.databaseURL, readOnly: false)
        defer { XCTAssertEqual(sqlite3_close(destination), SQLITE_OK) }
        let backup = try XCTUnwrap(sqlite3_backup_init(destination, "main", source, "main"))
        let firstStep = sqlite3_backup_step(backup, 1)
        let remaining = sqlite3_backup_remaining(backup)
        let finish = sqlite3_backup_finish(backup)
        XCTAssertEqual(firstStep, SQLITE_OK, "The copy must stop before SQLITE_DONE")
        XCTAssertGreaterThan(remaining, 0)
        XCTAssertEqual(finish, SQLITE_OK)
        XCTAssertEqual(try fileNumber(workspace.database.databaseURL), inode)
        XCTAssertEqual(try scalar(try XCTUnwrap(workspace.database.connection), "SELECT title FROM tasks;"), task.title)
        XCTAssertEqual(try scalar(destination, "PRAGMA integrity_check;"), "ok")
    }

    func testBusyRestoreKeepsLiveDataAndReopensInjectedConnection() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var task = try TestWorkspace.task(title: "snapshot")
        try repository.saveTask(task)
        let service = SQLiteBackupService(database: workspace.database)
        let snapshot = try XCTUnwrap(service.createManualBackup().backupURL)
        task.title = "current data"
        try repository.saveTask(task)
        let blocker = SQLiteDatabase(databaseURL: workspace.database.databaseURL)
        try blocker.open()
        defer {
            do { try blocker.execute("ROLLBACK;"); try blocker.close() }
            catch { XCTFail("Blocker cleanup failed: \(error)") }
        }
        try blocker.execute("BEGIN IMMEDIATE;")
        let result = service.restoreFromBackup(at: snapshot)
        XCTAssertEqual(result.status, .replaceFailed, result.message)
        XCTAssertTrue(result.message.contains("step=5"), result.message)
        XCTAssertTrue(FileManager.default.fileExists(atPath: workspace.database.databaseURL.path))
        let connection = try XCTUnwrap(workspace.database.connection)
        XCTAssertEqual(try scalar(connection, "SELECT title FROM tasks;"), task.title)
        XCTAssertEqual(try scalar(connection, "PRAGMA integrity_check;"), "ok")
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(result.preRestoreBackupURL).path))
    }

    private func closeAll(_ databases: [SQLiteDatabase]) {
        for database in databases {
            do { try database.close() } catch { XCTFail("Connection cleanup failed: \(error)") }
        }
    }

    private func fileNumber(_ url: URL) throws -> UInt64 {
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        return try XCTUnwrap(values[.systemFileNumber] as? NSNumber).uint64Value
    }

    private func openRaw(_ url: URL, readOnly: Bool) throws -> OpaquePointer {
        var connection: OpaquePointer?
        let name = readOnly ? url.absoluteString + "?mode=ro&immutable=1" : url.path
        let flags = (readOnly ? SQLITE_OPEN_READONLY | SQLITE_OPEN_URI : SQLITE_OPEN_READWRITE) | SQLITE_OPEN_PRIVATECACHE
        let result = sqlite3_open_v2(name, &connection, flags, nil)
        guard result == SQLITE_OK, let connection else {
            if let connection { sqlite3_close(connection) }
            throw NSError(domain: "BackupRestoreSafetyTests.open", code: Int(result))
        }
        return connection
    }

    private func scalar(_ connection: OpaquePointer, _ sql: String) throws -> String {
        var prepared: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(connection, sql, -1, &prepared, nil), SQLITE_OK, sql)
        let statement = try XCTUnwrap(prepared)
        defer { sqlite3_finalize(statement) }
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW, sql)
        let value = try XCTUnwrap(sqlite3_column_text(statement, 0))
        let result = String(cString: value)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_DONE, sql)
        return result
    }
}
