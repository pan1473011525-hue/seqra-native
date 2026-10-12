import Foundation
import SQLite3
import XCTest

@MainActor
final class SchemaMigrationTests: XCTestCase {
    func testSnapshotPrecedesDDLAndIncludesWAL() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        try prepareOldSchema(workspace.database)
        try withRawDatabase(workspace.database.databaseURL) { connection in
            try execute("PRAGMA wal_autocheckpoint = 0; INSERT INTO users VALUES ('wal-user', 'WAL sentinel', '2026-10-12T00:00:00Z', '2026-10-12T00:00:00Z');", on: connection)
            XCTAssertTrue(FileManager.default.fileExists(atPath: workspace.database.databaseURL.path + "-wal"))
            try workspace.database.open()
            XCTAssertTrue(try hasColumn("icon", table: "projects", on: connection))
            XCTAssertEqual(try scalar("SELECT value FROM server_meta WHERE key = 'schema_version';", on: connection), "8")
        }
        let snapshot = try XCTUnwrap(try migrationSnapshots(workspace).first)
        try withRawDatabase(snapshot, readOnly: true, immutable: true) { connection in
            XCTAssertFalse(try hasColumn("icon", table: "projects", on: connection))
            XCTAssertEqual(try scalar("SELECT display_name FROM users WHERE id = 'wal-user';", on: connection), "WAL sentinel")
            XCTAssertEqual(try scalar("PRAGMA user_version;", on: connection), "5")
            XCTAssertEqual(try scalar("PRAGMA integrity_check;", on: connection), "ok")
        }
        try workspace.database.close()
        try workspace.database.open()
        XCTAssertEqual(try migrationSnapshots(workspace).count, 1, "An unchanged schema must not create another migration snapshot")
        print("PASS schema snapshot predates DDL, includes WAL, and preserves server schema version 8")
    }

    func testMigrationFailureRollsBackDDLAndClosesConnection() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        try prepareOldSchema(workspace.database)
        try withRawDatabase(workspace.database.databaseURL) { connection in
            try execute("CREATE TRIGGER injected_migration_failure BEFORE INSERT ON server_meta BEGIN SELECT RAISE(ABORT, 'injected migration failure'); END;", on: connection)
        }
        XCTAssertThrowsError(try workspace.database.open())
        XCTAssertNil(workspace.database.connection)
        try withRawDatabase(workspace.database.databaseURL, readOnly: true) { connection in
            XCTAssertFalse(try hasColumn("icon", table: "projects", on: connection), "ALTER TABLE must roll back")
            XCTAssertEqual(try scalar("SELECT COUNT(*) FROM sqlite_master WHERE name = 'idx_tasks_status';", on: connection), "0", "CREATE INDEX must roll back")
            XCTAssertEqual(try scalar("PRAGMA user_version;", on: connection), "5")
            XCTAssertEqual(try scalar("SELECT value FROM server_meta WHERE key = 'schema_version';", on: connection), "8")
            XCTAssertEqual(try scalar("PRAGMA integrity_check;", on: connection), "ok")
        }
        let snapshot = try XCTUnwrap(try migrationSnapshots(workspace).first)
        try withRawDatabase(snapshot, readOnly: true, immutable: true) { connection in
            XCTAssertFalse(try hasColumn("icon", table: "projects", on: connection))
            XCTAssertEqual(try scalar("PRAGMA integrity_check;", on: connection), "ok")
        }
        print("PASS injected migration failure rolls back columns/indexes/metadata and closes connection")
    }

    func testSnapshotFailureBlocksMigration() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        try prepareOldSchema(workspace.database)
        try Data("blocked backup directory".utf8).write(to: workspace.root.appendingPathComponent("backups"))
        XCTAssertThrowsError(try workspace.database.open())
        XCTAssertNil(workspace.database.connection)
        try withRawDatabase(workspace.database.databaseURL, readOnly: true) { connection in
            XCTAssertFalse(try hasColumn("icon", table: "projects", on: connection))
            XCTAssertEqual(try scalar("PRAGMA user_version;", on: connection), "5")
        }
        print("PASS unavailable migration snapshot blocks all DDL")
    }

    func testStructuralRepairTakesSnapshotWithoutMintingSyncVersion() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let database = workspace.database
        try database.open()
        try database.execute("""
        INSERT INTO users VALUES ('local_user', '我', '2026-10-12T00:00:00Z', '2026-10-12T00:00:00Z');
        INSERT INTO projects (id, name, created_at, updated_at) VALUES ('correct', 'Correct', '2026-10-12T00:00:00Z', '2026-10-12T00:00:00Z'), ('legacy', 'Legacy', '2026-10-12T00:00:00Z', '2026-10-12T00:00:00Z');
        INSERT INTO space_modules (id, project_id, name, created_at, updated_at) VALUES ('branch', 'correct', 'Branch', '2026-10-12T00:00:00Z', '2026-10-12T00:00:00Z');
        INSERT INTO tasks (id, title, status, priority, note_color, project_id, space_module_id, start_date, due_date, created_at, updated_at, version)
        VALUES ('repair-task', 'Task', '待开始', '中', 'paper', 'legacy', 'branch', '2026-10-12', '2026-10-12', '2026-10-12T00:00:00Z', '2026-10-12T00:00:00Z', 9);
        """)
        try database.close()
        try database.open()
        try withRawDatabase(database.databaseURL, readOnly: true) { connection in
            XCTAssertEqual(try scalar("SELECT project_id || '|' || space_id FROM tasks WHERE id = 'repair-task';", on: connection), "correct|correct")
            XCTAssertEqual(try scalar("SELECT version || '|' || updated_at || '|' || sync_status FROM tasks WHERE id = 'repair-task';", on: connection), "9|2026-10-12T00:00:00Z|synced")
        }
        let snapshot = try XCTUnwrap(try migrationSnapshots(workspace).first)
        try withRawDatabase(snapshot, readOnly: true, immutable: true) { connection in
            XCTAssertEqual(try scalar("SELECT project_id FROM tasks WHERE id = 'repair-task';", on: connection), "legacy")
        }
        print("PASS structural alias repair has a pre-repair snapshot and preserves sync metadata")
    }

    private func prepareOldSchema(_ database: SQLiteDatabase) throws {
        try database.open()
        try database.close()
        try withRawDatabase(database.databaseURL) { connection in
            try execute("""
            ALTER TABLE projects DROP COLUMN icon;
            DROP INDEX idx_tasks_status;
            PRAGMA user_version = 5;
            UPDATE server_meta SET value = '8' WHERE key = 'schema_version';
            """, on: connection)
        }
    }

    private func migrationSnapshots(_ workspace: TestWorkspace) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: workspace.root.appendingPathComponent("backups"), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("seqra-pre-schema-") && $0.pathExtension == "sqlite" }
    }

    private func withRawDatabase(_ url: URL, readOnly: Bool = false, immutable: Bool = false, _ body: (OpaquePointer) throws -> Void) throws {
        var handle: OpaquePointer?
        // Match production backup validation: completed snapshots are standalone
        // files whose WAL header must not cause SQLite to look for WAL sidecars.
        let path = immutable ? url.absoluteString + "?mode=ro&immutable=1" : url.path
        let flags = (readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE) | (immutable ? SQLITE_OPEN_URI : 0)
        let code = sqlite3_open_v2(path, &handle, flags, nil)
        guard code == SQLITE_OK, let connection = handle else {
            if let handle { sqlite3_close(handle) }
            throw NSError(domain: "SchemaMigrationTests.open", code: Int(code))
        }
        defer { XCTAssertEqual(sqlite3_close(connection), SQLITE_OK) }
        try body(connection)
    }

    private func execute(_ sql: String, on connection: OpaquePointer) throws {
        let code = sqlite3_exec(connection, sql, nil, nil, nil)
        guard code == SQLITE_OK else {
            throw NSError(domain: "SchemaMigrationTests.execute", code: Int(code), userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(connection))])
        }
    }

    private func scalar(_ sql: String, on connection: OpaquePointer) throws -> String {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW, let value = sqlite3_column_text(statement, 0) else {
            throw NSError(domain: "SchemaMigrationTests.query", code: 1, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(connection))])
        }
        return String(cString: value)
    }

    private func hasColumn(_ name: String, table: String, on connection: OpaquePointer) throws -> Bool {
        try scalar("SELECT COUNT(*) FROM pragma_table_info('\(table)') WHERE name = '\(name)';", on: connection) == "1"
    }
}
