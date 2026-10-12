import Foundation
import SQLite3

final class SQLiteDatabase {
    enum DatabaseError: Error {
        case openFailed(String)
        case executeFailed(String)
        case closeFailed(String)
    }

    private(set) var connection: OpaquePointer?
    private(set) var connectionGeneration: UInt64 = 0
    private let customDatabaseURL: URL?
    private var wasDatabasePresentAtOpen = false

    init(databaseURL: URL? = nil) {
        self.customDatabaseURL = databaseURL
    }

    var databaseURL: URL {
        if let customDatabaseURL {
            return customDatabaseURL
        }

        return AppBrand.supportDirectoryURL
            .appendingPathComponent(AppBrand.sqliteFileName)
    }

    func open() throws {
        guard connection == nil else { return }

        let folder = databaseURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        wasDatabasePresentAtOpen = FileManager.default.fileExists(atPath: databaseURL.path)

        if sqlite3_open(databaseURL.path, &connection) != SQLITE_OK {
            let message = lastErrorMessage
            try close()
            throw DatabaseError.openFailed(message)
        }

        // Planner, Daily Focus and backup services intentionally use separate
        // connections. Give a concurrent writer time to finish instead of
        // surfacing an intermittent SQLITE_BUSY to a user action.
        sqlite3_busy_timeout(connection, 5_000)
        do {
            try execute("PRAGMA foreign_keys = ON;")
            try execute("PRAGMA journal_mode = WAL;")
            try createSchemaIfNeeded()
            connectionGeneration &+= 1
        } catch {
            let failure = error
            do { try close() } catch {
                throw DatabaseError.closeFailed("打开失败: \(failure); 关闭失败: \(error)")
            }
            throw failure
        }
    }

    func close() throws {
        guard let connection else { return }
        if sqlite3_close(connection) != SQLITE_OK {
            throw DatabaseError.closeFailed(lastErrorMessage)
        }
        self.connection = nil
    }

    deinit {
        try? close()
    }

    func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<Int8>?
        if sqlite3_exec(connection, sql, nil, nil, &errorMessage) != SQLITE_OK {
            let message = errorMessage.map { String(cString: $0) } ?? lastErrorMessage
            sqlite3_free(errorMessage)
            throw DatabaseError.executeFailed(message)
        }
    }

    /// 打开流程内的一次性轻量迁移（P0-9，spec §0-3）：
    /// 1. CREATE TABLE IF NOT EXISTS 补建缺表；
    /// 2. 逐表 PRAGMA table_info 检查缺列 → ALTER TABLE ADD COLUMN 补齐；
    /// 3. 补索引与触发器（IF NOT EXISTS 幂等）；
    /// 4. 既有库先做 SQLite 一致性快照，再在一个事务内完成所有结构、修复与版本写入。
    /// server_meta 与 Node 服务共享；不得降低服务端已经写入的较新版本。
    func createSchemaIfNeeded() throws {
        let previousUserVersion = try readUserVersion()
        let needsMigration = try requiresSchemaMigration(previousUserVersion: previousUserVersion)
        let needsRepair = needsMigration ? true : try requiresTaskSpaceRepair()
        guard needsMigration || needsRepair else { return }
        if wasDatabasePresentAtOpen {
            let backupURL = try SQLiteBackupService(database: self).createPreMigrationBackup()
            NSLog("[SQLiteMigration] 迁移前快照: %@", backupURL.path)
        }
        try execute("BEGIN IMMEDIATE;")
        do {
            try execute(Self.schemaSQL)
            try migrateColumnsIfNeeded()
            try repairTaskSpaceColumns()
            try execute(Self.schemaIndexesSQL)
            try execute(Self.schemaV4SQL.joined(separator: "\n"))
            try setSchemaVersion(Self.currentSchemaVersion)
            try setUserVersion(max(previousUserVersion, Self.currentSchemaVersion))
            try execute("COMMIT;")
        } catch {
            let failure = error
            do { try execute("ROLLBACK;") } catch {
                throw DatabaseError.executeFailed("迁移失败: \(failure); 回滚失败: \(error)")
            }
            throw failure
        }
        if previousUserVersion < Self.currentSchemaVersion {
            NSLog("[SQLiteMigration] user_version \(previousUserVersion) → \(Self.currentSchemaVersion)，迁移完成。")
        }
    }

    private func readUserVersion() throws -> Int {
        guard let connection else { return 0 }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(connection, "PRAGMA user_version;", -1, &statement, nil) == SQLITE_OK,
              let statement,
              sqlite3_step(statement) == SQLITE_ROW
        else { throw DatabaseError.executeFailed(lastErrorMessage) }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func requiresSchemaMigration(previousUserVersion: Int) throws -> Bool {
        if previousUserVersion < Self.currentSchemaVersion { return true }
        for (table, columns) in Self.migrationColumnDefs {
            let existing = try columnNames(in: table)
            if !Set(columns.map(\.name)).isSubset(of: existing) { return true }
        }
        // Include missing indexes/triggers and local-only tables, not just columns.
        let scripts = [Self.schemaSQL, Self.schemaIndexesSQL] + Self.schemaV4SQL
        for line in scripts.joined(separator: "\n").split(separator: "\n") {
            let words = line.split(whereSeparator: \.isWhitespace)
            guard words.first == "CREATE", let clause = words.firstIndex(of: "IF"),
                  words.count > clause + 3, words[clause + 1] == "NOT", words[clause + 2] == "EXISTS" else { continue }
            let name = String(words[clause + 3].prefix { $0 != "(" && $0 != ";" })
            if try !hasRows("SELECT 1 FROM sqlite_master WHERE name = '\(name)';") { return true }
        }
        return false
    }

    private func requiresTaskSpaceRepair() throws -> Bool {
        try hasRows("""
        SELECT 1 FROM tasks WHERE
            (space_module_id IS NOT NULL AND EXISTS (
                SELECT 1 FROM space_modules WHERE space_modules.id = tasks.space_module_id
                  AND space_modules.deleted_at IS NULL
                  AND COALESCE(tasks.project_id, '') != space_modules.project_id))
            OR ((space_id IS NULL OR space_id = '') AND project_id IS NOT NULL AND project_id != '')
            OR ((project_id IS NULL OR project_id = '') AND space_id IS NOT NULL AND space_id != '')
        LIMIT 1;
        """)
    }

    private func hasRows(_ sql: String) throws -> Bool {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.executeFailed(lastErrorMessage)
        }
        let code = sqlite3_step(statement)
        guard code == SQLITE_ROW || code == SQLITE_DONE else {
            throw DatabaseError.executeFailed(lastErrorMessage)
        }
        return code == SQLITE_ROW
    }

    private func setUserVersion(_ version: Int) throws {
        try execute("PRAGMA user_version = \(version);")
    }

    private func migrateColumnsIfNeeded() throws {
        for (table, columns) in Self.migrationColumnDefs {
            let existing = try columnNames(in: table)
            // 表不存在时由上一步 schemaSQL 补建；此处只处理已存在表的缺列。
            guard !existing.isEmpty else { continue }
            for column in columns where !existing.contains(column.name) {
                try execute("ALTER TABLE \(table) ADD COLUMN \(column.name) \(column.ddl);")
                NSLog("[SQLiteMigration] 补齐缺列 \(table).\(column.name)")
            }
        }
    }

    private func repairTaskSpaceColumns() throws {
        // Structural compatibility repair only: reconstruct redundant Space aliases
        // from the existing module/Space relationship. This is not a user edit and
        // must not mint a server-issued version or enqueue a competing sync update.
        // It runs only when inconsistent aliases exist, under the migration snapshot.
        try execute("""
        UPDATE tasks
        SET project_id = (
                SELECT project_id
                FROM space_modules
                WHERE space_modules.id = tasks.space_module_id
                  AND space_modules.deleted_at IS NULL
            )
        WHERE space_module_id IS NOT NULL
          AND EXISTS (
              SELECT 1
              FROM space_modules
              WHERE space_modules.id = tasks.space_module_id
                AND space_modules.deleted_at IS NULL
                AND COALESCE(tasks.project_id, '') != space_modules.project_id
          );

        UPDATE tasks
        SET space_id = project_id
        WHERE (space_id IS NULL OR space_id = '')
          AND project_id IS NOT NULL
          AND project_id != '';

        UPDATE tasks
        SET project_id = space_id
        WHERE (project_id IS NULL OR project_id = '')
          AND space_id IS NOT NULL
          AND space_id != '';
        """)
    }

    private func columnNames(in table: String) throws -> Set<String> {
        guard let connection else { throw DatabaseError.openFailed("SQLite connection unavailable") }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(connection, "PRAGMA table_info(\(table));", -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.executeFailed(lastErrorMessage)
        }
        var names = Set<String>()
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { break }
            guard code == SQLITE_ROW else { throw DatabaseError.executeFailed(lastErrorMessage) }
            if let text = sqlite3_column_text(statement, 1) {
                names.insert(String(cString: text))
            }
        }
        return names
    }

    private func setSchemaVersion(_ version: Int) throws {
        let now = SyncTimestamp.string(from: Date())
        try execute(
            "INSERT INTO server_meta (key, value, updated_at) VALUES ('schema_version', '\(version)', '\(now)') " +
            "ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at " +
            "WHERE CAST(server_meta.value AS INTEGER) < \(version);"
        )
    }

    private var lastErrorMessage: String {
        guard let connection, let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }

    // MARK: - Seqra 2.0 Schema

    static let schemaSQL = """
    CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS projects (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        color TEXT,
        icon TEXT NOT NULL DEFAULT 'folder',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        version INTEGER NOT NULL DEFAULT 1
    );

    CREATE TABLE IF NOT EXISTS tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL,
        priority TEXT NOT NULL,
        note_color TEXT NOT NULL,
        owner_id TEXT NOT NULL DEFAULT 'local_user',
        owner_name TEXT NOT NULL DEFAULT '我',
        project_id TEXT,
        space_id TEXT,
        space_module_id TEXT,
        cycle_id TEXT,
        start_date TEXT NOT NULL,
        due_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        last_modified_by TEXT NOT NULL DEFAULT 'local_user',
        sync_status TEXT NOT NULL DEFAULT 'synced',
        sort_order REAL NOT NULL DEFAULT 0,
        parent_task_id TEXT,
        step_order REAL NOT NULL DEFAULT 0,
        started_at TEXT,
        completed_at TEXT,
        FOREIGN KEY(owner_id) REFERENCES users(id),
        FOREIGN KEY(project_id) REFERENCES projects(id),
        FOREIGN KEY(space_id) REFERENCES projects(id)
    );

    CREATE TABLE IF NOT EXISTS work_activity (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        kind TEXT NOT NULL,
        title TEXT NOT NULL,
        before_status TEXT NOT NULL,
        status TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS work_activity_task_time ON work_activity(task_id, occurred_at);
    CREATE TRIGGER IF NOT EXISTS work_activity_changes AFTER UPDATE ON tasks
    WHEN OLD.status != NEW.status OR OLD.description != NEW.description
    BEGIN
        INSERT INTO work_activity(task_id, occurred_at, kind, title, before_status, status)
        VALUES(NEW.id, NEW.updated_at,
            CASE WHEN OLD.status != NEW.status THEN '状态变化' ELSE '备注更新（非完成证据）' END,
            NEW.title, OLD.status, NEW.status);
    END;
    CREATE TRIGGER IF NOT EXISTS work_activity_delete AFTER DELETE ON tasks
    BEGIN DELETE FROM work_activity WHERE task_id = OLD.id; END;

    CREATE TABLE IF NOT EXISTS space_modules (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY(project_id) REFERENCES projects(id)
    );

    CREATE TABLE IF NOT EXISTS cycles (
        id TEXT PRIMARY KEY,
        space_id TEXT NOT NULL,
        type TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(space_id) REFERENCES projects(id)
    );

    CREATE TABLE IF NOT EXISTS sync_state (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        local_version INTEGER NOT NULL DEFAULT 1,
        remote_version INTEGER,
        sync_status TEXT NOT NULL,
        last_synced_at TEXT,
        last_error TEXT,
        updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS server_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS sync_events (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        user_id TEXT,
        device_id TEXT,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS devices (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        device_name TEXT NOT NULL,
        platform TEXT NOT NULL,
        last_seen_at TEXT,
        created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS daily_task_placements (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        task_id TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        UNIQUE(date, task_id)
    );

    CREATE TABLE IF NOT EXISTS task_canvas_items (
        id TEXT PRIMARY KEY,
        task_id TEXT NOT NULL,
        item_type TEXT NOT NULL,
        text_content TEXT,
        image_path TEXT,
        x REAL NOT NULL,
        y REAL NOT NULL,
        width REAL NOT NULL,
        height REAL NOT NULL,
        z_index INTEGER NOT NULL DEFAULT 0,
        rotation REAL NOT NULL DEFAULT 0,
        text_font_size REAL NOT NULL DEFAULT 17,
        text_color TEXT NOT NULL DEFAULT '#1F1F1F',
        text_bold INTEGER NOT NULL DEFAULT 0,
        text_italic INTEGER NOT NULL DEFAULT 0,
        text_alignment TEXT NOT NULL DEFAULT 'left',
        group_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
    );

    -- A compact, local-only safety net for task content. These snapshots are
    -- not synced and do not alter task semantics; they make accidental edits or
    -- deletions recoverable even after the in-memory undo stack has expired.
    CREATE TABLE IF NOT EXISTS task_revisions (
        id TEXT PRIMARY KEY,
        task_id TEXT NOT NULL,
        reason TEXT NOT NULL,
        snapshot_json TEXT NOT NULL,
        created_at TEXT NOT NULL
    );

    -- Local machine mapping only. It is purposefully excluded from task sync
    -- records so a phone can never overwrite or receive a Mac folder path.
    CREATE TABLE IF NOT EXISTS task_folder_links (
        task_id TEXT PRIMARY KEY,
        folder_path TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
    );

    """

    static let schemaIndexesSQL = """
    CREATE INDEX IF NOT EXISTS idx_tasks_dates ON tasks(start_date, due_date);
    CREATE INDEX IF NOT EXISTS idx_tasks_deleted ON tasks(deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);
    CREATE INDEX IF NOT EXISTS idx_tasks_sort ON tasks(sort_order);
    CREATE INDEX IF NOT EXISTS idx_tasks_sync_status ON tasks(sync_status);
    CREATE INDEX IF NOT EXISTS idx_tasks_space_id ON tasks(space_id, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_space_module ON tasks(space_module_id, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_cycle_id ON tasks(cycle_id);
    CREATE INDEX IF NOT EXISTS idx_tasks_parent_order ON tasks(parent_task_id, step_order, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_sync_state_entity ON sync_state(entity_type, entity_id);
    CREATE INDEX IF NOT EXISTS idx_sync_events_entity ON sync_events(entity_type, entity_id);
    CREATE INDEX IF NOT EXISTS idx_sync_events_created_at ON sync_events(created_at);
    CREATE INDEX IF NOT EXISTS idx_devices_user_id ON devices(user_id);
    CREATE INDEX IF NOT EXISTS idx_task_canvas_items_task ON task_canvas_items(task_id, deleted_at, z_index);
    CREATE INDEX IF NOT EXISTS idx_task_revisions_task ON task_revisions(task_id, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_task_folder_links_path ON task_folder_links(folder_path);
    CREATE INDEX IF NOT EXISTS idx_daily_placements_date ON daily_task_placements(date, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_space_modules_project ON space_modules(project_id, sort_order, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_cycles_space ON cycles(space_id, start_date, end_date);
    """

    static let currentSchemaVersion = 6

    /// 各表完整列清单（v4 目标结构），用于旧库迁移时逐列比对补齐。
    /// ddl 为 ALTER TABLE ADD COLUMN 可用的列定义（不含主键/外键约束，
    /// NOT NULL 列一律带常量 DEFAULT，保证非空表也能加列）。
    private static let migrationColumnDefs: [String: [(name: String, ddl: String)]] = [
        "users": [
            ("id", "TEXT"),
            ("display_name", "TEXT NOT NULL DEFAULT ''"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''")
        ],
        "projects": [
            ("id", "TEXT"),
            ("name", "TEXT NOT NULL DEFAULT ''"),
            ("description", "TEXT"),
            ("color", "TEXT"),
            ("icon", "TEXT NOT NULL DEFAULT 'folder'"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''"),
            ("deleted_at", "TEXT"),
            ("version", "INTEGER NOT NULL DEFAULT 1")
        ],
        "tasks": [
            ("id", "TEXT"),
            ("title", "TEXT NOT NULL DEFAULT ''"),
            ("description", "TEXT NOT NULL DEFAULT ''"),
            ("status", "TEXT NOT NULL DEFAULT '待开始'"),
            ("priority", "TEXT NOT NULL DEFAULT '中'"),
            ("note_color", "TEXT NOT NULL DEFAULT 'paper'"),
            ("owner_id", "TEXT NOT NULL DEFAULT 'local_user'"),
            ("owner_name", "TEXT NOT NULL DEFAULT '我'"),
            ("project_id", "TEXT"),
            ("space_id", "TEXT"),
            ("space_module_id", "TEXT"),
            ("cycle_id", "TEXT"),
            ("start_date", "TEXT NOT NULL DEFAULT ''"),
            ("due_date", "TEXT NOT NULL DEFAULT ''"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''"),
            ("deleted_at", "TEXT"),
            ("version", "INTEGER NOT NULL DEFAULT 1"),
            ("last_modified_by", "TEXT NOT NULL DEFAULT 'local_user'"),
            ("sync_status", "TEXT NOT NULL DEFAULT 'synced'"),
            ("sort_order", "REAL NOT NULL DEFAULT 0"),
            ("parent_task_id", "TEXT"),
            ("step_order", "REAL NOT NULL DEFAULT 0"),
            ("started_at", "TEXT"),
            ("completed_at", "TEXT")
        ],
        "space_modules": [
            ("id", "TEXT"),
            ("project_id", "TEXT NOT NULL DEFAULT ''"),
            ("name", "TEXT NOT NULL DEFAULT ''"),
            ("sort_order", "INTEGER NOT NULL DEFAULT 0"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''"),
            ("deleted_at", "TEXT"),
            ("version", "INTEGER NOT NULL DEFAULT 1")
        ],
        "cycles": [
            ("id", "TEXT"),
            ("space_id", "TEXT NOT NULL DEFAULT ''"),
            ("type", "TEXT NOT NULL DEFAULT 'week'"),
            ("start_date", "TEXT NOT NULL DEFAULT ''"),
            ("end_date", "TEXT NOT NULL DEFAULT ''"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''")
        ],
        "sync_state": [
            ("id", "TEXT"),
            ("entity_type", "TEXT NOT NULL DEFAULT ''"),
            ("entity_id", "TEXT NOT NULL DEFAULT ''"),
            ("local_version", "INTEGER NOT NULL DEFAULT 1"),
            ("remote_version", "INTEGER"),
            ("sync_status", "TEXT NOT NULL DEFAULT 'synced'"),
            ("last_synced_at", "TEXT"),
            ("last_error", "TEXT"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''")
        ],
        "server_meta": [
            ("key", "TEXT"),
            ("value", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''")
        ],
        "sync_events": [
            ("id", "TEXT"),
            ("entity_type", "TEXT NOT NULL DEFAULT ''"),
            ("entity_id", "TEXT NOT NULL DEFAULT ''"),
            ("operation", "TEXT NOT NULL DEFAULT ''"),
            ("user_id", "TEXT"),
            ("device_id", "TEXT"),
            ("payload_json", "TEXT NOT NULL DEFAULT ''"),
            ("created_at", "TEXT NOT NULL DEFAULT ''")
        ],
        "devices": [
            ("id", "TEXT"),
            ("user_id", "TEXT"),
            ("device_name", "TEXT NOT NULL DEFAULT ''"),
            ("platform", "TEXT NOT NULL DEFAULT ''"),
            ("last_seen_at", "TEXT"),
            ("created_at", "TEXT NOT NULL DEFAULT ''")
        ],
        "daily_task_placements": [
            ("id", "TEXT"),
            ("date", "TEXT NOT NULL DEFAULT ''"),
            ("task_id", "TEXT NOT NULL DEFAULT ''"),
            ("sort_order", "INTEGER NOT NULL DEFAULT 0"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''"),
            ("deleted_at", "TEXT")
        ],
        "task_canvas_items": [
            ("id", "TEXT"),
            ("task_id", "TEXT NOT NULL DEFAULT ''"),
            ("item_type", "TEXT NOT NULL DEFAULT ''"),
            ("text_content", "TEXT"),
            ("image_path", "TEXT"),
            ("x", "REAL NOT NULL DEFAULT 0"),
            ("y", "REAL NOT NULL DEFAULT 0"),
            ("width", "REAL NOT NULL DEFAULT 0"),
            ("height", "REAL NOT NULL DEFAULT 0"),
            ("z_index", "INTEGER NOT NULL DEFAULT 0"),
            ("rotation", "REAL NOT NULL DEFAULT 0"),
            ("text_font_size", "REAL NOT NULL DEFAULT 17"),
            ("text_color", "TEXT NOT NULL DEFAULT '#1F1F1F'"),
            ("text_bold", "INTEGER NOT NULL DEFAULT 0"),
            ("text_italic", "INTEGER NOT NULL DEFAULT 0"),
            ("text_alignment", "TEXT NOT NULL DEFAULT 'left'"),
            ("group_id", "TEXT"),
            ("created_at", "TEXT NOT NULL DEFAULT ''"),
            ("updated_at", "TEXT NOT NULL DEFAULT ''"),
            ("deleted_at", "TEXT")
        ]
    ]

    private static let schemaV4SQL: [String] = [
        """
        CREATE TRIGGER IF NOT EXISTS seqra_tasks_validate_insert
        BEFORE INSERT ON tasks
        BEGIN
            SELECT CASE WHEN NEW.space_module_id IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM space_modules WHERE id = NEW.space_module_id AND deleted_at IS NULL)
                THEN RAISE(ABORT, 'Space Module 不存在或已删除') END;
            SELECT CASE WHEN NEW.parent_task_id IS NOT NULL AND NEW.parent_task_id = NEW.id
                THEN RAISE(ABORT, 'Task Step 不能指向自身') END;
            SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND deleted_at IS NULL)
                THEN RAISE(ABORT, '父任务不存在或已删除') END;
            SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
                AND EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND parent_task_id IS NOT NULL)
                THEN RAISE(ABORT, 'Seqra 2.0 仅支持一层 Task Step') END;
        END;
        """,
        """
        CREATE TRIGGER IF NOT EXISTS seqra_tasks_validate_update
        BEFORE UPDATE OF project_id, space_module_id, parent_task_id ON tasks
        BEGIN
            SELECT CASE WHEN NEW.space_module_id IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM space_modules WHERE id = NEW.space_module_id AND deleted_at IS NULL)
                THEN RAISE(ABORT, 'Space Module 不存在或已删除') END;
            SELECT CASE WHEN NEW.parent_task_id IS NOT NULL AND NEW.parent_task_id = NEW.id
                THEN RAISE(ABORT, 'Task Step 不能指向自身') END;
            SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND deleted_at IS NULL)
                THEN RAISE(ABORT, '父任务不存在或已删除') END;
            SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
                AND EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND parent_task_id IS NOT NULL)
                THEN RAISE(ABORT, 'Seqra 2.0 仅支持一层 Task Step') END;
        END;
        """,
        """
        CREATE TRIGGER IF NOT EXISTS seqra_tasks_cascade_parent_trash
        AFTER UPDATE OF deleted_at ON tasks
        WHEN OLD.parent_task_id IS NULL AND NEW.deleted_at IS NOT OLD.deleted_at
        BEGIN
            UPDATE tasks
            SET deleted_at = NEW.deleted_at,
                updated_at = NEW.updated_at,
                version = version + 1,
                last_modified_by = NEW.last_modified_by
            WHERE parent_task_id = NEW.id
              AND ((NEW.deleted_at IS NULL AND deleted_at IS NOT NULL)
                   OR (NEW.deleted_at IS NOT NULL AND deleted_at IS NULL));
        END;
        """
    ]
}
