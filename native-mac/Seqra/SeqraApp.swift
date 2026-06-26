import SwiftUI

@main
struct SeqraApp: App {
    @StateObject private var store: PlannerStore
    private let canvasRepository: TaskCanvasRepository

    init() {
        AppBrandMigration.migrateSupportDirectoryIfNeeded()
        let legacyRepository = LegacyJSONPlannerRepository()
        let repository = Self.makeStartupRepository(legacyRepository: legacyRepository)
        canvasRepository = Self.makeTaskCanvasRepository()
        _store = StateObject(wrappedValue: PlannerStore(repository: repository))

        #if DEBUG
        runDebugMigrationVerificationIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView(canvasRepository: canvasRepository)
                .environmentObject(store)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建任务") {
                    NotificationCenter.default.post(name: .openAddTaskSheet, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command])
            }
        }
    }
}

extension Notification.Name {
    static let openAddTaskSheet = Notification.Name("openAddTaskSheet")
}

private extension SeqraApp {
    static func makeStartupRepository(legacyRepository: LegacyJSONPlannerRepository) -> PlannerRepository {
        do {
            let database = SQLiteDatabase()
            let sqliteRepository = try SQLitePlannerRepository(database: database)
            let result = try PlannerMigration.migrateIfNeeded(
                legacyRepository: legacyRepository,
                sqliteRepositoryProvider: { sqliteRepository }
            )
            let backupService = SQLiteBackupService(database: database)
            let backupResult = backupService.createDailyBackupIfNeeded()
            NSLog("[PlannerStorage] SQLite startup repository ready.")
            NSLog("[PlannerStorage] Migration status: \(result.status.rawValue)")
            NSLog("[PlannerStorage] Migrated tasks: \(result.taskCount), modules: \(result.moduleCount)")
            NSLog("[PlannerStorage] Backup path: \(result.backupURL?.path ?? "none")")
            NSLog("[PlannerBackup] Directory: \(backupService.backupDirectoryURL.path)")
            NSLog("[PlannerBackup] Daily backup status: \(backupResult.status)")
            NSLog("[PlannerBackup] Daily backup path: \(backupResult.backupURL?.path ?? "none")")
            NSLog("[PlannerBackup] Message: \(backupResult.message)")
            return sqliteRepository
        } catch {
            NSLog("[PlannerStorage] SQLite startup failed, falling back to legacy JSON: \(error.localizedDescription)")
            NSLog("[PlannerStorage] SQLite backups directory: \(SQLiteBackupService(database: SQLiteDatabase()).backupDirectoryURL.path)")
            NSLog("[PlannerStorage] Backup restore is not automatic; choose-backup restore is reserved for a later phase.")
            return legacyRepository
        }
    }

    static func makeTaskCanvasRepository() -> TaskCanvasRepository {
        do {
            return try SQLiteTaskCanvasRepository()
        } catch {
            NSLog("[TaskCanvas] SQLite repository unavailable: \(error.localizedDescription)")
            return DisabledTaskCanvasRepository(error: error)
        }
    }
}

#if DEBUG
private extension SeqraApp {
    func runDebugMigrationVerificationIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("--migrate-json-to-sqlite") else {
            return
        }

        let legacyRepository = LegacyJSONPlannerRepository()
        NSLog("[PlannerMigration] DEBUG migration requested.")
        NSLog("[PlannerMigration] Legacy JSON path: \(legacyRepository.dataFileURL.path)")
        NSLog("[PlannerMigration] Legacy JSON exists: \(legacyRepository.hasLegacyFile)")

        do {
            let result = try PlannerMigration.migrateIfNeeded(legacyRepository: legacyRepository)
            NSLog("[PlannerMigration] SQLite had data: \(result.sqliteHadData)")
            NSLog("[PlannerMigration] Status: \(result.status.rawValue)")
            NSLog("[PlannerMigration] Migrated tasks: \(result.taskCount)")
            NSLog("[PlannerMigration] Migrated modules: \(result.moduleCount)")
            NSLog("[PlannerMigration] Backup path: \(result.backupURL?.path ?? "none")")
            NSLog("[PlannerMigration] Message: \(result.message)")
        } catch {
            NSLog("[PlannerMigration] Migration failed: \(error.localizedDescription)")
        }
    }
}
#endif
