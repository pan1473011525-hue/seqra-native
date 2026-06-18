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

final class SQLiteBackupService {
    private struct BackupFile {
        let url: URL
        let date: Date
    }

    private static let automaticPrefix = "xiaoma-planner-"
    private static let manualPrefix = "xiaoma-planner-manual-"
    private static let beforeRestorePrefix = "xiaoma-planner-before-restore-"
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

        let requiredTables = ["tasks", "modules", "users", "projects", "sync_state"]
        let missing = checkRequiredTables(connection: connection, tables: requiredTables)
        guard missing.isEmpty else {
            return .missingRequiredTables(url: backupURL, missing: missing)
        }

        guard let taskCount = countRows(connection: connection, table: "tasks"),
              let moduleCount = countRows(connection: connection, table: "modules") else {
            return .queryFailed(url: backupURL, reason: lastErrorMessage(from: connection))
        }

        return .valid(url: backupURL, taskCount: taskCount, moduleCount: moduleCount)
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

        if fileName.hasPrefix(beforeRestorePrefix) { return .beforeRestore }
        if fileName.hasPrefix(manualPrefix) { return .manual }
        if fileName.hasPrefix(automaticPrefix) { return .automatic }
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
                guard fileName.hasPrefix(Self.automaticPrefix),
                      !fileName.hasPrefix(Self.manualPrefix) else {
                    return false
                }
                return fileName.dropFirst(Self.automaticPrefix.count).hasPrefix(today)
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

        if fileName.hasPrefix(Self.manualPrefix) {
            return parseTimestamp(from: fileName, prefix: Self.manualPrefix)
        }

        if fileName.hasPrefix(Self.automaticPrefix) {
            return parseTimestamp(from: fileName, prefix: Self.automaticPrefix)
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

    var errorDescription: String? {
        switch self {
        case .sourceUnavailable:
            return "SQLite source connection is unavailable."
        case .destinationOpenFailed(let message):
            return "SQLite backup destination could not be opened: \(message)"
        case .backupFailed(let message):
            return "SQLite backup API failed: \(message)"
        }
    }
}
