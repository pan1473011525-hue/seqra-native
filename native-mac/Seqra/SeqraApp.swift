import SwiftUI

@main
struct SeqraApp: App {
    @NSApplicationDelegateAdaptor(SeqraAppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @StateObject private var store: PlannerStore
    @StateObject private var appState = AppState()

    init() {
        AppSettings.registerDefaults()
        AppBrandMigration.migrateSupportDirectoryIfNeeded()
        let legacyRepository = LegacyJSONPlannerRepository()
        let repository = Self.makeStartupRepository(legacyRepository: legacyRepository)
        // task_canvas_items 表由 SQLiteDatabase 统一补建；2.0 无画布 UI，
        // 画布仓库仅保留 Data 层代码，启动期不再实例化。
        let dailyBoard = Self.makeDailyBoardRepository()
        _store = StateObject(wrappedValue: PlannerStore(repository: repository, dailyBoardRepository: dailyBoard))

        #if DEBUG
        runDebugMigrationVerificationIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            // 2.0 动态主题（v2-14）：外观由 ThemeManager 三元模型驱动，
            // 旧浅/暗 appearanceMode / colorPreset / surfacePreset 装配已删除；
            // 换主题整树重建由 ContentView 内 `.id(theme.revision)` 承担（G1）。
            ContentView()
                .environmentObject(store)
                .environmentObject(appState)
                .environmentObject(ThemeManager.shared)
                .frame(minWidth: 1120, minHeight: 720)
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

            CommandGroup(replacing: .undoRedo) {
                Button(store.undoActionName.map { "撤回：\($0)" } ?? "撤回") {
                    store.undoLastOperation()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!store.canUndo)

                Button(store.redoActionName.map { "重做：\($0)" } ?? "重做") {
                    store.redoLastOperation()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!store.canRedo)
            }
        }

        Window("设置", id: "settings") {
            SettingsView()
                .environmentObject(ThemeManager.shared)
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
            NSLog("[PlannerStorage] Migrated tasks: \(result.taskCount)")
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
            NSLog("[PlannerMigration] Migrated tasks: \(result.taskCount)")
            NSLog("[PlannerMigration] Backup path: \(result.backupURL?.path ?? "none")")
            NSLog("[PlannerMigration] Message: \(result.message)")
        } catch {
            NSLog("[PlannerMigration] Migration failed: \(error.localizedDescription)")
        }
    }
}
#endif
