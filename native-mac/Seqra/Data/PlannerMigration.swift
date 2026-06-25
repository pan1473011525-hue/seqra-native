import Foundation

enum PlannerMigration {
    enum MigrationStatus: String, Equatable {
        case migrated
        case skippedLegacyFileMissing
        case skippedLegacyDataEmpty
        case skippedSQLiteAlreadyHasData
    }

    struct MigrationResult: Equatable {
        var status: MigrationStatus
        var taskCount: Int
        var moduleCount: Int
        var backupURL: URL?
        var legacyFileExists: Bool
        var sqliteHadData: Bool
        var message: String
    }

    static func migrateIfNeeded(
        legacyRepository: LegacyJSONPlannerRepository = LegacyJSONPlannerRepository(),
        sqliteRepositoryProvider: () throws -> SQLitePlannerRepository = { try SQLitePlannerRepository() },
        fileManager: FileManager = .default
    ) throws -> MigrationResult {
        guard legacyRepository.hasLegacyFile else {
            return MigrationResult(
                status: .skippedLegacyFileMissing,
                taskCount: 0,
                moduleCount: 0,
                backupURL: nil,
                legacyFileExists: false,
                sqliteHadData: false,
                message: "旧 JSON 不存在，跳过迁移。"
            )
        }

        let legacyData = try legacyRepository.exportLegacyJSON()
        let modules = unique(legacyData.modules + legacyData.tasks.map(\.module))
        guard !legacyData.tasks.isEmpty || !modules.isEmpty else {
            return MigrationResult(
                status: .skippedLegacyDataEmpty,
                taskCount: 0,
                moduleCount: 0,
                backupURL: nil,
                legacyFileExists: true,
                sqliteHadData: false,
                message: "旧 JSON 为空，跳过迁移。"
            )
        }

        let sqliteRepository = try sqliteRepositoryProvider()
        let sqliteHadData = try sqliteRepository.hasExistingPlannerData()
        guard !sqliteHadData else {
            return MigrationResult(
                status: .skippedSQLiteAlreadyHasData,
                taskCount: legacyData.tasks.count,
                moduleCount: modules.count,
                backupURL: nil,
                legacyFileExists: true,
                sqliteHadData: true,
                message: "SQLite 已有任务或模块，跳过迁移。"
            )
        }

        let normalizedData = PlannerData(tasks: legacyData.tasks, modules: modules)
        let backupURL = backupURL(for: legacyRepository.dataFileURL, fileManager: fileManager)
        try sqliteRepository.importLegacyJSON(normalizedData) {
            try fileManager.copyItem(at: legacyRepository.dataFileURL, to: backupURL)
        }

        return MigrationResult(
            status: .migrated,
            taskCount: normalizedData.tasks.count,
            moduleCount: normalizedData.modules.count,
            backupURL: backupURL,
            legacyFileExists: true,
            sqliteHadData: false,
            message: "迁移完成。"
        )
    }

    private static func backupURL(for legacyURL: URL, fileManager: FileManager) -> URL {
        let folder = legacyURL.deletingLastPathComponent()
        let preferred = folder.appendingPathComponent("native-planner.legacy_backup.json")
        guard fileManager.fileExists(atPath: preferred.path) else {
            return preferred
        }

        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        return folder.appendingPathComponent("native-planner.legacy_backup-\(formatter.string(from: Date())).json")
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }
    }
}
