#if DEBUG
import Foundation
import AppKit
import SwiftUI
import SQLite3

@MainActor
enum CoreReliabilityTests {
    static func check(_ value: Bool, _ message: String) throws {
        if !value { throw NSError(domain: message, code: 1) }
        print("PASS " + message)
    }
    static func run() async {
        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }
        catch { print("SEQRA_MAC_CORE_TESTS_FAILED: \(error)"); exit(1) }
    }
    static func suite() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let db = SQLiteDatabase(databaseURL: root.appendingPathComponent("test.sqlite"))
        let repository = try SQLitePlannerRepository(database: db)
        var errors: [String] = []
        let store = PlannerStore(repository: repository, writeFailureReporter: { errors.append($0) })
        var task = PlannerTask(id: UUID(), title: "original", owner: "我", start: Date(), end: Date(), order: 0,
            priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil)
        try check(store.addTask(task), "normal task save succeeds")
        let before = try repository.loadTasks()
        let history = store.undoActionName
        try db.execute("CREATE TRIGGER injected_update BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'injected write failure'); END;")
        task.title = "unsaved draft"
        try check(!store.updateTask(task), "failed edit reports false")
        try check(try repository.loadTasks().first?.title == "original", "failed edit leaves persisted task unchanged")
        try check(store.tasks.first?.title == "original" && store.undoActionName == history && errors.count == 1, "failed edit preserves model and undo history, reports error")
        var statement: OpaquePointer?
        sqlite3_prepare_v2(db.connection, "SELECT COUNT(*) FROM task_revisions;", -1, &statement, nil)
        sqlite3_step(statement)
        let revisions = sqlite3_column_int(statement, 0); sqlite3_finalize(statement)
        try check(revisions == 0, "failed task update rolls revision back")
        try db.execute("DROP TRIGGER injected_update;")
        try check(store.updateTask(task), "retry commits draft")
        try db.execute("CREATE TRIGGER injected_insert BEFORE INSERT ON tasks BEGIN SELECT RAISE(ABORT, 'injected insert failure'); END;")
        task.id = UUID()
        try check(!store.addTask(task) && store.tasks.count == before.count, "failed create leaves no phantom task")
        try db.execute("DROP TRIGGER injected_insert;")
        let now = Date()
        let space = ProjectRecord(id: UUID(), name: "test space", description: "backup", createdAt: now, updatedAt: now, deletedAt: nil)
        let branch = SpaceModuleRecord(id: UUID(), spaceID: space.id, name: "branch", sortOrder: 10, createdAt: now, updatedAt: now, deletedAt: nil)
        try repository.saveSpace(space); try repository.saveSpaceModule(branch)
        var rootTask = try repository.loadTasks()[0]; rootTask.spaceID = space.id; rootTask.spaceModuleID = branch.id
        try repository.saveTask(rootTask)
        var child = rootTask; child.id = UUID(); child.parentTaskID = rootTask.id; child.title = "step"
        try repository.saveTask(child)
        try repository.saveTaskFolderURL(root, for: rootTask.id)
        let daily = try SQLiteDailyBoardRepository(database: db)
        // Merge a fixture directly to avoid touching the user's outbound queue.
        let placement = DailyTaskPlacement(id: UUID().uuidString, date: "2026-09-05", taskId: rootTask.id.uuidString,
            sortOrder: 1, createdAt: now, updatedAt: now, deletedAt: nil)
        try daily.mergeRemoteDailyPlacements([placement])
        let backup = SQLiteBackupService(database: db)
        let expectedSpaces = try repository.loadSpaces()
        let expectedBranches = try repository.loadSpaceModules(spaceID: space.id)
        let saved = backup.createManualBackup()
        try check(saved.status == .created, "manual SQLite backup created")
        let backupURL = saved.backupURL!
        let baseline = try repository.loadTasks().first!.title
        var changed = try repository.loadTasks()[0]; changed.title = "after backup"
        try repository.saveTask(changed)
        let restore = backup.restoreFromBackup(at: backupURL)
        try check(restore.status == .restored && restore.preRestoreBackupURL != nil, "restore retains pre-restore safety backup")
        try check(try repository.loadTasks()[0].title == baseline, "restored database contains original task")
        try check(try repository.loadSpaces() == expectedSpaces && repository.loadSpaceModules(spaceID: space.id) == expectedBranches, "backup restores space and branch")
        try check(try repository.loadTasks().contains { $0.id == child.id && $0.parentTaskID == rootTask.id && $0.spaceModuleID == branch.id }, "backup restores child relation and workspace")
        try check(try repository.taskFolderURL(for: rootTask.id)?.standardizedFileURL.path == root.standardizedFileURL.path && daily.fetchDailyPlacements(date: Calendar.planner.date(from: DateComponents(year: 2026, month: 9, day: 5))!).count == 1, "backup restores local folder and daily placement")
        let fresh = try SQLitePlannerRepository(database: SQLiteDatabase(databaseURL: db.databaseURL))
        try check(try fresh.loadTasks().count == 2, "restored data readable through new SQLite connection")
        let invalid = root.appendingPathComponent("corrupt.sqlite")
        try Data("not sqlite".utf8).write(to: invalid)
        let failingStartup = PlannerStartupState(repositoryFactory: { try SQLitePlannerRepository(database: SQLiteDatabase(databaseURL: invalid)) })
        try check(failingStartup.store == nil && failingStartup.failure != nil, "corrupt database enters explicit startup failure")
        try check(try Data(contentsOf: invalid) == Data("not sqlite".utf8), "startup failure preserves source database")
        let legacy = LegacyJSONPlannerRepository(dataFileURL: root.appendingPathComponent("legacy.json"))
        var legacyTask = rootTask; legacyTask.spaceID = nil; legacyTask.spaceModuleID = nil
        try legacy.importLegacyJSON(PlannerData(tasks: [legacyTask]))
        let migrationDB = try SQLitePlannerRepository(database: SQLiteDatabase(databaseURL: root.appendingPathComponent("migration.sqlite")))
        let migration = try PlannerMigration.migrateIfNeeded(legacyRepository: legacy, sqliteRepositoryProvider: { migrationDB })
        try check(migration.status == .migrated && migration.backupURL != nil, "legitimate legacy migration retains backup")
        try Data("broken old legacy".utf8).write(to: legacy.dataFileURL)
        let skipped = try PlannerMigration.migrateIfNeeded(legacyRepository: legacy, sqliteRepositoryProvider: { migrationDB })
        try check(skipped.status == .skippedSQLiteAlreadyHasData, "existing SQLite is not blocked by obsolete legacy corruption")
        try await verifyContextPanel(store: store, task: rootTask)
        // Real AppKit windows, independent from the user's release process.
        let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 520, height: 320), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments[AppSettings.Keys.closeAction] = "hide"
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        window.delegate = MainWindowCloseDelegate.shared
        SeqraWindowRegistry.registerMainWindow(window)
        let delegate = SeqraAppDelegate()
        for _ in 0..<100 {
            window.performClose(nil)
            _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            try check(window.isVisible, "close/reopen cycle")
        }
        window.orderOut(nil)
        let auxiliary = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 200, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
        auxiliary.isReleasedWhenClosed = false; auxiliary.orderFront(nil)
        _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
        try check(window.isVisible, "visible auxiliary does not block main reopen")
        window.miniaturize(nil)
        _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        try check(!window.isMiniaturized && window.isVisible, "minimized main is restored")
        window.setFrameOrigin(NSPoint(x: -50000, y: -50000))
        _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        try check(NSScreen.screens.contains { $0.visibleFrame.intersects(window.frame) }, "off-screen main returns to a display")
        window.identifier = nil; window.orderOut(nil)
        SeqraWindowRegistry.createMainWindow = nil
        try check(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false), "missing registry allows system fallback")
        var requests = 0
        SeqraWindowRegistry.createMainWindow = { requests += 1 }
        for _ in 0..<20 { _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false) }
        try check(requests == 1, "missing main requests one scene without duplicate reopen requests")
        window.close(); auxiliary.close()
    }
    static func verifyContextPanel(store: PlannerStore, task: PlannerTask) async throws {
        let state = AppState()
        let host = NSHostingView(rootView: AppShell(
            sidebar: { Text("Sidebar") },
            workspace: { Text("Workspace") },
            contextPanel: { ContextPanelView(selectedTask: task).background(PanelPresenceProbe()) }
        ).environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 720),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.close() }
        func probe(in view: NSView) -> NSView? {
            if view.identifier?.rawValue == "seqra-test-context-panel" { return view }
            return view.subviews.lazy.compactMap { probe(in: $0) }.first
        }
        for width in [860.0, 900.0, 1040.0, 1200.0, 900.0] {
            window.setContentSize(NSSize(width: width, height: 720))
            try await Task.sleep(for: .milliseconds(150))
            host.layoutSubtreeIfNeeded()
            guard let panel = probe(in: host) else { throw NSError(domain: "Context panel missing at width \(width)", code: 1) }
            let frame = panel.convert(panel.bounds, to: host)
            try check(frame.width >= 319 && frame.minX >= 0 && frame.maxX <= host.bounds.width + 1,
                "detail panel remains mounted and visible at width \(width)")
        }
        var previewTask = store.tasks.first ?? task
        previewTask.title = "秋冬形象与浴室柜互动拍摄任务"
        _ = store.updateTask(previewTask)
        state.selectTask(previewTask)
        let complete = NSHostingView(rootView: ContentView()
            .environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared)
            .frame(minWidth: 1040, minHeight: 620))
        window.contentView = complete
        window.setContentSize(NSSize(width: 1040, height: 760))
        try await Task.sleep(for: .milliseconds(250))
        complete.layoutSubtreeIfNeeded()
        try check(complete.fittingSize.width >= 1040, "complete workspace preserves three-column minimum width")
        if let bitmap = complete.bitmapImageRepForCachingDisplay(in: complete.bounds) {
            complete.cacheDisplay(in: complete.bounds, to: bitmap)
            if let png = bitmap.representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: "/private/tmp/seqra-context-panel-regression.png"))
            }
        }
    }

}
private struct PanelPresenceProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(); view.identifier = NSUserInterfaceItemIdentifier("seqra-test-context-panel"); return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif
