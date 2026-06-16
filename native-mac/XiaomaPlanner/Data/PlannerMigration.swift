import Foundation

enum PlannerMigration {
    enum MigrationResult: Equatable {
        case migrated(taskCount: Int, moduleCount: Int, backupURL: URL)
        case skippedLegacyFileMissing
        case skippedLegacyDataEmpty
        case skippedSQLiteAlreadyHasData
    }

    static func migrateIfNeeded(
        legacyRepository: LegacyJSONPlannerRepository = LegacyJSONPlannerRepository(),
        sqliteRepositoryProvider: () throws -> SQLitePlannerRepository = { try SQLitePlannerRepository() },
        fileManager: FileManager = .default
    ) throws -> MigrationResult {
        guard legacyRepository.hasLegacyFile else {
            return .skippedLegacyFileMissing
        }

        let legacyData = try legacyRepository.exportLegacyJSON()
        let modules = unique(legacyData.modules + legacyData.tasks.map(\.module))
        guard !legacyData.tasks.isEmpty || !modules.isEmpty else {
            return .skippedLegacyDataEmpty
        }

        let sqliteRepository = try sqliteRepositoryProvider()
        guard try !sqliteRepository.hasExistingPlannerData() else {
            return .skippedSQLiteAlreadyHasData
        }

        let normalizedData = PlannerData(tasks: legacyData.tasks, modules: modules)
        let backupURL = backupURL(for: legacyRepository.dataFileURL, fileManager: fileManager)
        try sqliteRepository.importLegacyJSON(normalizedData) {
            try fileManager.copyItem(at: legacyRepository.dataFileURL, to: backupURL)
        }

        return .migrated(
            taskCount: normalizedData.tasks.count,
            moduleCount: normalizedData.modules.count,
            backupURL: backupURL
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
