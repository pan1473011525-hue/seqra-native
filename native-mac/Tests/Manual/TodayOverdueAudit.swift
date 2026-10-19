// Compiled only into the disposable app created by verify-mac-today-overdue.sh.
// The observer reads TodayPage's actual projections; it does not reimplement them.
import AppKit
import SwiftUI
import CryptoKit

struct TodayOverdueAuditProjection: Equatable, Codable {
    let day: Date
    let focus: [UUID]
    let upcoming: [UUID]
    let overdue: [UUID]
    let completed: [UUID]
}

@MainActor
private final class TodayOverdueAuditWeakView {
    weak var value: NSView?
    init(_ value: NSView) { self.value = value }
}

@MainActor
struct TodayOverdueAuditSourceProbe: NSViewRepresentable {
    let id: UUID
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        TodayOverdueAudit.sources[id] = TodayOverdueAuditWeakView(view)
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        TodayOverdueAudit.sources[id] = TodayOverdueAuditWeakView(view)
    }
}

@MainActor
struct TodayOverdueAuditProjectionProbe: View {
    let projection: TodayOverdueAuditProjection
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onAppear { TodayOverdueAudit.projection = projection }
            .onChange(of: projection) { _, value in TodayOverdueAudit.projection = value }
    }
}

@MainActor
enum TodayOverdueAudit {
    static let toggleNotification = Notification.Name("SeqraIsolatedTodayOverdueToggle")
    static let expandNotification = Notification.Name("SeqraIsolatedTodayOverdueExpand")
    static var projection: TodayOverdueAuditProjection?
    static var failures: [String] = []
    static var assertions: [String] = []
    static var output: URL!
    fileprivate static var sources: [UUID: TodayOverdueAuditWeakView] = [:]
    static let ordinaryFocus = id(1)
    static let upcoming = id(2)
    static let firstOverdue = id(3)
    static let secondOverdue = id(4)
    static let firstCompleted = id(5)
    static let secondCompleted = id(6)
    static let secondUpcoming = id(7)

    struct Evidence: Codable {
        let name: String
        let projection: TodayOverdueAuditProjection
        let taskTitles: [String: String]
        let taskStatuses: [String: String]
        let originalDeadlines: [String: Date]
        let placements: [UUID]
        let focusFramesInWindow: [String: CGRect]
        let contentSize: CGSize
        let screenshotSHA256: String
    }
    struct Report: Codable {
        let mode: String
        let bundleID: String
        let dataPath: String
        let day: Date
        let assertions: [String]
        let failures: [String]
        let method: String
    }
    static func id(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", number))!
    }
    static func check(_ condition: Bool, _ label: String) throws {
        if condition { assertions.append(label); print("PASS_TODAY_OVERDUE " + label); fflush(stdout) }
        else { failures.append(label); throw NSError(domain: label, code: 1) }
    }
    static func waitFor(_ label: String, _ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        try check(false, "Timed out: " + label)
    }
    static func settle() async throws { try await Task.sleep(for: .milliseconds(500)) }
    static func task(_ id: UUID, in store: PlannerStore) throws -> PlannerTask {
        guard let value = store.tasks.first(where: { $0.id == id }) else {
            throw NSError(domain: "Missing fixture task " + id.uuidString, code: 1)
        }
        return value
    }
    static func frame(_ id: UUID, host: NSView) -> CGRect? {
        guard let view = sources[id]?.value, view.window === host.window, view.isDescendant(of: host),
              view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        return view.convert(view.bounds, to: host)
    }
    static func requireGroups(focus: [UUID], upcoming: [UUID], overdue: [UUID], completed: [UUID], label: String) async throws {
        try await waitFor(label) {
            guard let value = projection else { return false }
            return value.focus == focus && value.upcoming == upcoming && value.overdue == overdue && Set(value.completed) == Set(completed)
        }
        guard let value = projection else { throw NSError(domain: "Today projection missing", code: 1) }
        try check(value.focus == focus && value.upcoming == upcoming && value.overdue == overdue && Set(value.completed) == Set(completed), label)
        let flat = value.focus + value.upcoming + value.overdue + value.completed
        try check(Set(flat).count == flat.count, label + " has no duplicate task across visible groups")
    }
    static func snapshot(_ name: String, host: NSView, store: PlannerStore) async throws {
        try await settle()
        host.layoutSubtreeIfNeeded()
        guard let value = projection, let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw NSError(domain: "Cannot capture native Today renderer", code: 1)
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let image = bitmap.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Cannot encode native Today screenshot", code: 1)
        }
        try image.write(to: output.appendingPathComponent(name + ".png"), options: .atomic)
        let hash = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        let evidence = Evidence(name: name, projection: value,
            taskTitles: Dictionary(uniqueKeysWithValues: store.tasks.map { ($0.id.uuidString, $0.title) }),
            taskStatuses: Dictionary(uniqueKeysWithValues: store.tasks.map { ($0.id.uuidString, $0.status.rawValue) }),
            originalDeadlines: Dictionary(uniqueKeysWithValues: store.tasks.map { ($0.id.uuidString, $0.end) }),
            placements: store.todayFocusTaskIDs,
            focusFramesInWindow: Dictionary(uniqueKeysWithValues: value.focus.compactMap { id in
                frame(id, host: host).map { (id.uuidString, $0) }
            }), contentSize: host.bounds.size, screenshotSHA256: hash)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(evidence).write(to: output.appendingPathComponent(name + ".json"), options: .atomic)
        print("TODAY_OVERDUE_RENDER " + name + " sha256=" + hash)
    }
    static func toggle(_ id: UUID, store: PlannerStore) async throws {
        let before = try task(id, in: store).status
        // The temporary observer dispatches to TodayPage.toggleCompletion, the
        // same callback used by both the production row and focus checkbox.
        NotificationCenter.default.post(name: toggleNotification, object: nil, userInfo: ["id": id])
        try await waitFor("production completion callback") { store.tasks.first(where: { $0.id == id })?.status != before }
    }
    static func fixture(day: Date) -> [PlannerTask] {
        func shifted(_ days: Int) -> Date { Calendar.planner.date(byAdding: .day, value: days, to: day)! }
        return [
            PlannerTask(id: ordinaryFocus, title: "完成新一轮界面设计", owner: "我", start: shifted(-3), end: shifted(1), order: 10,
                priority: .medium, status: .active, noteColor: .paper, note: "完成主要页面与交互状态", deletedAt: nil),
            PlannerTask(id: upcoming, title: "整理下周素材", owner: "我", start: day, end: shifted(1), order: 20,
                priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil),
            PlannerTask(id: firstOverdue, title: "确认项目交付清单", owner: "我", start: shifted(-4), end: shifted(-2), order: 30,
                priority: .high, status: .todo, noteColor: .paper, note: "核对交付文件与验收项目", deletedAt: nil),
            PlannerTask(id: secondOverdue, title: "确认沟通提纲", owner: "我", start: shifted(-3), end: shifted(-1), order: 40,
                priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil),
            PlannerTask(id: firstCompleted, title: "整理参考资料", owner: "我", start: day, end: day, order: 50,
                priority: .medium, status: .done, noteColor: .paper, note: "", deletedAt: nil),
            PlannerTask(id: secondCompleted, title: "归档本周文件", owner: "我", start: day, end: day, order: 60,
                priority: .medium, status: .done, noteColor: .paper, note: "", deletedAt: nil)
        ]
    }
    static func exercise(store: PlannerStore, state: AppState, host: NSView, window: NSWindow, day: Date) async throws {
        let ordinaryDone = [firstCompleted, secondCompleted]
        let deadlines = Dictionary(uniqueKeysWithValues: store.tasks.map { ($0.id, $0.end) })
        let taskOrders = Dictionary(uniqueKeysWithValues: store.tasks.map { ($0.id, $0.order) })
        try await requireGroups(focus: [ordinaryFocus], upcoming: [upcoming], overdue: [firstOverdue, secondOverdue], completed: ordinaryDone, label: "two overdue rows are visible on Today")
        try await snapshot("01-overdue", host: host, store: store)
        let baselineFocusFrame = frame(ordinaryFocus, host: host)
        try check(baselineFocusFrame.map { abs($0.height - 216) <= 1 } == true, "ordinary focus retains production 216pt card height")

        state.toggleFocusOnViewedDate(taskID: firstOverdue, store: store)
        try await requireGroups(focus: [ordinaryFocus, firstOverdue], upcoming: [upcoming], overdue: [secondOverdue], completed: ordinaryDone, label: "overdue focus appears once and is removed from overdue list")
        try await snapshot("02-focused", host: host, store: store)
        store.reorderTodayFocus(date: day, dragging: firstOverdue, target: ordinaryFocus, placingAfterTarget: false)
        try await requireGroups(focus: [firstOverdue, ordinaryFocus], upcoming: [upcoming], overdue: [secondOverdue], completed: ordinaryDone, label: "focus order can be changed without changing groups")
        store.reorderTodayFocus(date: day, dragging: firstOverdue, target: ordinaryFocus, placingAfterTarget: true)
        state.toggleFocusOnViewedDate(taskID: firstOverdue, store: store)
        try await requireGroups(focus: [ordinaryFocus], upcoming: [upcoming], overdue: [firstOverdue, secondOverdue], completed: ordinaryDone, label: "cancel focus returns unfinished task to overdue")
        try await snapshot("03-cancel-focus", host: host, store: store)

        state.toggleFocusOnViewedDate(taskID: firstOverdue, store: store)
        try await toggle(firstOverdue, store: store)
        let focusedDone = ordinaryDone + [firstOverdue]
        try await requireGroups(focus: [ordinaryFocus], upcoming: [upcoming], overdue: [secondOverdue], completed: focusedDone, label: "overdue focus completed today moves to Completed")
        try check(store.todayFocusTaskIDs == [ordinaryFocus, firstOverdue], "completion preserves original daily focus placement")
        NotificationCenter.default.post(name: expandNotification, object: nil, userInfo: ["expanded": true])
        window.setContentSize(NSSize(width: 1248, height: 880))
        try await snapshot("04-focused-completed", host: host, store: store)

        try await toggle(secondOverdue, store: store)
        let allDone = focusedDone + [secondOverdue]
        try await requireGroups(focus: [ordinaryFocus], upcoming: [upcoming], overdue: [], completed: allDone, label: "direct overdue completion also enters today's Completed")
        try await snapshot("05-direct-completed", host: host, store: store)
        try check(frame(ordinaryFocus, host: host)?.origin == baselineFocusFrame?.origin,
            "no-overdue state preserves ordinary focus position")
        try check(store.tasks.allSatisfy { deadlines[$0.id] == $0.end }, "completion and focus keep every original deadline")
        try check(store.tasks.allSatisfy { taskOrders[$0.id] == $0.order }, "focus ordering leaves task order unchanged")

        // Completing a currently scheduled focus task keeps its historical UI
        // behavior; this narrow feature must not move every completed focus task.
        try await toggle(ordinaryFocus, store: store)
        try await requireGroups(focus: [ordinaryFocus], upcoming: [upcoming], overdue: [], completed: allDone, label: "ordinary focus completion retains existing focus behavior")
        try await toggle(ordinaryFocus, store: store)
        try await toggle(firstOverdue, store: store)
        try await requireGroups(focus: [ordinaryFocus, firstOverdue], upcoming: [upcoming], overdue: [], completed: ordinaryDone + [secondOverdue], label: "reopening a completed overdue focus restores its focus card")
        try await toggle(firstOverdue, store: store)
        try await requireGroups(focus: [ordinaryFocus], upcoming: [upcoming], overdue: [], completed: allDone, label: "re-completion returns overdue focus to Completed")

        var second = PlannerTask(id: secondUpcoming, title: "普通排序回归任务", owner: "我", start: day, end: day, order: 70,
            priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil)
        second.createdAt = day; second.updatedAt = day
        try check(store.addTask(second), "second ordinary task saved for ordering regression")
        try check(store.saveRegularTodayOrder(date: day, orderedIDs: [secondUpcoming, upcoming], visibleIDs: [upcoming, secondUpcoming]), "ordinary Today order persists")
        try await requireGroups(focus: [ordinaryFocus], upcoming: [secondUpcoming, upcoming], overdue: [], completed: allDone, label: "ordinary Today manual order remains in effect")
        try await snapshot("06-ordinary-order", host: host, store: store)
    }
    static func longFocusScroll(day: Date, dataPath: String) async throws {
        let database = SQLiteDatabase(databaseURL: URL(fileURLWithPath: dataPath).appendingPathComponent("long-focus.sqlite"))
        let repository = try SQLitePlannerRepository(database: database)
        let daily = try SQLiteDailyBoardRepository(database: database)
        let store = PlannerStore(repository: repository, dailyBoardRepository: daily,
            writeFailureReporter: { failures.append("long-focus write failure: " + $0) })
        store.loadTodayFocus(date: day)
        var focusIDs: [UUID] = []
        for index in 0..<10 {
            let uuid = id(100 + index)
            let task = PlannerTask(id: uuid, title: "普通重点 \(index + 1)", owner: "我", start: day, end: day, order: Double(index),
                priority: .medium, status: .todo, noteColor: .paper, note: "用于屏外滚动边界验收", deletedAt: nil)
            try check(store.addTask(task), "long focus fixture saved")
            store.toggleFocus(taskID: uuid, date: day); focusIDs.append(uuid)
        }
        let target = id(200)
        let overdue = PlannerTask(id: target, title: "屏外逾期重点定位目标", owner: "我",
            start: Calendar.planner.date(byAdding: .day, value: -4, to: day)!,
            end: Calendar.planner.date(byAdding: .day, value: -2, to: day)!, order: 200,
            priority: .high, status: .todo, noteColor: .paper, note: "页头已逾期提醒应滚动到此卡片", deletedAt: nil)
        try check(store.addTask(overdue), "offscreen overdue focus fixture saved")
        store.toggleFocus(taskID: target, date: day); focusIDs.append(target)
        let state = AppState(); state.todayDate = day
        let host = NSHostingView(rootView: ContentView().environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 80, width: 1248, height: 760),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        window.title = "Seqra isolated offscreen overdue focus audit"
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await settle()
        try await requireGroups(focus: focusIDs, upcoming: [], overdue: [], completed: [], label: "all overdue tasks can exist only in focus")
        let initial = frame(target, host: host)
        try check(initial == nil || !initial!.intersects(host.bounds), "overdue target starts outside the viewport")
        try await snapshot("08-long-focus-before", host: host, store: store)
        // Same request emitted by the header summary button. Actual pointer
        // targeting remains a separate CUA check against the packaged app.
        state.todayOverdueScrollRequest &+= 1
        try await waitFor("header request scrolls to offscreen overdue focus") {
            guard let rect = frame(target, host: host) else { return false }
            return rect.intersection(host.bounds).height >= 180
        }
        try check(frame(target, host: host).map { $0.intersection(host.bounds).height >= 180 } == true,
            "header scroll request reveals offscreen overdue focus card")
        try await snapshot("09-long-focus-after", host: host, store: store)
    }
    static func run() async throws {
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID.hasPrefix("com.seqra.audit.overdue."),
              let dataPath = ProcessInfo.processInfo.environment["SEQRA_DATA_DIR"], dataPath.hasPrefix("/tmp/seqra-today-overdue."),
              let outputPath = ProcessInfo.processInfo.environment["SEQRA_OVERDUE_OUTPUT"], outputPath.hasPrefix("/tmp/seqra-today-overdue."),
              let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"], home.hasPrefix("/tmp/seqra-today-overdue.") else {
            throw NSError(domain: "Today overdue audit refused nonisolated paths or bundle ID", code: 1)
        }
        output = URL(fileURLWithPath: outputPath)
        let mode = ProcessInfo.processInfo.arguments.contains("--seqra-overdue-mode=restart") ? "restart" : "exercise"
        let day = Date().startOfDay
        let dayFile = output.appendingPathComponent("fixture-day.txt")
        if mode == "exercise" { try String(day.timeIntervalSince1970).write(to: dayFile, atomically: true, encoding: .utf8) }
        else { try check(Double(try String(contentsOf: dayFile, encoding: .utf8)) == day.timeIntervalSince1970, "restart stayed on fixture calendar day") }
        UserDefaults.standard.set(false, forKey: AppSettings.Keys.automaticDailyBackup)
        UserDefaults.standard.set(true, forKey: AppSettings.Keys.reduceMotion)
        ThemeManager.shared.applyTheme(.ricePaper)
        let database = SQLiteDatabase(databaseURL: URL(fileURLWithPath: dataPath).appendingPathComponent("today-overdue.sqlite"))
        let repository = try SQLitePlannerRepository(database: database)
        let daily = try SQLiteDailyBoardRepository(database: database)
        let store = PlannerStore(repository: repository, dailyBoardRepository: daily,
            writeFailureReporter: { failures.append("write failure: " + $0) })
        if mode == "exercise" {
            try check(store.tasks.isEmpty, "fresh isolated fixture database")
            for value in fixture(day: day) { try check(store.addTask(value), "fixture task saved: " + value.title) }
            store.loadTodayFocus(date: day)
            store.toggleFocus(taskID: ordinaryFocus, date: day)
        }
        let state = AppState(); state.todayDate = day; state.route = .today
        store.loadTodayFocus(date: day)
        let host = NSHostingView(rootView: ContentView().environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 80, width: 1248, height: 760),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        window.title = "Seqra isolated Today overdue audit"
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        defer { window.close() }
        do {
            try await settle()
            for other in NSApp.windows where other !== window { other.orderOut(nil) }
            if mode == "exercise" {
                try await exercise(store: store, state: state, host: host, window: window, day: day)
                window.orderOut(nil)
                try await longFocusScroll(day: day, dataPath: dataPath)
            }
            else {
                let allDone = [firstCompleted, secondCompleted, firstOverdue, secondOverdue]
                try await requireGroups(focus: [ordinaryFocus], upcoming: [secondUpcoming, upcoming], overdue: [], completed: allDone, label: "process restart restores completed overdue and ordinary manual order")
                try check(store.todayFocusTaskIDs == [ordinaryFocus, firstOverdue], "process restart preserves daily placements")
                NotificationCenter.default.post(name: expandNotification, object: nil, userInfo: ["expanded": true])
                window.setContentSize(NSSize(width: 1248, height: 880))
                try await snapshot("07-process-restart", host: host, store: store)
            }
            try check(failures.isEmpty, "fixture has no storage write failures")
        } catch {
            if !failures.contains(error.localizedDescription) { failures.append(error.localizedDescription) }
            try? await snapshot(mode + "-failure", host: host, store: store)
        }
        let report = Report(mode: mode, bundleID: bundleID, dataPath: dataPath, day: day,
            assertions: assertions, failures: failures,
            method: "Production ContentView/TodayPage render and production Store mutations; hidden projection observer and completion callback dispatch exist only in disposable copied source. No OS UI automation or production user data is used. Screenshots require visual review; the observer does not prove mouse targeting.")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(report).write(to: output.appendingPathComponent(mode + "-report.json"), options: .atomic)
        guard failures.isEmpty else { throw NSError(domain: failures.joined(separator: "\n"), code: failures.count) }
    }
}
