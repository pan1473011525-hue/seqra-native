import Foundation
import XCTest

@MainActor
final class TodayRegularOrderTests: XCTestCase {
    func testManualOrderSurvivesReloadAndOtherDatesKeepTheirOwnOrder() async throws {
        try withStore { store, repository, daily, defaults, day in
            let tasks = try fixture(day: day)
            try repository.saveTasks(tasks)
            store.tasks = tasks
            let ids = tasks.map(\.id)
            let tomorrow = try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: 1, to: day))
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: tasks).map(\.id), ids)
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: [ids[2], ids[0], ids[1]], visibleIDs: ids))
            XCTAssertEqual(store.regularTodayOrderRevision, 1)
            XCTAssertEqual(store.regularTodayTasks(date: tomorrow, tasks: tasks).map(\.id), ids)
            XCTAssertTrue(store.saveRegularTodayOrder(date: tomorrow, orderedIDs: [ids[1], ids[2], ids[0]], visibleIDs: ids))

            let restarted = PlannerStore(repository: repository, dailyBoardRepository: daily,
                                         writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            XCTAssertEqual(restarted.regularTodayTasks(date: day, tasks: tasks).map(\.id), [ids[2], ids[0], ids[1]])
            XCTAssertEqual(restarted.regularTodayTasks(date: tomorrow, tasks: tasks).map(\.id), [ids[1], ids[2], ids[0]])
            let revision = store.regularTodayOrderRevision
            XCTAssertTrue(store.saveRegularTodayOrder(date: tomorrow, orderedIDs: [ids[1], ids[2], ids[0]], visibleIDs: ids))
            XCTAssertEqual(store.regularTodayOrderRevision, revision, "A no-op save must not publish another reorder")
        }
    }

    func testReorderingVisibleSubsetPreservesHiddenCompletedAndFocusPositions() async throws {
        try withStore { store, repository, daily, _, day in
            var tasks = try fixture(day: day, count: 5)
            tasks[1].status = .done
            try repository.saveTasks(tasks)
            store.tasks = tasks
            let ids = tasks.map(\.id)
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: ids, visibleIDs: ids))
            try daily.addTaskToDailyBoard(taskId: ids[3].uuidString, date: day)
            store.loadTodayFocus(date: day)
            let beforePlacements = try daily.fetchDailyPlacements(date: day)
            let beforeMutations = DailyFocusMutationQueue.load()
            let activeIDs = [ids[0], ids[2], ids[4]]
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(activeIDs.reversed()), visibleIDs: activeIDs))
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: tasks).map(\.id), [ids[4], ids[1], ids[2], ids[3], ids[0]])
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: [tasks[1]]).map(\.id), [ids[1]])
            XCTAssertEqual(store.todayFocusTaskIDs, [ids[3]])
            XCTAssertEqual(try daily.fetchDailyPlacements(date: day), beforePlacements)
            XCTAssertEqual(DailyFocusMutationQueue.load(), beforeMutations)

            try daily.removeTaskFromDailyBoard(taskId: ids[3].uuidString, date: day)
            store.loadTodayFocus(date: day)
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: tasks).map(\.id), [ids[4], ids[1], ids[2], ids[3], ids[0]],
                           "Removing focus restores the ordinary task's retained position")
        }
    }

    func testSavingOrdinaryOrderLeavesTaskRowsOtherPageOrderAndSyncQueueUnchanged() async throws {
        try withStore { store, repository, daily, _, day in
            let tasks = try fixture(day: day, count: 4)
            try repository.saveTasks(tasks)
            store.tasks = tasks
            let ids = tasks.map(\.id)
            try daily.addTaskToDailyBoard(taskId: ids[3].uuidString, date: day)
            store.loadTodayFocus(date: day)
            let rows = try repository.loadTasks()
            let tasksBefore = store.tasks
            let canvasRevision = store.canvasTaskLayoutRevision
            let placements = try daily.fetchDailyPlacements(date: day)
            let queued = DailyFocusMutationQueue.load()
            let token = try repository.changeToken()
            let ordinaryIDs = Array(ids.prefix(3))
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(ordinaryIDs.reversed()), visibleIDs: ordinaryIDs))
            XCTAssertEqual(try repository.loadTasks(), rows, "Order, timestamps and pending sync state must remain unchanged")
            XCTAssertEqual(store.tasks, tasksBefore)
            XCTAssertEqual(store.canvasTaskLayoutRevision, canvasRevision)
            XCTAssertEqual(try repository.changeToken(), token, "No task or daily placement write may occur")
            XCTAssertEqual(try daily.fetchDailyPlacements(date: day), placements)
            XCTAssertEqual(DailyFocusMutationQueue.load(), queued)
        }
    }

    func testNewTasksAppendByDefaultPriorityAndRemovedTasksDoNotLeakIntoProjection() async throws {
        try withStore { store, repository, _, _, day in
            let tasks = try fixture(day: day)
            try repository.saveTasks(tasks)
            store.tasks = tasks
            let ids = tasks.map(\.id)
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(ids.reversed()), visibleIDs: ids))
            var additions = try fixture(day: day, count: 3)
            additions[0].priority = .low
            additions[1].priority = .high
            additions[2].priority = .medium
            store.tasks += additions
            let projected = store.regularTodayTasks(date: day, tasks: store.tasks)
            XCTAssertEqual(projected.map(\.id), Array(ids.reversed()) + [additions[1].id, additions[2].id, additions[0].id])

            store.tasks.removeAll { $0.id == ids[1] }
            let visible = store.tasks.map(\.id)
            XCTAssertFalse(store.regularTodayTasks(date: day, tasks: store.tasks).contains { $0.id == ids[1] })
            XCTAssertFalse(store.saveRegularTodayOrder(date: day, orderedIDs: [ids[1]], visibleIDs: [ids[1]]))
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(visible.reversed()), visibleIDs: visible))
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: store.tasks).map(\.id), Array(visible.reversed()))
        }
    }

    func testMalformedRequestsAndNonOrdinaryIdentitiesCannotChangePreferences() async throws {
        try withStore { store, repository, daily, defaults, day in
            var tasks = try fixture(day: day, count: 7)
            tasks[3].deletedAt = Date()
            tasks[4].parentTaskID = tasks[0].id
            tasks[5].start = try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: 3, to: day))
            tasks[5].end = tasks[5].start
            try repository.saveTasks(tasks)
            store.tasks = tasks
            try daily.addTaskToDailyBoard(taskId: tasks[6].id.uuidString, date: day)
            // Deliberately leave the cache on another day: validation must use
            // the requested day's actual placements rather than cached focus.
            store.loadTodayFocus(date: try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: 1, to: day)))
            let ids = Array(tasks.prefix(3).map(\.id))
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(ids.reversed()), visibleIDs: ids))
            let saved = defaults.data(forKey: "seqra.today.regularTaskOrder.v1")
            let revision = store.regularTodayOrderRevision
            let invalidRequests: [([UUID], [UUID])] = [
                ([], []),
                ([ids[0], ids[0]], [ids[0], ids[1]]),
                ([ids[0], ids[1]], [ids[0], ids[0]]),
                ([ids[0]], [ids[0], ids[1]]),
                ([UUID()], [ids[0]]),
            ] + tasks.suffix(4).map { ([$0.id], [$0.id]) }
            for (ordered, visible) in invalidRequests {
                XCTAssertFalse(store.saveRegularTodayOrder(date: day, orderedIDs: ordered, visibleIDs: visible))
                XCTAssertEqual(defaults.data(forKey: "seqra.today.regularTaskOrder.v1"), saved)
                XCTAssertEqual(store.regularTodayOrderRevision, revision)
            }
            let unknown = UUID()
            XCTAssertFalse(store.saveRegularTodayOrder(date: day, orderedIDs: [unknown], visibleIDs: [unknown]))
            XCTAssertEqual(defaults.data(forKey: "seqra.today.regularTaskOrder.v1"), saved)
        }
    }

    func testIndependentPreferenceSuitesCannotShareOrdinaryOrder() async throws {
        try withStore { store, repository, daily, _, day in
            let tasks = try fixture(day: day)
            try repository.saveTasks(tasks)
            store.tasks = tasks
            let ids = tasks.map(\.id)
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(ids.reversed()), visibleIDs: ids))
            let suite = "seqra-today-order-independent-" + UUID().uuidString
            let isolatedDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { isolatedDefaults.removePersistentDomain(forName: suite) }
            let isolated = PlannerStore(repository: repository, dailyBoardRepository: daily,
                                        writeFailureReporter: { XCTFail($0) }, statusPreferences: isolatedDefaults)
            XCTAssertEqual(isolated.regularTodayTasks(date: day, tasks: tasks).map(\.id), ids)
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: tasks).map(\.id), Array(ids.reversed()))
        }
    }

    func testDefaultPriorityOrderPreservesInputAndCorruptPreferenceBytesAreNotRewrittenByReading() async throws {
        try withStore { _, repository, daily, defaults, day in
            let corrupt = Data("not JSON".utf8)
            defaults.set(corrupt, forKey: "seqra.today.regularTaskOrder.v1")
            let store = PlannerStore(repository: repository, dailyBoardRepository: daily,
                                     writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            var tasks = try fixture(day: day, count: 5)
            tasks[0].priority = .low
            tasks[1].priority = .high
            tasks[2].priority = .medium
            tasks[3].priority = .medium
            tasks[3].order = tasks[2].order
            tasks[3].createdAt = tasks[2].createdAt
            tasks[4].priority = .high
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: tasks).map(\.id),
                           [tasks[1].id, tasks[4].id, tasks[2].id, tasks[3].id, tasks[0].id])
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: Array(tasks.reversed())).map(\.id),
                           [tasks[4].id, tasks[1].id, tasks[3].id, tasks[2].id, tasks[0].id],
                           "Equal priorities must retain the supplied execution-task order")
            XCTAssertEqual(defaults.data(forKey: "seqra.today.regularTaskOrder.v1"), corrupt)
            XCTAssertEqual(store.regularTodayOrderRevision, 0)
        }
    }

    func testSavingSubsetKeepsExistingOrderOfUntouchedEqualPriorityTasks() async throws {
        try withStore { store, repository, _, _, day in
            let tasks = try fixture(day: day, count: 5)
            try repository.saveTasks(tasks)
            // Input deliberately differs from order/createdAt/UUID sorting,
            // reproducing the original executionTasks projection contract.
            let input = [tasks[4], tasks[2], tasks[0], tasks[3], tasks[1]]
            store.tasks = input
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: input).map(\.id), input.map(\.id))
            let visibleIDs = [tasks[2].id, tasks[3].id]
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: Array(visibleIDs.reversed()), visibleIDs: visibleIDs))
            XCTAssertEqual(store.regularTodayTasks(date: day, tasks: input).map(\.id),
                           [tasks[4].id, tasks[3].id, tasks[0].id, tasks[2].id, tasks[1].id],
                           "Saving one subset must not sort other equal-priority slots by task metadata")
        }
    }

    private func fixture(day: Date, count: Int = 3) throws -> [PlannerTask] {
        try (0..<count).map { index in
            var task = try TestWorkspace.task(title: "Ordinary \(index)")
            task.start = day
            task.end = try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: 1, to: day))
            task.order = Double((index + 1) * 10)
            task.createdAt = day
            task.updatedAt = day
            return task
        }
    }

    private func withStore(_ body: (PlannerStore, SQLitePlannerRepository, SQLiteDailyBoardRepository, UserDefaults, Date) throws -> Void) throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let suite = "seqra-today-order-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let queueKey = "seqra.dailyFocus.mutations"
        let originalQueue = UserDefaults.standard.data(forKey: queueKey)
        defer {
            if let originalQueue { UserDefaults.standard.set(originalQueue, forKey: queueKey) }
            else { UserDefaults.standard.removeObject(forKey: queueKey) }
        }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let daily = try SQLiteDailyBoardRepository(database: workspace.database)
        let store = PlannerStore(repository: repository, dailyBoardRepository: daily,
                                 writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        try body(store, repository, daily, defaults, TestWorkspace.date(2026, 10, 16))
    }
}
