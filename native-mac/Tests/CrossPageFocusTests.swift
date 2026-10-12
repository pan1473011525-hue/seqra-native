import Foundation
import XCTest

@MainActor
final class CrossPageFocusTests: XCTestCase {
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
