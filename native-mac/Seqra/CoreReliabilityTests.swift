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
    static var menuTestStarted = false
    static func runMenuUndo(store: PlannerStore, state: AppState) async {
        guard !menuTestStarted else { return }; menuTestStarted = true
        do {
            func waitFor(_ condition: () -> Bool) async throws {
                for _ in 0..<100 {
                    if condition() { return }
                    try await Task.sleep(for: .milliseconds(20))
                }
            }

            try await Task.sleep(for: .milliseconds(600))
            let task = PlannerTask(id: UUID(), title: "快捷键测试", owner: "我", start: Date(), end: Date(), order: 0,
                priority: .medium, status: .todo, noteColor: .paper, note: "保存前", deletedAt: nil)
            try check(store.addTask(task), "menu fixture saved")
            store.noteDrafts[task.id] = "保存前"
            state.selectTask(task)
            try await Task.sleep(for: .milliseconds(250))
            guard let window = NSApp.windows.first(where: { $0.isVisible && String(describing: type(of: $0)).contains("AppKitWindow") }) else {
                throw NSError(domain: "Actual application window missing", code: 1)
            }
            window.isReleasedWhenClosed = false
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(250))
            func editor(_ view: NSView) -> InlineNoteTextView? {
                if let text = view as? InlineNoteTextView { return text }
                return view.subviews.lazy.compactMap { editor($0) }.first
            }
            guard let content = window.contentView, let text = editor(content) else { throw NSError(domain: "Missing menu editor", code: 1) }
            window.makeFirstResponder(text)
            text.selectAll(nil); text.insertText("保存后", replacementRange: text.selectedRange())
            try await Task.sleep(for: .milliseconds(200))
            func shortcut(redo: Bool = false) -> Bool {
                let event = NSEvent.keyEvent(with: .keyDown, location: .zero,
                    modifierFlags: redo ? [.command, .shift] : [.command], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: redo ? "Z" : "z", charactersIgnoringModifiers: redo ? "Z" : "z",
                    isARepeat: false, keyCode: 6)!
                NSApp.postEvent(event, atStart: false)
                return true
            }
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(text)
            try await Task.sleep(for: .milliseconds(100))
            try check(window.isKeyWindow, "actual application window owns keyboard focus")
            try check(shortcut(), "keyboard event sent for Command Z during editing")
            try await waitFor { text.string == "保存前" }
            try check(text.string == "保存前", "keyboard undo restores input")
            try check(shortcut(redo: true), "keyboard event sent for Shift Command Z during editing")
            try await waitFor { text.string == "保存后" }
            try check(text.string == "保存后", "keyboard redo restores input")
            let outside = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 350, y: 10),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 3, clickCount: 1, pressure: 1)!
            NSApp.postEvent(outside, atStart: false)
            let outsideUp = NSEvent.mouseEvent(with: .leftMouseUp, location: outside.locationInWindow,
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 4, clickCount: 1, pressure: 0)!
            NSApp.postEvent(outsideUp, atStart: false)
            try await waitFor { store.noteDrafts[task.id] == nil }
            try check(store.noteDrafts[task.id] == nil && store.tasks.first { $0.id == task.id }?.note == "保存后",
                "outside mouse click commits note")
            try check(shortcut(), "keyboard event sent for Command Z after save")
            try await waitFor { store.tasks.first { $0.id == task.id }?.note == "保存前" }
            try check(store.tasks.first { $0.id == task.id }?.note == "保存前", "keyboard undo restores saved note")
            try check(shortcut(redo: true), "keyboard event sent for Shift Command Z after save")
            try await waitFor { store.tasks.first { $0.id == task.id }?.note == "保存后" }
            try check(store.tasks.first { $0.id == task.id }?.note == "保存后", "keyboard redo restores saved note")
            guard let menu = NSApp.mainMenu?.items.compactMap(\.submenu).first(where: { $0.item(withTag: 25001) != nil }) else {
                throw NSError(domain: "Undo menu missing", code: 1)
            }
            menu.update() // Opening a native menu validates its items.
            menu.performActionForItem(at: menu.indexOfItem(withTag: 25001))
            try await waitFor { store.tasks.first { $0.id == task.id }?.note == "保存前" }
            try check(store.tasks.first { $0.id == task.id }?.note == "保存前", "clicking native undo menu restores saved note")
            menu.update()
            menu.performActionForItem(at: menu.indexOfItem(withTag: 25002))
            try await waitFor { store.tasks.first { $0.id == task.id }?.note == "保存后" }
            try check(store.tasks.first { $0.id == task.id }?.note == "保存后", "clicking native redo menu restores saved note")
            window.close()
            print("SEQRA_MENU_UNDO_TESTS_PASSED")
            exit(0)
        } catch { print("SEQRA_MENU_UNDO_TESTS_FAILED: \(error)"); exit(1) }
    }

    static func suite() async throws {
        try await verifySummaryAPI()
        try verifyProgressAutomation()
        try verifyBranchColorPreferences()
        try verifyVerticalStepTargets()
        try await verifyInlineNoteUI()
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
        try check(skipped.status == .skippedMigrationAlreadyCompleted, "existing SQLite is not blocked by obsolete legacy corruption")
        try await verifyContextActions()
        try await verifyContextPanel(store: store, task: rootTask)
        try await verifyPairingPresentation()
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
        // SwiftUI may finish creating its launch scene while the async tests run.
        // Exclude that test-process scene when exercising the missing-window case.
        let launchWindows = NSApp.windows.filter { $0 !== window && $0.identifier?.rawValue == "seqra-main" }
        launchWindows.forEach { $0.identifier = nil; $0.orderOut(nil) }
        defer { launchWindows.forEach { $0.identifier = NSUserInterfaceItemIdentifier("seqra-main") } }
        window.identifier = nil; window.orderOut(nil)
        SeqraWindowRegistry.createMainWindow = nil
        try check(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false), "missing registry allows system fallback")
        var requests = 0
        SeqraWindowRegistry.createMainWindow = { requests += 1 }
        for _ in 0..<20 { _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false) }
        try check(requests == 1, "missing main requests one scene without duplicate reopen requests")
        window.close(); auxiliary.close()
    }
    static func verifySummaryAPI() async throws {
        let config = SummaryConfiguration(endpoint: "https://api.deepseek.com/", model: "test-model")
        let api = SummaryAPI(configuration: config, key: "test-key")
        let request = try api.request(messages: [["role": "user", "content": "测试"]])
        try check(request.url?.absoluteString == "https://api.deepseek.com/chat/completions", "DeepSeek base URL joins correctly")
        let custom = SummaryConfiguration(endpoint: "https://example.test/v1", model: "custom")
        try check(try SummaryAPI(configuration: custom, key: "test").request(messages: []).url?.path == "/v1/chat/completions", "compatible v1 path preserved")
        try check(config.keyAccount != custom.keyAccount, "credentials are scoped to API endpoint")
        for address in ["http://example.test", "https://user:pass@example.test", "https://example.test?key=x", "https://example.test/chat/completions"] {
            do { _ = try SummaryConfiguration(endpoint: address).baseURL(); throw NSError(domain: "Invalid URL accepted", code: 1) }
            catch is SummaryError { }
        }
        let keyAccount = "https://summary-test.invalid/" + UUID().uuidString
        defer { try? SummaryKeychain.remove(account: keyAccount) }
        try SummaryKeychain.save("test-only-secret", account: keyAccount)
        try check(try SummaryKeychain.read(account: keyAccount) == "test-only-secret", "API key roundtrips through Keychain")
        try SummaryKeychain.remove(account: keyAccount)
        try check(try SummaryKeychain.read(account: keyAccount) == nil, "API key can be removed without touching other endpoints")
        let item = WorkSummary(overview: "本期完成拍摄。", items: [.init(text: "完成前期拍摄。", sourceIDs: ["a"])])
        let raw = String(decoding: try JSONEncoder().encode(item), as: UTF8.self)
        try check(try SummaryAPI.decode("```json\n" + raw + "\n```", allowedIDs: ["a"]).items.count == 1, "structured summary accepts valid source IDs")
        do { _ = try SummaryAPI.decode(raw, allowedIDs: ["b"]); throw NSError(domain: "Invented source accepted", code: 1) }
        catch is SummaryError { }
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [SummaryMockProtocol.self]
        let session = URLSession(configuration: settings)
        defer { session.invalidateAndCancel() }
        SummaryMockProtocol.status = 200
        SummaryMockProtocol.body = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": raw], "finish_reason": "stop"]]])
        let mock = SummaryAPI(configuration: custom, key: "not-a-real-key", session: session)
        let fact = SummaryFact(id: "a", title: "拍摄", project: "微光", status: "推进中", note: "", steps: [], events: ["前期拍摄已完成"])
        try check(try await mock.generate(facts: [fact], period: "本周", concise: true).items[0].sourceIDs == ["a"], "mock API generation returns traced summary")
        SummaryMockProtocol.status = 401
        do { _ = try await mock.completion(messages: []); throw NSError(domain: "401 accepted", code: 1) }
        catch let error as SummaryError { try check(error.localizedDescription.contains("401"), "authentication failure gives actionable error") }
        SummaryMockProtocol.status = 200
        SummaryMockProtocol.body = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": raw], "finish_reason": "length"]]])
        do { _ = try await mock.completion(messages: []); throw NSError(domain: "Truncated response accepted", code: 1) }
        catch is SummaryError { }
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-summary-" + UUID().uuidString + ".sqlite")
        let db = SQLiteDatabase(databaseURL: path)
        let repo = try SQLitePlannerRepository(database: db)
        let now = Date()
        var task = PlannerTask(id: UUID(), title: "旧任务", owner: "我", start: now, end: now, order: 0,
            priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil)
        try repo.saveTask(task)
        task.status = .done; task.updatedAt = now
        try repo.saveTask(task)
        task.note = "补充备注"; try repo.saveTask(task)
        let activities = try repo.loadWorkActivities()
        try check(activities.count == 2 && activities.filter { $0.beforeStatus != $0.status }.count == 1, "note edit does not duplicate completion activity")
        let before = activities.count
        try db.execute("CREATE TRIGGER summary_failure BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'failure'); END;")
        task.status = .todo
        do { try repo.saveTask(task); throw NSError(domain: "Write should fail", code: 1) } catch is SQLitePlannerRepository.RepositoryError { }
        try check(try repo.loadWorkActivities().count == before, "failed writes leave no phantom work activity")
        try db.execute("DROP TRIGGER summary_failure;")
        try repo.saveTask(task)
        try check(try repo.loadWorkActivities().last?.status == TaskStatus.todo.rawValue, "reopening is retained in activity history")
        let facts = SummaryFacts.build(tasks: [task], spaces: [], activities: [], start: now.startOfDay, end: now.addingTimeInterval(86400))
        try check(facts.first?.events.first?.contains("不能认定") == true, "historical snapshots are marked as uncertain")
        try repo.permanentlyDeleteTask(id: task.id)
        try check(try repo.loadWorkActivities().isEmpty, "permanent task deletion removes its report activity")
        let host = NSHostingView(rootView: SummarySettingsView().environmentObject(ThemeManager.shared).frame(width: 540).padding(20).background(SeqraTheme.panelBackground))
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 580, height: 480), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        try await Task.sleep(for: .milliseconds(150)); host.layoutSubtreeIfNeeded()
        if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/tmp/seqra-summary-settings.png"))
        }
        window.close()
        let previewStart = Date(timeIntervalSince1970: 4_000_000_000 + Double(Int.random(in: 1...1_000_000)))
        let previewEnd = previewStart.addingTimeInterval(86400)
        let cache = "seqra.summary.draft.\(Int(previewStart.timeIntervalSince1970)).\(Int(previewEnd.timeIntervalSince1970))"
        let historyDomain = "seqra-summary-history-tests-" + UUID().uuidString
        let historyDefaults = UserDefaults(suiteName: historyDomain)!
        defer { historyDefaults.removePersistentDomain(forName: historyDomain) }
        historyDefaults.set(try JSONEncoder().encode(SavedSummary(text: item.plainText, facts: [fact], summary: item)), forKey: cache)
        let archive = SummaryHistory(defaults: historyDefaults)
        try check(archive.entries.count == 1, "legacy draft migrated")
        try check(SummaryHistory(defaults: historyDefaults).entries.count == 1, "migration is idempotent")
        let originalID = archive.entries[0].id
        let second = SummaryHistoryEntry(period: "另一期", start: previewStart.addingTimeInterval(86400), end: previewEnd.addingTimeInterval(86400), source: "本地", concise: false, saved: SavedSummary(text: "另一份总结", facts: [], summary: nil))
        archive.add(second)
        archive.edit(second.id, text: "另一份总结已编辑")
        try check(archive.entries.first { $0.id == originalID }?.saved.text == item.plainText, "editing a version preserves other history")
        try check(SummaryHistory(defaults: historyDefaults).entries.count == 2, "history survives reopen")
        let panelStore = PlannerStore(repository: repo)
        let reportHost = NSHostingView(rootView: WorkSummaryPanel(period: "本周工作总结（界面测试）", start: previewStart, end: previewEnd, history: archive)
            .environmentObject(panelStore).environmentObject(ThemeManager.shared).padding(24).background(SeqraTheme.panelBackground))
        let reportWindow = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 760, height: 540), styleMask: [.titled], backing: .buffered, defer: false)
        reportWindow.isReleasedWhenClosed = false; reportWindow.contentView = reportHost; reportWindow.orderFront(nil)
        try await Task.sleep(for: .milliseconds(150)); reportHost.layoutSubtreeIfNeeded()
        if let bitmap = reportHost.bitmapImageRepForCachingDisplay(in: reportHost.bounds) {
            reportHost.cacheDisplay(in: reportHost.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/tmp/seqra-summary-report.png"))
        }
        func textEditor(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView { return text }
            return view.subviews.lazy.compactMap { textEditor($0) }.first
        }
        if let editor = textEditor(reportHost) {
            NSApp.activate(ignoringOtherApps: true); reportWindow.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(200))
            reportWindow.makeFirstResponder(editor)
            editor.selectAll(nil); editor.insertText("修改后的总结", replacementRange: editor.selectedRange())
            try await Task.sleep(for: .milliseconds(150))
            print("CORE_WINDOW_STATE active=\(NSApp.isActive) keyIsReport=\(NSApp.keyWindow === reportWindow) firstResponderIsEditor=\(reportWindow.firstResponder === editor) canUndo=\(editor.undoManager?.canUndo ?? false)")
            panelStore.undoFromInterface()
            try await Task.sleep(for: .milliseconds(150))
            try check(editor.string == item.plainText, "summary text edits use native text undo")
            try check(archive.entries.first { $0.id == originalID }?.saved.text == item.plainText, "undo autosaves selected history")
            panelStore.redoFromInterface()
            try await Task.sleep(for: .milliseconds(100))
            try check(editor.string == "修改后的总结", "summary text redo")
            editor.selectAll(nil)
            editor.insertText(Array(repeating: "这是用于验证完整展开的长工作总结，每一段都应可见。", count: 80).joined(separator: "\n"), replacementRange: editor.selectedRange())
            try await Task.sleep(for: .milliseconds(150))
            reportHost.layoutSubtreeIfNeeded()
            try check(editor.frame.height > 1000, "long summary expands beyond viewport")
            try check(editor.enclosingScrollView == nil, "summary has no nested scroll view")
        } else { throw NSError(domain: "Summary editor missing", code: 1) }
        reportWindow.close()
    }

    static func verifyInlineNoteUI() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-note-ui-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try SQLitePlannerRepository(database: SQLiteDatabase(databaseURL: root.appendingPathComponent("test.sqlite")))
        let domain = "seqra-note-ui-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = PlannerStore(repository: repo, writeFailureReporter: { _ in }, statusPreferences: defaults)
        let task = PlannerTask(id: UUID(), title: "备注交互", owner: "我", start: Date(), end: Date(), order: 0,
            priority: .medium, status: .todo, noteColor: .paper,
            note: Array(repeating: "中英文混排 Seqra 2026 — 长行自动换行，检查字距和行距。\n第二行与空行\n\n", count: 8).joined(), deletedAt: nil)
        try check(store.addTask(task), "note UI fixture created")
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 360, height: 320),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        func editor(in view: NSView) -> NSTextView? {
            if let text = view as? NSTextView { return text }
            return view.subviews.lazy.compactMap { editor(in: $0) }.first
        }
        func mount() async throws -> NSHostingView<some View> {
            let host = NSHostingView(rootView: ScrollView {
                InlineTaskNote(taskID: task.id).padding(16)
            }.seqraPlainScroll().environmentObject(store).environmentObject(ThemeManager.shared).background(SeqraTheme.panelBackground))
            window.contentView = host
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(180))
            host.layoutSubtreeIfNeeded()
            // The production app installs this through SeqraWindowConfigurator.
            SeqraScrollAppearance.apply(to: window)
            return host
        }
        var host = try await mount()
        try check(editor(in: host)?.isEditable == false, "note defaults to read-only preview")
        let preview = editor(in: host)!
        func glyphPositions(_ view: NSTextView) -> [CGPoint] {
            guard let layout = view.layoutManager, let container = view.textContainer else { return [] }
            layout.ensureLayout(for: container)
            return (0..<layout.numberOfGlyphs).map { index in
                let line = layout.lineFragmentRect(forGlyphAt: index, effectiveRange: nil)
                let glyph = layout.location(forGlyphAt: index)
                return CGPoint(x: line.minX + glyph.x, y: line.minY + glyph.y)
            }
        }
        let noteScroll = preview.enclosingScrollView
        noteScroll?.contentView.scroll(to: NSPoint(x: 0, y: 80))
        // Measure only after the fixture's layout and programmatic scrolling settle.
        // Keep the post-edit equality assertions: a real editing shift must still fail.
        var previousFrame: CGRect?
        var previousFont: NSFont?
        var stableSamples = 0
        for _ in 0..<125 {
            host.layoutSubtreeIfNeeded()
            if let layout = preview.layoutManager, let container = preview.textContainer {
                layout.ensureLayout(for: container)
            }
            if preview.frame == previousFrame && preview.font == previousFont {
                stableSamples += 1
            } else {
                stableSamples = 0
            }
            previousFrame = preview.frame
            previousFont = preview.font
            if stableSamples >= 3 { break }
            try await Task.sleep(for: .milliseconds(16))
        }
        try check(stableSamples >= 3, "note preview layout settles before measuring editing")
        try check(noteScroll?.scrollerStyle == .overlay, "note fixture uses production overlay scroll style")
        let originalFrame = preview.frame
        let originalFont = preview.font
        let originalGlyphs = glyphPositions(preview)
        try check(originalGlyphs.count > 100, "note metrics cover multiline Chinese and Latin wrapped text")
        let originalScroll = noteScroll?.contentView.bounds.origin
        let doubleClick = NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 2, pressure: 1)!
        preview.mouseDown(with: doubleClick)
        try await Task.sleep(for: .milliseconds(150))
        try check(editor(in: host) === preview && preview.isEditable, "double click activates same note surface")
        try check(preview.frame == originalFrame && preview.font == originalFont, "editing preserves note frame and font (before=\(originalFrame), after=\(preview.frame), sameFont=\(preview.font == originalFont))")
        try check(glyphPositions(preview) == originalGlyphs, "editing preserves every glyph position and line baseline")
        try check(noteScroll?.contentView.bounds.origin == originalScroll, "editing preserves the note reading scroll position")
        preview.cancelOperation(nil)
        try await Task.sleep(for: .milliseconds(80))

        store.noteDrafts[task.id] = "待恢复草稿"
        host = try await mount()
        guard let text = editor(in: host) else { throw NSError(domain: "Missing inline note editor", code: 1) }
        try check(text.string == "待恢复草稿", "retained note draft reopens in text editor")
        window.makeFirstResponder(text)
        text.selectAll(nil); text.insertText("第一行\n第二行", replacementRange: text.selectedRange())
        try await Task.sleep(for: .milliseconds(80))
        try check(store.noteDrafts[task.id] == "第一行\n第二行", "multiline editor updates draft without saving")
        store.undoFromInterface()
        try await Task.sleep(for: .milliseconds(80))
        try check(store.noteDrafts[task.id] == "待恢复草稿", "interface undo edits active note draft")
        store.redoFromInterface()
        try await Task.sleep(for: .milliseconds(80))
        try check(store.noteDrafts[task.id] == "第一行\n第二行", "interface redo restores active note draft")

        if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/private/tmp/seqra-note-editing.png"))
        }
        // Leaving the selected task commits via the view's disappearance lifecycle.
        window.contentView = NSView()
        try await Task.sleep(for: .milliseconds(150))
        try check(store.tasks.first?.note == "第一行\n第二行" && store.noteDrafts[task.id] == nil,
            "leaving note editor saves multiline draft")
        try check(store.tasks.first?.status == .planning, "inline note save starts planning")
        store.noteDrafts[task.id] = "应取消的修改"
        host = try await mount()
        guard let cancelEditor = editor(in: host) else { throw NSError(domain: "Missing cancel editor", code: 1) }
        window.makeFirstResponder(cancelEditor)
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
        window.sendEvent(escape)
        try await Task.sleep(for: .milliseconds(120))
        try check(store.noteDrafts[task.id] == nil && store.tasks.first?.note == "第一行\n第二行", "Escape cancels draft and preserves saved note")
        store.noteDrafts[task.id] = "快捷键保存"
        host = try await mount()
        let saveKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        _ = editor(in: host)?.performKeyEquivalent(with: saveKey)
        try await Task.sleep(for: .milliseconds(120))
        try check(store.noteDrafts[task.id] == nil && store.tasks.first?.note == "快捷键保存", "Command Return saves inline note")
    }

    static func verifyProgressAutomation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-progress-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "seqra-progress-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: suite) }
        let db = SQLiteDatabase(databaseURL: root.appendingPathComponent("test.sqlite"))
        let repo = try SQLitePlannerRepository(database: db)
        let store = PlannerStore(repository: repo, writeFailureReporter: { _ in }, statusPreferences: defaults)
        let parent = PlannerTask(id: UUID(), title: "自动联动", owner: "我", start: Date(), end: Date(), order: 0,
            priority: .medium, status: .todo, noteColor: .paper, note: "创建时的说明", deletedAt: nil)
        func live(_ id: UUID) -> PlannerTask { store.tasks.first { $0.id == id }! }
        try check(store.addTask(parent) && live(parent.id).status == .todo, "creation note does not start task")
        var metadata = live(parent.id); metadata.owner = "测试"; metadata.end = Date().addingTimeInterval(86400)
        try check(store.updateTask(metadata) && live(parent.id).status == .todo, "metadata edit does not start task")
        try check(store.updateNote(taskID: parent.id, note: "开始梳理") && live(parent.id).status == .planning, "note edit starts planning")
        store.undoLastOperation()
        try check(live(parent.id).status == .todo && live(parent.id).note == parent.note, "note and automatic status undo together")
        var child = parent; child.id = UUID(); child.parentTaskID = parent.id; child.note = ""; child.title = "子任务"
        try check(store.addTask(child) && live(parent.id).status == .planning, "adding child starts planning")
        store.startStep(live(child.id))
        try check(live(parent.id).status == .active && live(child.id).startedAt != nil, "starting child advances parent and records time")
        store.undoLastOperation()
        try check(live(parent.id).status == .planning && live(child.id).status == .todo, "child and parent undo atomically")
        store.completeStep(live(child.id))
        try check(live(parent.id).status == .active && store.stepProgress(for: live(parent.id)).completed == 1, "all children complete still requires parent confirmation")
        store.reopenStep(live(child.id))
        try check(live(parent.id).status == .active, "reopening child does not regress parent")
        store.setTaskStatus(taskID: parent.id, status: .todo)
        store.startStep(live(child.id))
        try check(live(parent.id).status == .todo && !store.followsProgress(parent.id), "manual override blocks automation")
        let reloaded = PlannerStore(repository: repo, writeFailureReporter: { _ in }, statusPreferences: defaults)
        try check(!reloaded.followsProgress(parent.id), "manual override survives store reload")
        store.setFollowsProgress(true, taskID: parent.id)
        try check(live(parent.id).status == .active, "resume follows existing progress")
        store.setTaskStatus(taskID: parent.id, status: .done)
        store.setFollowsProgress(true, taskID: parent.id)
        store.reopenStep(live(child.id))
        try check(store.updateNote(taskID: parent.id, note: "补充说明") && live(parent.id).status == .done, "completed parent stays complete")
        var second = parent; second.id = UUID(); second.note = ""
        try check(store.addTask(second), "second task created")
        var step = child; step.id = UUID(); step.parentTaskID = second.id
        try check(store.addTask(step), "second child created")
        try db.execute("CREATE TRIGGER fail_parent BEFORE UPDATE ON tasks WHEN NEW.id = '\(second.id.uuidString)' BEGIN SELECT RAISE(ABORT, 'parent failure'); END;")
        store.completeStep(live(step.id))
        try check(live(step.id).status == .todo && live(second.id).status == .planning, "parent write failure preserves both in-memory states")
        try check(try repo.loadTasks().first { $0.id == step.id }?.status == .todo, "parent write failure rolls child back in SQLite")
        try check(!store.updateNote(taskID: second.id, note: "草稿"), "note failure returns false for draft retention")
        try db.execute("DROP TRIGGER fail_parent;")
        var latest = live(second.id); latest.title = "最新标题"; latest.priority = .high
        try check(store.updateTask(latest), "concurrent metadata saved")
        try check(store.updateNote(taskID: second.id, note: "草稿") && live(second.id).title == "最新标题" && live(second.id).priority == .high,
            "note-only save preserves latest metadata")
        store.setTaskStatus(taskID: second.id, status: .todo)
        store.undoLastOperation()
        try check(store.followsProgress(second.id), "undo manual status restores automation preference")
    }


    static func verifyContextActions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-context-actions-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try SQLitePlannerRepository(database: SQLiteDatabase(databaseURL: root.appendingPathComponent("test.sqlite")))
        let store = PlannerStore(repository: repo)
        let state = AppState()
        let cal = Calendar.planner
        let anchor = cal.date(from: DateComponents(year: 2026, month: 9, day: 12))!
        state.cycleMode = .month; state.cycleAnchorDate = anchor; state.todayDate = anchor
        let prior = cal.date(byAdding: .day, value: -20, to: anchor)!
        let parent = PlannerTask(id: UUID(), title: "微光系列拍摄与交付", owner: "我", start: prior, end: anchor, order: 0,
            priority: .high, status: .active, noteColor: .paper, note: "等待最终交付确认", deletedAt: nil)
        try check(store.addTask(parent), "context fixture parent")
        var child = parent; child.id = UUID(); child.parentTaskID = parent.id; child.title = "完成前期拍摄"; child.status = .done
        try check(store.addTask(child), "context fixture completed child")
        let ready = store.tasks.first { $0.id == parent.id }!
        try check(TaskReviewFilter.ready.includes(ready, store: store, today: anchor), "ready filter requires all child tasks complete")
        var todo = parent; todo.id = UUID(); todo.title = "安排新品内容策划"; todo.status = .todo; todo.start = anchor
        try check(store.addTask(todo), "context fixture todo")
        try check(TaskReviewFilter.planning.includes(todo, store: store, today: anchor), "planning filter includes unstarted task")
        var stale = parent; stale.id = UUID(); stale.updatedAt = prior
        try check(TaskReviewFilter.stale.includes(stale, store: store, today: anchor), "stale filter includes 14 day inactivity")
        stale.updatedAt = anchor
        try check(!TaskReviewFilter.stale.includes(stale, store: store, today: anchor), "recent activity excluded from stale filter")
        state.cycleReviewFilter = .carryover
        try check(state.cycleTasks(store: store).map(\.id) == [parent.id], "carryover filter uses selected period start")
        state.cycleReviewFilter = .deadline(anchor)
        try check(state.cycleTasks(store: store).count == 2, "deadline filter matches exact date and excludes child tasks")
        state.cycleStatusFilter = .done
        try check(state.cycleTasks(store: store).isEmpty, "sidebar date filtering respects cycle status")
        state.cycleStatusFilter = .all
        state.goToNextCycle()
        try check(state.cycleReviewFilter == .all, "period navigation clears stale day filter")
        state.cycleAnchorDate = anchor
        state.taskReviewFilter = .ready; state.selectTask(ready); state.clearTaskSelection()
        try check(state.taskReviewFilter == .ready, "closing task detail preserves review filter")
        let historyDomain = "seqra-context-history-" + UUID().uuidString
        let historyDefaults = UserDefaults(suiteName: historyDomain)!
        defer { historyDefaults.removePersistentDomain(forName: historyDomain) }
        let archive = SummaryHistory(defaults: historyDefaults)
        let entry = SummaryHistoryEntry(period: "本月工作总结（2026年9月）", start: state.currentCycleInterval.start,
            end: cal.date(byAdding: .day, value: 1, to: state.currentCycleInterval.end)!, source: "本地", concise: false,
            saved: SavedSummary(text: "完成微光系列前期拍摄，进入交付确认。\n\n持续推进新品内容策划。", facts: [], summary: nil))
        archive.add(entry)
        var toggleDurations: [Double] = []
        for _ in 0..<20 {
            for done in [false, true] {
                let current = store.tasks.first { $0.id == child.id }!
                let started = Date.timeIntervalSinceReferenceDate
                if done { store.completeStep(current) } else { store.reopenStep(current) }
                toggleDurations.append(Date.timeIntervalSinceReferenceDate - started)
            }
        }
        try check(store.tasks.first { $0.id == child.id }?.status == .done, "repeated step toggles preserve final state")
        try check(try repo.loadTasks().first { $0.id == child.id }?.status == .done, "repeated step toggles persist final state")
        store.undoLastOperation()
        try check(store.tasks.first { $0.id == child.id }?.status == .todo, "step toggle undo")
        store.redoLastOperation()
        try check(store.tasks.first { $0.id == child.id }?.status == .done, "step toggle redo")
        print(String(format: "STEP_TOGGLE_SAVE_MS mean=%.2f max=%.2f count=%d", toggleDurations.reduce(0, +) / Double(toggleDurations.count) * 1000, (toggleDurations.max() ?? 0) * 1000, toggleDurations.count))
        func compactNote(in view: NSView) -> InlineNoteTextView? {
            if let note = view as? InlineNoteTextView { return note }
            return view.subviews.lazy.compactMap { compactNote(in: $0) }.first
        }
        func compactScrollCount(in view: NSView) -> Int {
            (view is NSScrollView ? 1 : 0) + view.subviews.reduce(0) { $0 + compactScrollCount(in: $1) }
        }
        for route in [SeqraRoute.today, .cycle, .task, .data] {
            state.route = route
            let host = NSHostingView(rootView: ContextPanelView(selectedTask: ready)
                .environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
            try await Task.sleep(for: .milliseconds(150)); host.layoutSubtreeIfNeeded()
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/tmp/seqra-compact-context-" + route.rawValue + ".png"))
            }
            try check(host.bounds.width == 720, "compact task detail fits production card width: " + route.rawValue)
            try check(compactNote(in: host)?.string == ready.note, "compact task detail renders persisted note: " + route.rawValue)
            try check(compactScrollCount(in: host) >= 2, "compact task detail keeps separate step/note scrolling: " + route.rawValue)
            try check(state.route == route, "compact task detail preserves route: " + route.rawValue)
            window.close()
        }
        state.openSummary(entry)
        try check(state.route == .data && state.cycleMode == .month && state.requestedSummaryID == entry.id,
            "opening saved history navigates to matching period and version")
        let reportHost = NSHostingView(rootView: DataPage(summaryHistory: archive)
            .environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let reportWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        reportWindow.isReleasedWhenClosed = false; reportWindow.contentView = reportHost; reportWindow.orderFront(nil)
        try await Task.sleep(for: .milliseconds(350)); reportHost.layoutSubtreeIfNeeded()
        func reportEditor(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView { return text }
            return view.subviews.lazy.compactMap { reportEditor($0) }.first
        }
        try check(reportEditor(reportHost)?.string == entry.saved.text, "data page loads selected history without generating")
        try check(state.requestedSummaryID == nil, "history selection consumed after opening")
        reportWindow.close()
    }

    static func verifyPairingPresentation() async throws {
        let fraction = PairingPresentation.expirationDate("2026-09-28T04:40:34.342Z")
        let whole = PairingPresentation.expirationDate("2026-09-28T04:40:34Z")
        try check(fraction != nil && whole != nil, "pairing expiry accepts both server ISO formats")
        try check(PairingPresentation.expirationDate("invalid") == nil, "invalid expiry is not displayed as a raw timestamp")
        let state = AppState()
        let presentation = PairingPresentation(image: NSImage(size: NSSize(width: 200, height: 200)), expiresAt: whole)
        try check(presentation.remainingSeconds(at: whole!.addingTimeInterval(-90)) == 90, "pairing countdown uses server expiration")
        try check(presentation.remainingSeconds(at: whole!.addingTimeInterval(1)) == 0, "expired QR cannot remain scannable")
        let host = NSHostingView(rootView: HStack { Text("Sidebar").frame(width: 200); Text("Settings").frame(maxWidth: .infinity) }
            .modifier(GlassPairingPresentation()).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1248, height: 760),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        defer { window.close() }
        func card(in view: NSView) -> NSView? {
            if view.identifier?.rawValue == "seqra-pairing-card" { return view }
            return view.subviews.lazy.compactMap { card(in: $0) }.first
        }
        state.pairingPresentation = presentation
        for width in [1040.0, 1248.0, 1600.0] {
            window.setContentSize(NSSize(width: width, height: 620))
            try await Task.sleep(for: .milliseconds(300))
            guard let panel = card(in: host) else { throw NSError(domain: "Pairing panel missing", code: 1) }
            let frame = panel.convert(panel.bounds, to: host)
            try check(abs(frame.width - 500) < 1 && abs(frame.height - 530) < 1, "pairing matches design size at width \(width)")
            try check(abs(frame.midX - host.bounds.midX) < 1 && abs(frame.midY - host.bounds.midY) < 1, "pairing centers over entire window at width \(width)")
        }
        state.pairingPresentation = nil
        try await Task.sleep(for: .milliseconds(300))
        try check(card(in: host) == nil, "pairing dismiss removes overlay")
    }

    static func verifyVerticalStepTargets() throws {
        let ids = (0..<4).map { _ in UUID() }
        // Variable-height rows: do not infer ordering from a fixed 30-point height.
        let frames = Dictionary(uniqueKeysWithValues: zip(ids, [
            CGRect(x: 0, y: 0, width: 280, height: 30),
            CGRect(x: 0, y: 38, width: 280, height: 46),
            CGRect(x: 0, y: 92, width: 280, height: 30),
            CGRect(x: 0, y: 130, width: 280, height: 30)]))
        try check(StepVerticalDrag.destination(.init(id: ids[0], translation: 0), frames: frames) == nil,
            "horizontal-only step drag does not reorder")
        try check(StepVerticalDrag.destination(.init(id: ids[0], translation: 100), frames: frames) == .init(stepID: ids[2], placement: .after),
            "downward step drag crosses variable-height row centers")
        try check(StepVerticalDrag.destination(.init(id: ids[3], translation: -100), frames: frames) == .init(stepID: ids[1], placement: .before),
            "upward step drag inserts before target")
        try check(StepVerticalDrag.destination(.init(id: ids[0], translation: 900), frames: frames) == .init(stepID: ids[3], placement: .after),
            "step drag beyond bottom stays within its parent")
        try check(StepVerticalDrag.destination(.init(id: ids[0], translation: -900), frames: frames) == nil,
            "drag above first step leaves ordering unchanged")
    }

    static func verifyBranchColorPreferences() throws {
        let first = UUID(), second = UUID()
        let suiteName = "seqra-color-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var data = BranchColorPreferences.setting(.sage, for: first, in: "{}")
        data = BranchColorPreferences.setting(.rose, for: second, in: data)
        defaults.set(data, forKey: BranchColorPreferences.key)
        let reloaded = UserDefaults(suiteName: suiteName)!.string(forKey: BranchColorPreferences.key)!
        try check(BranchColorPreferences.selection(for: first, in: reloaded) == .sage, "branch color persists by stable identity")
        try check(BranchColorPreferences.selection(for: second, in: reloaded) == .rose, "branch colors remain independent")
        let reset = BranchColorPreferences.setting(nil, for: first, in: reloaded)
        try check(BranchColorPreferences.selection(for: first, in: reset) == nil, "branch color resets to automatic")
        try check(BranchColorPreferences.selection(for: second, in: reset) == .rose, "reset preserves other branch colors")
        try check(BranchColorPreferences.selection(for: first, in: "invalid") == nil, "damaged color preferences fall back safely")
    }

    static func verifyContextPanel(store: PlannerStore, task: PlannerTask) async throws {
        let state = AppState()
        let host = NSHostingView(rootView: AppShell(
            sidebar: { Text("Sidebar") },
            workspace: {
                ScrollView { VStack { ForEach(0..<50) { Text("Background row \($0)").frame(height: 36) } }.frame(maxWidth: .infinity) }
                    .seqraPlainScroll()
                    .background(WorkspacePresenceProbe())
            }
        ).modifier(GlassTaskPresentation()).modifier(GlassPairingPresentation())
            .environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1248, height: 760),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.close() }
        func probe(in view: NSView, id: String) -> NSView? {
            if view.identifier?.rawValue == id { return view }
            return view.subviews.lazy.compactMap { probe(in: $0, id: id) }.first
        }
        try await Task.sleep(for: .milliseconds(200))
        guard let workspaceProbe = probe(in: host, id: "seqra-test-workspace") else {
            throw NSError(domain: "Workspace layout probe missing", code: 1)
        }
        try check(abs(workspaceProbe.frame.width - (host.bounds.width - SeqraTheme.sidebarWidth - 0.5)) < 1,
            "workspace fills remaining width without a right context sidebar")
        func scroll(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { scroll(in: $0) }.first
        }
        func noteEditor(in view: NSView) -> InlineNoteTextView? {
            if let note = view as? InlineNoteTextView { return note }
            return view.subviews.lazy.compactMap { noteEditor(in: $0) }.first
        }
        guard let backgroundScroll = scroll(in: host) else { throw NSError(domain: "Background scroll missing", code: 1) }
        backgroundScroll.contentView.scroll(to: NSPoint(x: 0, y: 120))
        backgroundScroll.reflectScrolledClipView(backgroundScroll.contentView)
        SeqraScrollAppearance.apply(to: window)
        let backgroundBounds = backgroundScroll.contentView.bounds
        var sawIntermediateAngle = false
        state.selectTask(task)
        for _ in 0..<8 {
            try await Task.sleep(for: .milliseconds(60))
            if let angle = probe(in: host, id: "seqra-flip-back-angle")?.accessibilityValue() as? Double {
                sawIntermediateAngle = sawIntermediateAngle || (angle > 1 && angle < 179)
            }
            try check(backgroundScroll.contentView.bounds == backgroundBounds,
                "card flip leaves background scroll bounds unchanged")
            try check((backgroundScroll.verticalScroller as? SeqraLightScroller)?.isActivityVisible == false,
                "card flip does not reveal background scrollbar")
        }
        try check(sawIntermediateAngle, "task flip interpolates under the pairing presentation wrapper")
        for width in [1040.0, 1248.0, 1600.0, 1040.0] {
            window.setContentSize(NSSize(width: width, height: 620))
            try await Task.sleep(for: .milliseconds(600))
            host.layoutSubtreeIfNeeded()
            guard let card = probe(in: host, id: "seqra-task-detail-card") else {
                throw NSError(domain: "Centered detail missing at width \(width)", code: 1)
            }
            let frame = card.convert(card.bounds, to: host)
            try check(abs(frame.width - 720) < 1 && abs(frame.height - 400) < 1,
                "detail keeps 720 by 400 size at window width \(width)")
            try check(abs(frame.midX - host.bounds.midX) < 1 && abs(frame.midY - host.bounds.midY) < 1,
                "detail stays centered in entire window at width \(width)")
            guard let note = noteEditor(in: host), let clip = note.enclosingScrollView?.contentView else {
                throw NSError(domain: "Detail note column missing", code: 1)
            }
            let noteFrame = note.convert(note.bounds, to: clip)
            try check(noteFrame.minX >= clip.bounds.minX - 0.5 && noteFrame.maxX <= clip.bounds.maxX + 0.5,
                "detail note stays inside its reading column at width \(width)")
        }
        window.setContentSize(NSSize(width: 1248, height: 800))
        try await Task.sleep(for: .milliseconds(150))
        let detailProbe = probe(in: host, id: "seqra-task-detail-card")!
        let detailFrame = detailProbe.convert(detailProbe.bounds, to: host)
        state.requestEditTask(task)
        try await Task.sleep(for: .milliseconds(100))
        let midFrame = detailProbe.convert(detailProbe.bounds, to: host)
        if !SeqraMotion.isReduced {
            try check(midFrame.height > 400 && midFrame.height < 680, "detail expands continuously into the editor")
        }
        try await Task.sleep(for: .milliseconds(300))
        let editorProbe = probe(in: host, id: "seqra-task-detail-card")!
        let editorFrame = editorProbe.convert(editorProbe.bounds, to: host)
        try check(detailProbe === editorProbe && window.sheets.isEmpty, "editing reuses detail container without a sheet")
        try check(editorFrame.width == detailFrame.width && abs(editorFrame.height - 680) < 1,
            "editor expands vertically at the same width")
        try check(abs(editorFrame.midY - detailFrame.midY) < 1 && abs(editorFrame.midX - detailFrame.midX) < 1,
            "editor expands equally above and below detail center")
        window.setContentSize(NSSize(width: 1040, height: 620))
        try await Task.sleep(for: .milliseconds(200))
        try check(abs(editorProbe.frame.height - 572) < 1, "editor fits short windows with scrollable fields")
        state.editingTask = nil
        try await Task.sleep(for: .milliseconds(350))
        try check(abs(detailProbe.frame.height - 400) < 1 && state.selectedTask?.id == task.id,
            "leaving editor returns to the selected detail")
        state.clearTaskSelection()
        try await Task.sleep(for: .milliseconds(400))
        try check(probe(in: host, id: "seqra-task-detail-card") == nil, "closing detail removes the overlay")
        store.noteDrafts[task.id] = "保留中的备注草稿"
        state.selectTask(task)
        try await Task.sleep(for: .milliseconds(500))
        // Simulate the published result of an external deletion. This checks
        // presentation teardown independently of the backup suite's database.
        if let index = store.tasks.firstIndex(where: { $0.id == task.id }) {
            store.tasks[index].deletedAt = Date()
        }
        try await Task.sleep(for: .milliseconds(450))
        try check(probe(in: host, id: "seqra-task-detail-card") == nil,
            "deleting an open task closes detail even when it has a note draft")
    }

}
private struct WorkspacePresenceProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(); view.identifier = NSUserInterfaceItemIdentifier("seqra-test-workspace"); return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
final class SummaryMockProtocol: URLProtocol {
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var body = Data()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { }
}
#endif
