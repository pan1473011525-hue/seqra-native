import SwiftUI

@main
struct SeqraApp: App {
    @NSApplicationDelegateAdaptor(SeqraAppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppSettings.Keys.appearanceMode) private var appearanceMode = SeqraAppearanceMode.system.rawValue
    @StateObject private var store: PlannerStore
    @StateObject private var appState = AppState()
    private let canvasRepository: TaskCanvasRepository
    let dailyBoardRepository: DailyBoardRepository

    init() {
        AppSettings.registerDefaults()
        AppBrandMigration.migrateSupportDirectoryIfNeeded()
        let legacyRepository = LegacyJSONPlannerRepository()
        let repository = Self.makeStartupRepository(legacyRepository: legacyRepository)
        canvasRepository = Self.makeTaskCanvasRepository()
        dailyBoardRepository = Self.makeDailyBoardRepository()
        _store = StateObject(wrappedValue: PlannerStore(repository: repository))

        #if DEBUG
        runDebugMigrationVerificationIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            let resolvedAppearance = SeqraAppearanceMode(rawValue: appearanceMode) ?? .system
            ContentView(canvasRepository: canvasRepository, dailyBoardRepository: dailyBoardRepository)
                .environmentObject(store)
                .environmentObject(appState)
                .frame(minWidth: 1120, minHeight: 720)
                .preferredColorScheme(resolvedAppearance.colorScheme)
                .onAppear {
                    AppSettings.applyAppearanceMode(resolvedAppearance)
                }
                .onChange(of: appearanceMode) { _, newValue in
                    AppSettings.applyAppearanceMode(SeqraAppearanceMode(rawValue: newValue) ?? .system)
                }
                .background(SeqraWindowConfigurator(role: .main))
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("设置...") {
                    openWindow(id: "settings")
                }
                .keyboardShortcut(",", modifiers: [.command])

                Divider()
            }

            CommandGroup(replacing: .newItem) {
                Button("新建任务") {
                    NotificationCenter.default.post(name: .openAddTaskSheet, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command])
            }
        }

        Window("设置", id: "settings") {
            SettingsView()
        }
        .windowResizability(.contentSize)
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
            let backupResult = AppSettings.automaticDailyBackup
                ? backupService.createDailyBackupIfNeeded(keepLatest: AppSettings.backupRetentionCount)
                : BackupResult(
                    status: .skippedAlreadyBackedUpToday,
                    backupURL: nil,
                    message: "Daily SQLite backup disabled in settings."
                )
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

    static func makeDailyBoardRepository() -> DailyBoardRepository {
        do {
            let repository = try SQLiteDailyBoardRepository()
            NSLog("[DailyBoard] SQLite daily board repository ready.")
            return repository
        } catch {
            NSLog("[DailyBoard] SQLite daily board repository unavailable: \(error.localizedDescription)")
            return DisabledDailyBoardRepository(error: error)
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
