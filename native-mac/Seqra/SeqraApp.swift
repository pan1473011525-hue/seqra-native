import SwiftUI
import AppKit

@main
struct SeqraApp: App {
    @NSApplicationDelegateAdaptor(SeqraAppDelegate.self) private var appDelegate
    @StateObject private var startup = PlannerStartupState()
    @StateObject private var appState = AppState()

    var body: some Scene {
        Window("序格", id: SeqraWindowRegistry.sceneID) {
            Group {
            if let store = startup.store {
            // 六款内置主题由 ThemeManager 统一驱动。
            ContentView()
                .environmentObject(store)
                .environmentObject(appState)
                .environmentObject(ThemeManager.shared)
                .frame(minWidth: 1040, minHeight: 620)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Text("本地数据暂时无法打开").font(.headline)
                    Text("序格没有切换到旧数据，也没有重建数据库。请排除存储问题后重试。")
                    Text(startup.failure ?? "未知存储错误").textSelection(.enabled)
                    HStack {
                        Button("重试") { startup.load() }
                        Button("退出序格") { NSApp.terminate(nil) }
                    }
                }.padding(24).frame(minWidth: 520, minHeight: 260)
            }
            }
            .background(SeqraWindowConfigurator(role: .main))
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建任务") {
                    NotificationCenter.default.post(name: .openAddTaskSheet, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command])
            }

            CommandGroup(replacing: .undoRedo) {
                Button(startup.store?.undoActionName.map { "撤回：\($0)" } ?? "撤回") {
                    startup.store?.undoFromInterface()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!(startup.store?.canUndoFromInterface ?? false))

                Button(startup.store?.redoActionName.map { "重做：\($0)" } ?? "重做") {
                    startup.store?.redoFromInterface()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!(startup.store?.canRedoFromInterface ?? false))
            }
        }

    }
}

@MainActor
final class PlannerStartupState: ObservableObject {
    @Published private(set) var store: PlannerStore?
    @Published private(set) var failure: String?
    private let repositoryFactory: () throws -> PlannerRepository
    private let dailyFactory: () -> DailyBoardRepository

    init(repositoryFactory: (() throws -> PlannerRepository)? = nil,
         dailyFactory: (() -> DailyBoardRepository)? = nil) {
        #if DEBUG
        if repositoryFactory == nil && ProcessInfo.processInfo.arguments.contains("--seqra-core-tests") {
            self.repositoryFactory = { throw NSError(domain: "test-only", code: 1) }
            self.dailyFactory = { SeqraApp.makeDailyBoardRepository() }
            Task { await CoreReliabilityTests.run() }
            return
        }
        #endif
        AppSettings.registerDefaults()
        AppBrandMigration.migrateSupportDirectoryIfNeeded()
        self.repositoryFactory = repositoryFactory ?? {
            try SeqraApp.makeStartupRepository(legacyRepository: LegacyJSONPlannerRepository())
        }
        self.dailyFactory = dailyFactory ?? { SeqraApp.makeDailyBoardRepository() }
        load()
    }

    func load() {
        do {
            let repository = try repositoryFactory()
            // Read failures must also keep startup in recovery state.
            _ = try repository.loadTasks()
            _ = try repository.loadSpaces()
            _ = try repository.loadSpaceModules(spaceID: nil)
            _ = try repository.loadCycles(spaceID: nil)
            // No store, background polling or sync UI exists until open succeeds.
            let loaded = PlannerStore(repository: repository, dailyBoardRepository: dailyFactory())
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--seqra-demo-data") { loaded.seedDemoData() }
            #endif
            store = loaded
            failure = nil
        } catch {
            store = nil
            failure = error.localizedDescription
        }
    }
}

extension Notification.Name {
    static let openAddTaskSheet = Notification.Name("openAddTaskSheet")
}

extension SeqraApp {
    static func makeStartupRepository(legacyRepository: LegacyJSONPlannerRepository) throws -> PlannerRepository {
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
            NSLog("[PlannerStorage] Startup blocked: %@", error.localizedDescription)
            throw error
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
