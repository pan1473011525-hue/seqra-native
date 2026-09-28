import SwiftUI
import AppKit
import Combine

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
                .task {
                    HistoryMenuController.shared.install(store: store)
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--seqra-menu-tests") {
                        await CoreReliabilityTests.runMenuUndo(store: store, state: appState)
                    }
                    #endif
                }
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
        .defaultSize(width: 1248, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建任务") {
                    NotificationCenter.default.post(name: .openAddTaskSheet, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command])
            }

            CommandGroup(replacing: .undoRedo) { }

        }

    }
}

/// Native menu validation reads the current responder/history at key dispatch time.
/// SwiftUI scene command snapshots can leave a previously disabled shortcut stale.
@MainActor
final class HistoryMenuController: NSObject, NSMenuItemValidation {
    static let shared = HistoryMenuController()
    private weak var store: PlannerStore?
    private var keyMonitor: Any?
    private var historySubscription: AnyCancellable?
    private weak var menu: NSMenu?
    private let undoTag = 25001
    private let redoTag = 25002

    func install(store: PlannerStore, attempt: Int = 0) {
        if self.store !== store {
            self.store = store
            historySubscription = store.objectWillChange.sink { [weak self] in
                DispatchQueue.main.async { self?.menu?.update() }
            }
        }
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                guard flags.contains(.command), !flags.contains(.option), !flags.contains(.control),
                      event.charactersIgnoringModifiers?.lowercased() == "z", let store = self?.store else { return event }
                // Dispatch before menu shortcut lookup can swallow a stale disabled item.
                if flags.contains(.shift) { store.redoFromInterface() }
                else { store.undoFromInterface() }
                self?.menu?.update()
                return nil
            }
        }
        guard let editMenu = NSApp.mainMenu?.items.compactMap(\.submenu).first(where: { menu in
            menu.items.contains { $0.keyEquivalent == "x" && $0.keyEquivalentModifierMask.contains(.command) }
        }) else {
            if attempt < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, weak store] in
                    if let store { self?.install(store: store, attempt: attempt + 1) }
                }
            }
            return
        }
        self.menu = editMenu
        guard editMenu.item(withTag: undoTag) == nil else { editMenu.update(); return }
        let undo = NSMenuItem(title: "撤销", action: #selector(undoAction(_:)), keyEquivalent: "z")
        undo.target = self; undo.tag = undoTag; undo.keyEquivalentModifierMask = [.command]
        let redo = NSMenuItem(title: "重做", action: #selector(redoAction(_:)), keyEquivalent: "Z")
        redo.target = self; redo.tag = redoTag; redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.insertItem(undo, at: 0)
        editMenu.insertItem(redo, at: 1)
        editMenu.insertItem(.separator(), at: 2)
        editMenu.update()
    }
    @objc private func undoAction(_ sender: Any?) { store?.undoFromInterface() }
    @objc private func redoAction(_ sender: Any?) { store?.redoFromInterface() }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let store else { return false }
        if item.tag == undoTag {
            item.title = !store.isEditingText ? (store.undoActionName.map { "撤销：\($0)" } ?? "撤销") : "撤销文字"
            return store.canUndoFromInterface
        }
        item.title = !store.isEditingText ? (store.redoActionName.map { "重做：\($0)" } ?? "重做") : "重做文字"
        return store.canRedoFromInterface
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
        if repositoryFactory == nil && ProcessInfo.processInfo.arguments.contains("--seqra-glass-qa") {
            let database = SQLiteDatabase(databaseURL: FileManager.default.temporaryDirectory.appendingPathComponent("seqra-glass-qa-" + UUID().uuidString + ".sqlite"))
            self.repositoryFactory = { try SQLitePlannerRepository(database: database) }
            self.dailyFactory = { try! SQLiteDailyBoardRepository(database: database) }
            load()
            store?.seedGlassFixture()
            return
        }
        if repositoryFactory == nil && ProcessInfo.processInfo.arguments.contains("--seqra-menu-tests") {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-menu-" + UUID().uuidString + ".sqlite")
            self.repositoryFactory = { try SQLitePlannerRepository(database: SQLiteDatabase(databaseURL: path)) }
            self.dailyFactory = { SeqraApp.makeDailyBoardRepository() }
            self.store = try! PlannerStore(repository: self.repositoryFactory())
            return
        }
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
