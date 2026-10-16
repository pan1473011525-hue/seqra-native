import Foundation
import XCTest

@MainActor
final class CrossPageFocusTests: XCTestCase {
    func testFocusDropPlacementUsesActualCardWidthAndIgnoresVerticalPosition() async {
        for width in [CGFloat(240), 416, 680] {
            for y in [CGFloat(0), 54, 108, 215] {
                XCTAssertEqual(FocusDropTarget.placement(at: CGPoint(x: width / 2 - 1, y: y), cardWidth: width), .before)
                XCTAssertEqual(FocusDropTarget.placement(at: CGPoint(x: width / 2, y: y), cardWidth: width), .after)
                XCTAssertEqual(FocusDropTarget.placement(at: CGPoint(x: width - 1, y: y), cardWidth: width), .after)
            }
        }
    }

    func testFocusDropDestinationFollowsGridReadingOrderAcrossRowsAndEdges() async {
        // Two columns: [A B] [C D] [E]. Positions describe the final order,
        // including the incomplete last row, after removing the dragged card.
        let ids = (0..<5).map { _ in UUID() }
        let a = ids[0], b = ids[1], c = ids[2], d = ids[3], e = ids[4]
        XCTAssertEqual(FocusDropTarget(taskID: a, placement: .before).destinationIndex(in: ids, dragging: e), 0)
        XCTAssertEqual(FocusDropTarget(taskID: e, placement: .after).destinationIndex(in: ids, dragging: a), 4)
        XCTAssertEqual(FocusDropTarget(taskID: b, placement: .after).destinationIndex(in: ids, dragging: d), 2)
        XCTAssertEqual(FocusDropTarget(taskID: c, placement: .before).destinationIndex(in: ids, dragging: e), 2)
        XCTAssertEqual(FocusDropTarget(taskID: c, placement: .after).destinationIndex(in: ids, dragging: a), 2)
        // Either side of an adjacent card can describe the unchanged position.
        XCTAssertEqual(FocusDropTarget(taskID: c, placement: .before).destinationIndex(in: ids, dragging: b), 1)
        XCTAssertEqual(FocusDropTarget(taskID: b, placement: .after).destinationIndex(in: ids, dragging: c), 2)
        XCTAssertNil(FocusDropTarget(taskID: a, placement: .after).destinationIndex(in: ids, dragging: a))
        XCTAssertNil(FocusDropTarget(taskID: a, placement: .before).destinationIndex(in: ids, dragging: UUID()))
        XCTAssertNil(FocusDropTarget(taskID: UUID(), placement: .after).destinationIndex(in: ids, dragging: a))
    }

    func testFocusDragSessionRestartAndCancellationClearSourceAndTarget() async {
        let session = FocusDragSession()
        defer { session.end() }
        let first = UUID(), second = UUID()
        session.begin(taskID: first)
        session.target = FocusDropTarget(taskID: second, placement: .after)
        XCTAssertEqual(session.taskID, first)
        XCTAssertNotNil(session.target)

        session.begin(taskID: second)
        XCTAssertEqual(session.taskID, second)
        XCTAssertNil(session.target, "A new drag must not retain the previous drop indicator")
        session.target = FocusDropTarget(taskID: first, placement: .before)
        session.end()
        XCTAssertNil(session.taskID, "Cancellation must restore the source card appearance")
        XCTAssertNil(session.target, "Cancellation must remove the insertion indicator")
        session.end()
        XCTAssertNil(session.taskID)
        XCTAssertNil(session.target)
    }

    func testFocusDragProviderKeepsSessionAliveUntilItIsReleased() async throws {
        let session = FocusDragSession()
        defer { session.end() }
        let taskID = UUID()
        let target = FocusDropTarget(taskID: UUID(), placement: .after)
        var provider: NSItemProvider? = autoreleasepool { session.itemProvider(for: taskID) }
        weak var observedProvider = provider
        session.target = target

        // Outlive the former 100 ms mouse-button poll. An active provider is
        // authoritative even when no physical mouse button is held by XCTest.
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertNotNil(provider)
        XCTAssertEqual(session.taskID, taskID)
        XCTAssertEqual(session.target, target)

        provider = nil
        XCTAssertNil(observedProvider, "The test must actually release the drag provider")
        await drainMainQueue()
        XCTAssertNil(session.taskID, "Releasing the provider must restore the source card")
        XCTAssertNil(session.target, "Releasing the provider must clear the insertion indicator")
    }

    func testReleasedOldProviderCannotCancelNewDragOfTheSameTask() async {
        let session = FocusDragSession()
        defer { session.end() }
        let taskID = UUID()
        var oldProvider: NSItemProvider? = autoreleasepool { session.itemProvider(for: taskID) }
        weak var observedOldProvider = oldProvider
        session.target = FocusDropTarget(taskID: UUID(), placement: .before)

        // Reusing the task ID ensures protection depends on the session token,
        // not merely on checking which task the old provider represents.
        var currentProvider: NSItemProvider? = autoreleasepool { session.itemProvider(for: taskID) }
        weak var observedCurrentProvider = currentProvider
        XCTAssertNil(session.target)
        let currentTarget = FocusDropTarget(taskID: UUID(), placement: .after)
        session.target = currentTarget
        oldProvider = nil
        XCTAssertNil(observedOldProvider)
        await drainMainQueue()
        XCTAssertNotNil(currentProvider)
        XCTAssertEqual(session.taskID, taskID, "Late release of an old provider must not cancel a newer drag")
        XCTAssertEqual(session.target, currentTarget)

        currentProvider = nil
        XCTAssertNil(observedCurrentProvider)
        await drainMainQueue()
        XCTAssertNil(session.taskID)
        XCTAssertNil(session.target)
    }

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

    private func drainMainQueue() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}
