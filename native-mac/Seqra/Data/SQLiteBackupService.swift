import Foundation
import SQLite3

enum BackupStatus {
    case created
    case skippedDatabaseMissing
    case skippedAlreadyBackedUpToday
    case failed
}

struct BackupResult {
    let status: BackupStatus
    let backupURL: URL?
    let message: String
}

enum BackupKind: String {
    case automatic
    case manual
    case beforeRestore
    case unknown
}

struct BackupInfo {
    let url: URL
    let fileName: String
    let createdAt: Date?
    let fileSize: Int64
    let kind: BackupKind
}

enum BackupValidationStatus: String {
    case valid
    case fileNotFound
    case notSqliteExtension
    case outsideBackupsDirectory
    case cannotOpenReadOnly
    case integrityCheckFailed
    case missingRequiredTables
    case queryFailed
}

struct BackupValidationResult {
    let status: BackupValidationStatus
    let backupURL: URL
    let taskCount: Int
    let moduleCount: Int
    let message: String

    static func fileNotFound(url: URL) -> BackupValidationResult {
        BackupValidationResult(status: .fileNotFound, backupURL: url, taskCount: 0, moduleCount: 0, message: "备份文件不存在: \(url.path)")
    }

    static func notSqliteExtension(url: URL) -> BackupValidationResult {
        BackupValidationResult(status: .notSqliteExtension, backupURL: url, taskCount: 0, moduleCount: 0, message: "备份文件扩展名不是 .sqlite: \(url.lastPathComponent)")
    }

    static func outsideBackupsDirectory(url: URL) -> BackupValidationResult {
        BackupValidationResult(status: .outsideBackupsDirectory, backupURL: url, taskCount: 0, moduleCount: 0, message: "备份文件不在 backups 目录内: \(url.path)")
    }

    static func cannotOpenReadOnly(url: URL, reason: String) -> BackupValidationResult {
        BackupValidationResult(status: .cannotOpenReadOnly, backupURL: url, taskCount: 0, moduleCount: 0, message: "无法以只读方式打开备份: \(reason)")
    }

    static func integrityCheckFailed(url: URL, detail: String) -> BackupValidationResult {
        BackupValidationResult(status: .integrityCheckFailed, backupURL: url, taskCount: 0, moduleCount: 0, message: "PRAGMA integrity_check 失败: \(detail)")
    }

    static func missingRequiredTables(url: URL, missing: [String]) -> BackupValidationResult {
        BackupValidationResult(status: .missingRequiredTables, backupURL: url, taskCount: 0, moduleCount: 0, message: "备份缺少必要表: \(missing.joined(separator: ", "))")
    }

    static func queryFailed(url: URL, reason: String) -> BackupValidationResult {
        BackupValidationResult(status: .queryFailed, backupURL: url, taskCount: 0, moduleCount: 0, message: "查询备份数据失败: \(reason)")
    }

    static func valid(url: URL, taskCount: Int, moduleCount: Int) -> BackupValidationResult {
        BackupValidationResult(status: .valid, backupURL: url, taskCount: taskCount, moduleCount: moduleCount, message: "备份校验通过 (tasks: \(taskCount), modules: \(moduleCount))")
    }
}

enum RestoreStatus: String {
    case restored
    case validationFailed
    case preRestoreBackupFailed
    case closeFailed
    case replaceFailed
    case reopenFailed
    case restoredDatabaseInvalid
}

struct RestoreResult {
    let status: RestoreStatus
    let restoredFromURL: URL?
    let preRestoreBackupURL: URL?
    let taskCount: Int?
    let moduleCount: Int?
    let message: String

    static func validationFailed(detail: String) -> RestoreResult {
        RestoreResult(status: .validationFailed, restoredFromURL: nil, preRestoreBackupURL: nil, taskCount: nil, moduleCount: nil, message: "备份校验失败: \(detail)")
    }

    static func preRestoreBackupFailed(detail: String) -> RestoreResult {
        RestoreResult(status: .preRestoreBackupFailed, restoredFromURL: nil, preRestoreBackupURL: nil, taskCount: nil, moduleCount: nil, message: "恢复前保护备份失败: \(detail)")
    }

    static func closeFailed(detail: String) -> RestoreResult {
        RestoreResult(status: .closeFailed, restoredFromURL: nil, preRestoreBackupURL: nil, taskCount: nil, moduleCount: nil, message: "关闭当前数据库连接失败: \(detail)")
    }

    static func replaceFailed(detail: String, preRestoreBackupURL: URL?) -> RestoreResult {
        RestoreResult(status: .replaceFailed, restoredFromURL: nil, preRestoreBackupURL: preRestoreBackupURL, taskCount: nil, moduleCount: nil, message: "替换主库文件失败: \(detail)")
    }

    static func reopenFailed(detail: String, preRestoreBackupURL: URL?) -> RestoreResult {
        RestoreResult(status: .reopenFailed, restoredFromURL: nil, preRestoreBackupURL: preRestoreBackupURL, taskCount: nil, moduleCount: nil, message: "恢复后重新打开数据库失败: \(detail)")
    }

    static func restoredDatabaseInvalid(detail: String, preRestoreBackupURL: URL?) -> RestoreResult {
        RestoreResult(status: .restoredDatabaseInvalid, restoredFromURL: nil, preRestoreBackupURL: preRestoreBackupURL, taskCount: nil, moduleCount: nil, message: "恢复后数据库校验失败: \(detail)")
    }

    static func restored(from backupURL: URL, preRestoreBackupURL: URL?, taskCount: Int, moduleCount: Int) -> RestoreResult {
        RestoreResult(status: .restored, restoredFromURL: backupURL, preRestoreBackupURL: preRestoreBackupURL, taskCount: taskCount, moduleCount: moduleCount, message: "恢复成功 (tasks: \(taskCount), modules: \(moduleCount))")
    }
}

final class SQLiteBackupService {
    private struct BackupFile {
        let url: URL
        let date: Date
    }

    private static let automaticPrefix = "seqra-"
    private static let manualPrefix = "seqra-manual-"
    private static let beforeRestorePrefix = "seqra-before-restore-"
    private static let beforeMigrationPrefix = "seqra-pre-schema-"
    // Legacy compatibility: older backups used the xiaoma-planner prefix and remain restorable.
    private static let legacyAutomaticPrefix = "xiaoma-planner-"
    private static let legacyManualPrefix = "xiaoma-planner-manual-"
    private static let legacyBeforeRestorePrefix = "xiaoma-planner-before-restore-"
    private static let fileExtension = ".sqlite"

    private let database: SQLiteDatabase
    private let fileManager: FileManager
    private let calendar: Calendar
    private let timestampFormatter: DateFormatter
    private let dayFormatter: DateFormatter

    init(database: SQLiteDatabase, fileManager: FileManager = .default, calendar: Calendar = .current) {
        self.database = database
        self.fileManager = fileManager
        self.calendar = calendar

        let timestampFormatter = DateFormatter()
        timestampFormatter.calendar = calendar
        timestampFormatter.locale = Locale(identifier: "en_US_POSIX")
        timestampFormatter.dateFormat = "yyyyMMdd-HHmmss"
        self.timestampFormatter = timestampFormatter

        let dayFormatter = DateFormatter()
        dayFormatter.calendar = calendar
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "yyyyMMdd"
        self.dayFormatter = dayFormatter
    }

    var backupDirectoryURL: URL {
        database.databaseURL
            .deletingLastPathComponent()
            .appendingPathComponent("backups", isDirectory: true)
    }

    /// Called by SQLiteDatabase after opening its connection, before any DDL.
    /// The online backup API includes committed WAL pages. Never prune here: a
    /// failed migration must leave its original snapshot available for recovery.
    func createPreMigrationBackup() throws -> URL {
        guard database.connection != nil else { throw SQLiteBackupError.sourceUnavailable }
        try ensureBackupDirectory()
        return try createBackup(prefix: Self.beforeMigrationPrefix)
    }

    func createDailyBackupIfNeeded(keepLatest count: Int = 14) -> BackupResult {
        guard fileManager.fileExists(atPath: database.databaseURL.path) else {
            return BackupResult(
                status: .skippedDatabaseMissing,
                backupURL: nil,
                message: "SQLite database is missing; daily backup skipped."
            )
        }

        do {
            try ensureBackupDirectory()
            if try hasAutomaticBackupToday() {
                return BackupResult(
                    status: .skippedAlreadyBackedUpToday,
                    backupURL: nil,
                    message: "Daily SQLite backup already exists for today."
                )
            }

            let backupURL = try createBackup(prefix: Self.automaticPrefix)
            try pruneBackups(keepLatest: count)
            return BackupResult(
                status: .created,
                backupURL: backupURL,
                message: "Daily SQLite backup created."
            )
        } catch {
            return BackupResult(
                status: .failed,
                backupURL: nil,
                message: "Daily SQLite backup failed: \(error.localizedDescription)"
            )
        }
    }

    func createManualBackup(keepLatest count: Int = 14) -> BackupResult {
        guard fileManager.fileExists(atPath: database.databaseURL.path) else {
            return BackupResult(
                status: .skippedDatabaseMissing,
                backupURL: nil,
                message: "SQLite database is missing; manual backup skipped."
            )
        }

        do {
            try ensureBackupDirectory()
            let backupURL = try createBackup(prefix: Self.manualPrefix)
            try pruneBackups(keepLatest: count)
            return BackupResult(
                status: .created,
                backupURL: backupURL,
                message: "Manual SQLite backup created."
            )
        } catch {
            return BackupResult(
                status: .failed,
                backupURL: nil,
                message: "Manual SQLite backup failed: \(error.localizedDescription)"
            )
        }
    }

    func pruneBackups(keepLatest count: Int = 14) throws {
        let allBackups = try listBackupFilesRaw()
        guard allBackups.count > count else { return }

        for backup in allBackups.dropFirst(count) {
            try removeSQLiteFileSet(at: backup.url)
        }
    }

    // MARK: - Backup Validation

    /// 硬校验的核心表：1.x 与 2.0 库共有的最小集合，缺失则判定备份不可用。
    private static let coreRequiredTables = ["tasks", "users", "projects", "sync_state"]
    /// v4 完整表集合（与 SQLiteDatabase 建表一致）。缺失不判失败：
    /// 恢复后数据库打开流程的轻量迁移（P0-9）会自动补建/补列。
    private static let v4ExpectedTables = [
        "users", "projects", "tasks", "space_modules", "cycles",
        "sync_state", "sync_events", "devices", "server_meta",
        "daily_task_placements", "task_canvas_items"
    ]

    /// Validates a backup file in read-only mode.
    /// Checks: file existence, .sqlite extension, location inside backups directory,
    /// SQLite open (read-only), PRAGMA integrity_check, required tables, and row counts.
    func validateBackup(at backupURL: URL) -> BackupValidationResult {
        guard fileManager.fileExists(atPath: backupURL.path) else {
            return .fileNotFound(url: backupURL)
        }

        guard backupURL.pathExtension == "sqlite" else {
            return .notSqliteExtension(url: backupURL)
        }

        let backupsDir = backupDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let candidateDir = backupURL.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard backupsDir == candidateDir else {
            return .outsideBackupsDirectory(url: backupURL)
        }

        let uri = "file:\(backupURL.path)?mode=ro&immutable=1"
        var connection: OpaquePointer?
        let openResult = sqlite3_open_v2(uri, &connection, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
        guard openResult == SQLITE_OK, let connection else {
            let message = connection.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "sqlite3_open_v2 failed"
            if let c = connection { sqlite3_close(c) }
            return .cannotOpenReadOnly(url: backupURL, reason: message)
        }
        defer { sqlite3_close(connection) }

        let integrityOK = checkIntegrity(connection: connection)
        guard integrityOK else {
            let detail = lastErrorMessage(from: connection)
            return .integrityCheckFailed(url: backupURL, detail: detail)
        }

        let missing = checkRequiredTables(connection: connection, tables: Self.coreRequiredTables)
        guard missing.isEmpty else {
            return .missingRequiredTables(url: backupURL, missing: missing)
        }

        let pendingV4Tables = checkRequiredTables(connection: connection, tables: Self.v4ExpectedTables)

        guard let taskCount = countRows(connection: connection, table: "tasks") else {
            return .queryFailed(url: backupURL, reason: lastErrorMessage(from: connection))
        }
        // 2.0 库读 space_modules；1.x 旧备份回落到 legacy modules 表。
        let moduleCount = countRows(connection: connection, table: "space_modules")
            ?? countRows(connection: connection, table: "modules")
            ?? 0

        let note = pendingV4Tables.isEmpty
            ? ""
            : "；恢复后将自动补建缺失表: \(pendingV4Tables.joined(separator: ", "))"
        return BackupValidationResult(
            status: .valid,
            backupURL: backupURL,
            taskCount: taskCount,
            moduleCount: moduleCount,
            message: "备份校验通过 (tasks: \(taskCount), modules: \(moduleCount))\(note)"
        )
    }

    private func checkIntegrity(connection: OpaquePointer) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, "PRAGMA integrity_check;", -1, &statement, nil) == SQLITE_OK,
              let statement else {
            return false
        }
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            return false
        }

        guard let text = sqlite3_column_text(statement, 0) else {
            return false
        }

        return String(cString: text).lowercased() == "ok"
    }

    private func checkRequiredTables(connection: OpaquePointer, tables: [String]) -> [String] {
        var missing: [String] = []
        for table in tables {
            var statement: OpaquePointer?
            let sql = "SELECT name FROM sqlite_master WHERE type='table' AND name=?;"
            guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else {
                missing.append(table)
                continue
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_text(statement, 1, table, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            let exists = sqlite3_step(statement) == SQLITE_ROW
            if !exists {
                missing.append(table)
            }
        }
        return missing
    }

    private func countRows(connection: OpaquePointer, table: String) -> Int? {
        var statement: OpaquePointer?
        let sql = "SELECT COUNT(*) FROM \(table);"
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            return nil
        }
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            return nil
        }

        return Int(sqlite3_column_int(statement, 0))
    }

    // MARK: - Pre-Restore Protection

    /// Creates a safety backup of the current main database before a restore operation.
    /// Does NOT restore or overwrite the main database — this only creates a backup.
    func createPreRestoreBackup() throws -> BackupResult {
        guard fileManager.fileExists(atPath: database.databaseURL.path) else {
            return BackupResult(
                status: .skippedDatabaseMissing,
                backupURL: nil,
                message: "主数据库文件不存在，跳过恢复前备份。"
            )
        }

        do {
            try ensureBackupDirectory()
            let backupURL = try createBackup(prefix: Self.beforeRestorePrefix)
            try pruneBackups(keepLatest: 14)
            return BackupResult(
                status: .created,
                backupURL: backupURL,
                message: "恢复前保护备份已创建。"
            )
        } catch {
            return BackupResult(
                status: .failed,
                backupURL: nil,
                message: "恢复前保护备份失败: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Restore

    /// Restores the main SQLite database from a validated backup.
    ///
    /// Strict 6-step flow:
    /// 1. Validate the target backup (read-only, immutable).
    /// 2. Create a pre-restore safety backup of the current main database.
    /// 3. Close the current SQLite connection.
    /// 4. Replace the main database file with the validated backup, cleaning old WAL/SHM.
    /// 5. Reopen the SQLite database.
    /// 6. Validate the restored database (integrity_check, required tables, row counts).
    ///
    /// If any step fails, the method stops and returns a descriptive RestoreResult.
    /// The backups directory is never modified by this operation.
    func restoreFromBackup(at backupURL: URL) -> RestoreResult {
        // Step 1: Validate target backup
        let validation = validateBackup(at: backupURL)
        guard validation.status == .valid else {
            return .validationFailed(detail: validation.message)
        }

        // Step 2: Create pre-restore safety backup
        let preRestoreResult: BackupResult
        do {
            preRestoreResult = try createPreRestoreBackup()
        } catch {
            return .preRestoreBackupFailed(detail: error.localizedDescription)
        }
        guard preRestoreResult.status == .created, let preRestoreURL = preRestoreResult.backupURL else {
            return .preRestoreBackupFailed(detail: preRestoreResult.message)
        }

        // Step 3: Close current SQLite connection
        do {
            try database.close()
        } catch {
            return .closeFailed(detail: error.localizedDescription)
        }

        // Step 4: Replace main database file
        let mainDBURL = database.databaseURL
        do {
            try replaceMainDatabase(with: backupURL, mainDBURL: mainDBURL)
        } catch {
            return .replaceFailed(detail: error.localizedDescription, preRestoreBackupURL: preRestoreURL)
        }

        // Step 5: Reopen SQLite
        do {
            try database.open()
        } catch {
            return .reopenFailed(detail: error.localizedDescription, preRestoreBackupURL: preRestoreURL)
        }

        // Step 6: Validate restored database
        guard let connection = database.connection else {
            return .restoredDatabaseInvalid(detail: "数据库连接不可用", preRestoreBackupURL: preRestoreURL)
        }

        guard checkIntegrity(connection: connection) else {
            return .restoredDatabaseInvalid(detail: lastErrorMessage(from: connection), preRestoreBackupURL: preRestoreURL)
        }

        let missing = checkRequiredTables(connection: connection, tables: Self.coreRequiredTables)
        guard missing.isEmpty else {
            return .restoredDatabaseInvalid(detail: "缺少必要表: \(missing.joined(separator: ", "))", preRestoreBackupURL: preRestoreURL)
        }

        guard let taskCount = countRows(connection: connection, table: "tasks") else {
            return .restoredDatabaseInvalid(detail: lastErrorMessage(from: connection), preRestoreBackupURL: preRestoreURL)
        }
        // 恢复后 open() 已执行迁移补建，space_modules 必然存在；旧库数据时计数为 0。
        let moduleCount = countRows(connection: connection, table: "space_modules") ?? 0

        return .restored(from: backupURL, preRestoreBackupURL: preRestoreURL, taskCount: taskCount, moduleCount: moduleCount)
    }

    /// Replaces the main database file with the backup file.
    /// Replaces the main database file with the backup file using a safe move-then-copy strategy:
    /// 1. Remove old WAL/SHM files.
    /// 2. Move current main DB to a timestamped temporary file.
    /// 3. Copy the validated backup to the main DB location.
    /// 4. If copy succeeds, delete the temporary file.
    /// 5. If copy fails, move the temporary file back to the main DB location.
    private func replaceMainDatabase(with backupURL: URL, mainDBURL: URL) throws {
        let walURL = URL(fileURLWithPath: mainDBURL.path + "-wal")
        let shmURL = URL(fileURLWithPath: mainDBURL.path + "-shm")

        for url in [walURL, shmURL] {
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
        }

        let tempURL = URL(fileURLWithPath: mainDBURL.path + ".replacing-backup-\(timestampFormatter.string(from: Date()))")

        var movedTemp = false
        if fileManager.fileExists(atPath: mainDBURL.path) {
            try fileManager.moveItem(at: mainDBURL, to: tempURL)
            movedTemp = true
        }

        do {
            try fileManager.copyItem(at: backupURL, to: mainDBURL)
            if movedTemp {
                try? fileManager.removeItem(at: tempURL)
            }
        } catch {
            if movedTemp {
                do {
                    try fileManager.moveItem(at: tempURL, to: mainDBURL)
                } catch let rollbackErr {
                    throw SQLiteBackupError.replaceRollbackFailed(
                        copyError: error.localizedDescription,
                        tempURL: tempURL,
                        targetURL: mainDBURL,
                        rollbackError: rollbackErr.localizedDescription
                    )
                }
            }
            throw error
        }
    }

    // MARK: - Backup Listing

    /// Lists all backup files in the backups directory, identifying their kind by filename prefix.
    func listBackups() -> [BackupInfo] {
        do {
            return try listBackupFilesRaw()
        } catch {
            return []
        }
    }

    private func listBackupFilesRaw() throws -> [BackupInfo] {
        guard fileManager.fileExists(atPath: backupDirectoryURL.path) else { return [] }

        let urls = try fileManager.contentsOfDirectory(
            at: backupDirectoryURL,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        return urls.compactMap { url in
            let fileName = url.lastPathComponent
            guard fileName.hasSuffix(Self.fileExtension) else { return nil }
            guard let kind = Self.backupKind(from: fileName) else { return nil }

            let resourceValues = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let fileSize = Int64(resourceValues?.fileSize ?? 0)
            let createdAt = resourceValues?.contentModificationDate

            return BackupInfo(
                url: url,
                fileName: fileName,
                createdAt: createdAt,
                fileSize: fileSize,
                kind: kind
            )
        }
        .sorted { lhs, rhs in
            (lhs.createdAt ?? Date.distantPast) > (rhs.createdAt ?? Date.distantPast)
        }
    }

    private static func backupKind(from fileName: String) -> BackupKind? {
        guard fileName.hasSuffix(fileExtension) else { return nil }

        if fileName.hasPrefix(beforeRestorePrefix) || fileName.hasPrefix(legacyBeforeRestorePrefix) {
            return .beforeRestore
        }
        if fileName.hasPrefix(manualPrefix) || fileName.hasPrefix(legacyManualPrefix) {
            return .manual
        }
        if fileName.hasPrefix(automaticPrefix) || fileName.hasPrefix(legacyAutomaticPrefix) {
            return .automatic
        }
        return .unknown
    }

    private func ensureBackupDirectory() throws {
        try fileManager.createDirectory(at: backupDirectoryURL, withIntermediateDirectories: true)
    }

    private func hasAutomaticBackupToday() throws -> Bool {
        let today = dayFormatter.string(from: Date())
        return try existingBackupFiles()
            .contains { backup in
                let fileName = backup.url.lastPathComponent
                guard let prefix = Self.automaticDatePrefix(for: fileName) else {
                    return false
                }
                return fileName.dropFirst(prefix.count).hasPrefix(today)
            }
    }

    private func createBackup(prefix: String) throws -> URL {
        try database.open()

        guard let sourceConnection = database.connection else {
            throw SQLiteBackupError.sourceUnavailable
        }

        let backupURL = try uniqueBackupURL(prefix: prefix)
        try removeSQLiteFileSet(at: backupURL)

        var destinationConnection: OpaquePointer?
        let openResult = sqlite3_open_v2(
            backupURL.path,
            &destinationConnection,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE,
            nil
        )
        guard openResult == SQLITE_OK, let destinationConnection else {
            let message = destinationConnection.flatMap { sqlite3_errmsg($0) }.map(String.init(cString:))
                ?? "Could not open backup destination"
            if let destinationConnection {
                sqlite3_close(destinationConnection)
            }
            throw SQLiteBackupError.destinationOpenFailed(message)
        }
        defer { sqlite3_close(destinationConnection) }

        guard let backup = sqlite3_backup_init(destinationConnection, "main", sourceConnection, "main") else {
            throw SQLiteBackupError.backupFailed(lastErrorMessage(from: destinationConnection))
        }

        let stepResult = sqlite3_backup_step(backup, -1)
        let finishResult = sqlite3_backup_finish(backup)

        guard stepResult == SQLITE_DONE, finishResult == SQLITE_OK else {
            try? removeSQLiteFileSet(at: backupURL)
            let message = lastErrorMessage(from: destinationConnection)
            throw SQLiteBackupError.backupFailed(message)
        }

        return backupURL
    }

    private func uniqueBackupURL(prefix: String) throws -> URL {
        let timestamp = timestampFormatter.string(from: Date())
        var candidate = backupDirectoryURL
            .appendingPathComponent("\(prefix)\(timestamp).sqlite")

        var suffix = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = backupDirectoryURL
                .appendingPathComponent("\(prefix)\(timestamp)-\(suffix).sqlite")
            suffix += 1
        }
        return candidate
    }

    private func existingBackupFiles() throws -> [BackupFile] {
        guard fileManager.fileExists(atPath: backupDirectoryURL.path) else { return [] }

        return try fileManager.contentsOfDirectory(
            at: backupDirectoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .compactMap { url in
            guard let parsedDate = backupDate(from: url.lastPathComponent) else {
                return nil
            }
            return BackupFile(url: url, date: parsedDate)
        }
    }

    private func backupDate(from fileName: String) -> Date? {
        guard fileName.hasSuffix(Self.fileExtension) else { return nil }

        if fileName.hasPrefix(Self.beforeRestorePrefix) {
            return parseTimestamp(from: fileName, prefix: Self.beforeRestorePrefix)
        }

        if fileName.hasPrefix(Self.legacyBeforeRestorePrefix) {
            return parseTimestamp(from: fileName, prefix: Self.legacyBeforeRestorePrefix)
        }

        if fileName.hasPrefix(Self.manualPrefix) {
            return parseTimestamp(from: fileName, prefix: Self.manualPrefix)
        }

        if fileName.hasPrefix(Self.legacyManualPrefix) {
            return parseTimestamp(from: fileName, prefix: Self.legacyManualPrefix)
        }

        if fileName.hasPrefix(Self.automaticPrefix) {
            return parseTimestamp(from: fileName, prefix: Self.automaticPrefix)
        }

        if fileName.hasPrefix(Self.legacyAutomaticPrefix) {
            return parseTimestamp(from: fileName, prefix: Self.legacyAutomaticPrefix)
        }

        return nil
    }

    private static func automaticDatePrefix(for fileName: String) -> String? {
        if fileName.hasPrefix(manualPrefix) || fileName.hasPrefix(beforeRestorePrefix) ||
            fileName.hasPrefix(legacyManualPrefix) || fileName.hasPrefix(legacyBeforeRestorePrefix) {
            return nil
        }

        if fileName.hasPrefix(automaticPrefix) {
            return automaticPrefix
        }

        if fileName.hasPrefix(legacyAutomaticPrefix) {
            return legacyAutomaticPrefix
        }

        return nil
    }

    private func parseTimestamp(from fileName: String, prefix: String) -> Date? {
        let suffixStart = fileName.index(fileName.startIndex, offsetBy: prefix.count)
        let suffix = fileName[suffixStart...].replacingOccurrences(of: Self.fileExtension, with: "")
        let timestamp = String(suffix.prefix(15))
        return timestampFormatter.date(from: timestamp)
    }

    private func removeSQLiteFileSet(at url: URL) throws {
        for fileURL in [
            url,
            URL(fileURLWithPath: url.path + "-wal"),
            URL(fileURLWithPath: url.path + "-shm")
        ] {
            if fileManager.fileExists(atPath: fileURL.path) {
                try fileManager.removeItem(at: fileURL)
            }
        }
    }

    private func lastErrorMessage(from connection: OpaquePointer) -> String {
        guard let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite backup error"
        }
        return String(cString: message)
    }
}

private enum SQLiteBackupError: LocalizedError {
    case sourceUnavailable
    case destinationOpenFailed(String)
    case backupFailed(String)
    case replaceRollbackFailed(copyError: String, tempURL: URL, targetURL: URL, rollbackError: String)

    var errorDescription: String? {
        switch self {
        case .sourceUnavailable:
            return "SQLite source connection is unavailable."
        case .destinationOpenFailed(let message):
            return "SQLite backup destination could not be opened: \(message)"
        case .backupFailed(let message):
            return "SQLite backup API failed: \(message)"
        case .replaceRollbackFailed(let copyError, let tempURL, let targetURL, let rollbackError):
            return "备份 copy 失败 (\(copyError))，且原主库恢复也失败 (\(rollbackError))。"
                + " 临时文件: \(tempURL.path)，目标路径: \(targetURL.path)。"
                + " 请手动检查临时文件并恢复到主库位置。"
        }
    }
}
