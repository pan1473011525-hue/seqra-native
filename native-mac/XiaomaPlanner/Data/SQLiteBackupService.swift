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

final class SQLiteBackupService {
    private struct BackupFile {
        let url: URL
        let date: Date
    }

    private static let automaticPrefix = "xiaoma-planner-"
    private static let manualPrefix = "xiaoma-planner-manual-"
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
        let backupFiles = try existingBackupFiles().sorted { $0.date > $1.date }
        guard backupFiles.count > count else { return }

        for backup in backupFiles.dropFirst(count) {
            try removeSQLiteFileSet(at: backup.url)
        }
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
