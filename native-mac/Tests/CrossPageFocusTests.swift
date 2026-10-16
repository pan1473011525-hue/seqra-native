import Foundation
import XCTest

@MainActor
final class CrossPageFocusTests: XCTestCase {
    func testFocusReorderPersistsOnlyViewedDateAndPreservesTaskOrder() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations")
        defer { UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations") }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let daily = try SQLiteDailyBoardRepository(database: workspace.database)
        let tasks = try (0..<5).map { index -> PlannerTask in
            var task = try TestWorkspace.task(title: "Focus \(index)")
            task.order = Double((index + 1) * 17)
            return task
        }
        try repository.saveTasks(tasks)
        let ids = tasks.map(\.id)
        let viewedDate = try TestWorkspace.date(2026, 10, 15)
        let otherDate = try TestWorkspace.date(2026, 10, 16)
        for id in ids { try daily.addTaskToDailyBoard(taskId: id.uuidString, date: viewedDate) }
        for id in ids.reversed() { try daily.addTaskToDailyBoard(taskId: id.uuidString, date: otherDate) }
        let otherPlacements = try daily.fetchDailyPlacements(date: otherDate)
        let originalTaskOrder = Dictionary(uniqueKeysWithValues: try repository.loadTasks().map { ($0.id, $0.order) })
        UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations")
        let suite = "seqra-focus-reorder-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, dailyBoardRepository: daily,
                                 writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        store.loadTodayFocus(date: viewedDate)

        store.reorderTodayFocus(date: viewedDate, dragging: ids[1], target: ids[2], placingAfterTarget: false)
        store.reorderTodayFocus(date: viewedDate, dragging: ids[2], target: ids[1], placingAfterTarget: true)
        XCTAssertEqual(store.todayFocusTaskIDs, ids)
        XCTAssertTrue(DailyFocusMutationQueue.load().isEmpty, "Adjacent no-op drops must not queue a reorder")

        store.reorderTodayFocus(date: viewedDate, dragging: ids[0], target: ids[4], placingAfterTarget: true)
        let atEnd = [ids[1], ids[2], ids[3], ids[4], ids[0]]
        XCTAssertEqual(store.todayFocusTaskIDs, atEnd)
        XCTAssertEqual(try daily.fetchDailyPlacements(date: viewedDate).map(\.taskId), atEnd.map(\.uuidString))

        store.reorderTodayFocus(date: viewedDate, dragging: ids[4], target: ids[1], placingAfterTarget: false)
        let atStart = [ids[4], ids[1], ids[2], ids[3], ids[0]]
        XCTAssertEqual(store.todayFocusTaskIDs, atStart)
        XCTAssertEqual(try daily.fetchDailyPlacements(date: viewedDate).map(\.taskId), atStart.map(\.uuidString))
        XCTAssertEqual(try daily.fetchDailyPlacements(date: otherDate), otherPlacements)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: try repository.loadTasks().map { ($0.id, $0.order) }), originalTaskOrder)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: store.tasks.map { ($0.id, $0.order) }), originalTaskOrder)

        store.loadTodayFocus(date: otherDate)
        XCTAssertEqual(store.todayFocusTaskIDs, Array(ids.reversed()))
        store.loadTodayFocus(date: viewedDate)
        XCTAssertEqual(store.todayFocusTaskIDs, atStart, "The accepted order must survive reloading the date")
        let mutations = DailyFocusMutationQueue.load()
        XCTAssertEqual(mutations.count, 1)
        XCTAssertEqual(mutations.first?.operation, .reorder)
        XCTAssertEqual(mutations.first?.date, DateFormatter.plannerDay.string(from: viewedDate))
    }

    func testPageActionUsesViewedDateEvenWhenFocusCacheBelongsToToday() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations")
        defer { UserDefaults.standard.removeObject(forKey: "seqra.dailyFocus.mutations") }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let daily = try SQLiteDailyBoardRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try repository.saveTask(task)
        let today = Date().startOfDay
        let yesterday = try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: -1, to: today))
        try daily.addTaskToDailyBoard(taskId: task.id.uuidString, date: today)
        let suite = "seqra-focus-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, dailyBoardRepository: daily,
                                 writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        let state = AppState()
        state.todayDate = yesterday
        for route: SeqraRoute in [.task, .cycle, .space] {
            state.navigate(to: route)
            // Reproduce a stale cache from real today before the shared page action.
            store.loadTodayFocus(date: today)
            XCTAssertEqual(store.todayFocusTaskIDs, [task.id])
            state.toggleFocusOnViewedDate(taskID: task.id, store: store)
            XCTAssertEqual(state.todayDate, yesterday)
            XCTAssertEqual(store.focusDate, yesterday)
            XCTAssertEqual(store.todayFocusTaskIDs, [task.id])
            XCTAssertEqual(try daily.fetchDailyPlacements(date: yesterday).map(\.taskId), [task.id.uuidString])
            XCTAssertEqual(try daily.fetchDailyPlacements(date: today).map(\.taskId), [task.id.uuidString])
            state.toggleFocusOnViewedDate(taskID: task.id, store: store)
            XCTAssertEqual(store.focusDate, yesterday)
            XCTAssertTrue(store.todayFocusTaskIDs.isEmpty)
            XCTAssertTrue(try daily.fetchDailyPlacements(date: yesterday).isEmpty)
            XCTAssertEqual(try daily.fetchDailyPlacements(date: today).map(\.taskId), [task.id.uuidString])
        }
    }

}
