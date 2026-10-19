import Foundation
import XCTest

@MainActor
final class TodayTaskGroupingTests: XCTestCase {
    func testOverdueUsesViewedDayAndExcludesDeletedChildrenAndFocusDuplicates() async throws {
        let day = try TestWorkspace.date(2026, 10, 19)
        let overdue = task("逾期", end: day.addingTimeInterval(-86400))
        let focus = task("重点逾期", end: day.addingTimeInterval(-2 * 86400))
        let today = task("今天到期", end: day)
        var future = task("未来", end: day.addingTimeInterval(86400))
        future.start = future.end
        var child = overdue; child.id = UUID(); child.parentTaskID = overdue.id
        var deleted = overdue; deleted.id = UUID(); deleted.deletedAt = day
        let groups = TodayTaskGroups(tasks: [overdue, focus, today, future, child, deleted],
                                     focusIDs: [focus.id], date: day.addingTimeInterval(3600), completionEvidence: .init())
        XCTAssertEqual(groups.focus.map(\.id), [focus.id])
        XCTAssertEqual(groups.active.map(\.id), [today.id])
        XCTAssertEqual(groups.overdue.map(\.id), [overdue.id])
        XCTAssertEqual(groups.overdueCount, 2)
        XCTAssertEqual(Set(groups.allOverdue.map(\.id)), [overdue.id, focus.id])
        XCTAssertEqual(TodayTaskGroups.overdueText(for: overdue, on: day), "已逾期 1 天")
        XCTAssertNil(TodayTaskGroups.overdueText(for: overdue, on: overdue.end))
        XCTAssertTrue(groups.completed.isEmpty)
    }

    func testOnlyOverdueCompletedOnViewedDayLeavesFocusAndOrdinaryDoneBehaviorStays() async throws {
        let day = try TestWorkspace.date(2026, 10, 19)
        var overdue = task("逾期后完成", end: day.addingTimeInterval(-86400)); overdue.status = .done
        overdue.updatedAt = day.addingTimeInterval(15 * 3600)
        var ordinary = task("普通重点完成", end: day); ordinary.status = .done; ordinary.updatedAt = overdue.updatedAt
        var ordinaryRow = ordinary; ordinaryRow.id = UUID()
        let evidence = TodayCompletionEvidence(activities: [event(overdue, at: overdue.updatedAt), event(ordinary, at: ordinary.updatedAt)])
        let tasks = [overdue, ordinary, ordinaryRow]
        let groups = TodayTaskGroups(tasks: tasks, focusIDs: [overdue.id, ordinary.id], date: day, completionEvidence: evidence)
        XCTAssertEqual(groups.focus.map(\.id), [ordinary.id])
        XCTAssertEqual(Set(groups.completed.map(\.id)), [overdue.id, ordinaryRow.id])
        XCTAssertEqual(groups.completed.count, 2)
        XCTAssertEqual(groups.overdueCount, 0)
        let tomorrow = TodayTaskGroups(tasks: tasks, focusIDs: [ordinary.id], date: day.addingTimeInterval(86400), completionEvidence: evidence)
        XCTAssertEqual(tomorrow.focus.map(\.id), [ordinary.id], "A later viewed day cannot retroactively make a normal focus completion overdue")
        XCTAssertTrue(tomorrow.completed.isEmpty)
    }

    func testMidnightAndReopenUseLatestCompletionNotNoteOrViewingDate() async throws {
        let day = try TestWorkspace.date(2026, 10, 19)
        var completed = task("跨日再完成", end: day.addingTimeInterval(-86400))
        completed.status = .done
        let first = day.addingTimeInterval(86399)
        let reopened = day.addingTimeInterval(86401)
        let second = day.addingTimeInterval(86402)
        completed.updatedAt = second.addingTimeInterval(86400)
        let evidence = TodayCompletionEvidence(activities: [event(completed, at: first),
            event(completed, at: reopened, before: .done, status: .todo), event(completed, at: second),
            event(completed, at: completed.updatedAt, before: .done, status: .done)])
        XCTAssertEqual(evidence.completedAt(for: completed), second)
        XCTAssertTrue(TodayTaskGroups(tasks: [completed], focusIDs: [], date: day, completionEvidence: evidence).completed.isEmpty)
        XCTAssertEqual(TodayTaskGroups(tasks: [completed], focusIDs: [], date: second, completionEvidence: evidence).completed.map(\.id), [completed.id])
        XCTAssertTrue(TodayTaskGroups(tasks: [completed], focusIDs: [], date: completed.updatedAt, completionEvidence: evidence).completed.isEmpty)
        completed.status = .todo
        XCTAssertNil(evidence.completedAt(for: completed))
    }

    func testImportedCompletionTimestampRejectsOldCycleAndDoesNotUseUpdatedAtFallback() async throws {
        let day = try TestWorkspace.date(2026, 10, 19)
        var imported = task("同步已完成", end: day.addingTimeInterval(-2 * 86400))
        imported.status = .done; imported.completedAt = day; imported.updatedAt = day.addingTimeInterval(86400)
        XCTAssertEqual(TodayCompletionEvidence().completedAt(for: imported), day, "An explicit timestamp supports first-time INSERT imports")
        let reopened = day.addingTimeInterval(10)
        let finishedAgain = day.addingTimeInterval(86400)
        let evidence = TodayCompletionEvidence(activities: [event(imported, at: reopened, before: .done, status: .todo), event(imported, at: finishedAgain)])
        XCTAssertEqual(evidence.completedAt(for: imported), finishedAgain, "A stale completedAt from before reopening must not win")
        imported.completedAt = imported.updatedAt.addingTimeInterval(1)
        XCTAssertNil(TodayCompletionEvidence().completedAt(for: imported))
        imported.completedAt = nil
        XCTAssertNil(TodayCompletionEvidence().completedAt(for: imported), "UpdatedAt alone is never completion evidence")
        XCTAssertTrue(TodayTaskGroups(tasks: [imported], focusIDs: [], date: imported.updatedAt, completionEvidence: .init()).completed.isEmpty)
    }

    func testKnownNewCompletionOverridesStaleTimestampWithoutEarlierReopenHistory() async throws {
        let day = try TestWorkspace.date(2026, 10, 19)
        var task = task("旧端残留字段", end: day.addingTimeInterval(-2 * 86400))
        task.completedAt = day.addingTimeInterval(-86400)
        let before = task
        task.status = .done; task.updatedAt = day
        var evidence = TodayCompletionEvidence(localTransitions: [task.id: TodayLocalStatusTransition(task: task)])
        evidence.recordPersistedTransition(from: before, to: task)
        XCTAssertEqual(evidence.completedAt(for: task), day)
        XCTAssertEqual(TodayTaskGroups(tasks: [task], focusIDs: [], date: day, completionEvidence: evidence).completed.map(\.id), [task.id])
        task.completedAt = day.addingTimeInterval(86400)
        task.updatedAt = day.addingTimeInterval(2 * 86400)
        XCTAssertEqual(evidence.completedAt(for: task), task.completedAt,
                       "A new remote completion timestamp invalidates the old local cycle marker")
    }

    func testCommittedCompletionRemainsVisibleWhenReadingItsActivityFails() async throws {
        try withStore { _, repo, _, defaults, database in
            let day = Date().startOfDay
            var overdue = task("已写入但事件读取失败", end: day.addingTimeInterval(-86400))
            overdue.status = .planning
            try repo.saveTask(overdue)
            var errors: [String] = []
            let store = PlannerStore(repository: repo, writeFailureReporter: { errors.append($0) }, statusPreferences: defaults)
            // A corrupt old event makes decoding fail without breaking the
            // task UPDATE or the trigger INSERT in the committed transaction.
            try database.execute("INSERT INTO work_activity(task_id, occurred_at, kind, title, before_status, status) VALUES ('\(overdue.id.uuidString)', 'invalid-timestamp', '备注更新（非完成证据）', 'fixture', '规划中', '规划中');")
            for _ in 0..<100 { XCTAssertEqual(store.todayTaskGroups(date: day).overdueCount, 1) }
            XCTAssertTrue(store.updateNote(taskID: overdue.id, note: "备注不会变更完成证据"))
            XCTAssertTrue(errors.isEmpty, "Rendering and a non-status edit must use the cached evidence without querying history")
            store.setTaskStatus(taskID: overdue.id, status: .done)
            XCTAssertEqual(try repo.loadTasks().first?.status, .done)
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            XCTAssertTrue(store.todayTaskGroups(date: day).overdue.isEmpty)
            XCTAssertEqual(errors.count, 1)
            XCTAssertFalse(errors[0].contains("未能保存"))
            store.reloadFromDatabase()
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [overdue.id],
                           "Millisecond storage precision must not invalidate the retained confirmed event")
            store.undoLastOperation()
            XCTAssertEqual(store.todayTaskGroups(date: day).overdue.map(\.id), [overdue.id])
            store.redoLastOperation()
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            try database.execute("UPDATE work_activity SET occurred_at = '\(SyncTimestamp.string(from: day.addingTimeInterval(-3600)))' WHERE occurred_at = 'invalid-timestamp';")
            let persistedStatusEvents = try repo.loadWorkActivities().filter { $0.beforeStatus != $0.status }
            XCTAssertEqual(persistedStatusEvents.map(\.status), [TaskStatus.done.rawValue, TaskStatus.planning.rawValue, TaskStatus.done.rawValue],
                           "All three successful transitions must exist in SQLite, not only in the fallback cache")
            let restarted = PlannerStore(repository: repo, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            XCTAssertEqual(restarted.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
        }
    }

    func testSQLiteCompleteReopenUndoRedoRestartAndFocusPlacementPreservation() async throws {
        try withStore { store, repo, daily, defaults, _ in
            let day = Date().startOfDay
            let overdue = task("逾期闭环", end: day.addingTimeInterval(-86400))
            try repo.saveTask(overdue); store.reloadFromDatabase()
            store.toggleFocus(taskID: overdue.id, date: day)
            let placements = try daily.fetchDailyPlacements(date: day)
            XCTAssertEqual(store.todayTaskGroups(date: day).focus.map(\.id), [overdue.id])
            XCTAssertTrue(store.todayTaskGroups(date: day).overdue.isEmpty)
            store.setTaskStatus(taskID: overdue.id, status: .done)
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            XCTAssertTrue(store.todayTaskGroups(date: day).focus.isEmpty)
            XCTAssertEqual(try daily.fetchDailyPlacements(date: day), placements)
            XCTAssertEqual(store.todayFocusTaskIDs, [overdue.id])
            store.undoLastOperation()
            XCTAssertEqual(store.todayTaskGroups(date: day).focus.map(\.id), [overdue.id])
            XCTAssertTrue(store.todayTaskGroups(date: day).completed.isEmpty)
            store.redoLastOperation()
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            let reloaded = PlannerStore(repository: repo, dailyBoardRepository: daily, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            reloaded.loadTodayFocus(date: day)
            XCTAssertEqual(reloaded.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            XCTAssertEqual(reloaded.todayFocusTaskIDs, [overdue.id])
            reloaded.setTaskStatus(taskID: overdue.id, status: .todo)
            XCTAssertEqual(reloaded.todayTaskGroups(date: day).focus.map(\.id), [overdue.id])
            reloaded.toggleFocus(taskID: overdue.id, date: day)
            XCTAssertEqual(reloaded.todayTaskGroups(date: day).overdue.map(\.id), [overdue.id])
            XCTAssertEqual(reloaded.tasks.first { $0.id == overdue.id }?.end, overdue.end)
        }
    }

    func testRealCompletionDateDoesNotFollowNavigationAndEditsDoNotMoveCompletionDay() async throws {
        try withStore { store, repo, _, _, _ in
            let today = Date().startOfDay
            let viewed = today.addingTimeInterval(-86400)
            let overdue = task("查看昨日时完成", end: today.addingTimeInterval(-2 * 86400))
            try repo.saveTask(overdue); store.reloadFromDatabase(); store.loadTodayFocus(date: viewed)
            store.setTaskStatus(taskID: overdue.id, status: .done)
            XCTAssertTrue(store.todayTaskGroups(date: viewed).completed.isEmpty)
            XCTAssertEqual(store.todayTaskGroups(date: today).completed.map(\.id), [overdue.id])
            let before = try repo.loadWorkActivities().filter { $0.beforeStatus != $0.status }.map(\.occurredAt)
            var edited = try XCTUnwrap(store.tasks.first)
            edited.title = "修改标题"; edited.note = "添加备注"; edited.order += 10
            XCTAssertTrue(store.updateTask(edited))
            let after = try repo.loadWorkActivities().filter { $0.beforeStatus != $0.status }.map(\.occurredAt)
            XCTAssertEqual(before, after)
            XCTAssertEqual(store.todayTaskGroups(date: today).completed.map(\.id), [overdue.id])
            XCTAssertTrue(store.todayTaskGroups(date: today.addingTimeInterval(86400)).completed.isEmpty)
        }
    }

    func testPersistedCrossDayRecompletionAndRemoteTimestampAreReflectedAfterReload() async throws {
        try withStore { store, repo, _, _, _ in
            let day = try TestWorkspace.date(2026, 10, 19)
            var overdue = task("数据库跨日", end: day.addingTimeInterval(-86400))
            try repo.saveTask(overdue)
            overdue.status = .done; overdue.updatedAt = day.addingTimeInterval(86399); try repo.saveTask(overdue)
            store.reloadFromDatabase()
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            overdue.status = .todo; overdue.updatedAt = day.addingTimeInterval(86400); try repo.saveTask(overdue)
            overdue.status = .done; overdue.updatedAt = day.addingTimeInterval(86401); try repo.saveTask(overdue)
            store.reloadFromDatabase()
            XCTAssertTrue(store.todayTaskGroups(date: day).completed.isEmpty)
            XCTAssertEqual(store.todayTaskGroups(date: overdue.updatedAt).completed.map(\.id), [overdue.id])
            var remote = task("首次远端导入", end: day.addingTimeInterval(-86400))
            remote.status = .done; remote.completedAt = day; remote.updatedAt = day.addingTimeInterval(2 * 86400); remote.syncStatus = .synced
            store.mergeRemoteTasks([remote])
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [remote.id])
            XCTAssertEqual(store.todayTaskGroups(date: overdue.updatedAt).completed.map(\.id), [overdue.id])
        }
    }

    func testExistingRemoteTaskUsesExplicitCompletionDayAfterMergeAndRestart() async throws {
        try withStore { store, repo, daily, defaults, _ in
            let yesterday = Date().startOfDay.addingTimeInterval(-86400)
            var task = task("远端昨日完成今日改备注", end: yesterday.addingTimeInterval(-86400))
            task.syncStatus = .synced
            try repo.saveTask(task); store.reloadFromDatabase()
            task.status = .done; task.completedAt = yesterday.addingTimeInterval(3600)
            task.updatedAt = Date(); task.version += 1; task.note = "今天只改备注"
            store.mergeRemoteTasks([task])
            XCTAssertEqual(store.todayTaskGroups(date: yesterday).completed.map(\.id), [task.id])
            XCTAssertTrue(store.todayTaskGroups(date: Date()).completed.isEmpty)
            let restarted = PlannerStore(repository: repo, dailyBoardRepository: daily, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            XCTAssertEqual(restarted.todayTaskGroups(date: yesterday).completed.map(\.id), [task.id])
            XCTAssertTrue(restarted.todayTaskGroups(date: Date()).completed.isEmpty)
        }
    }

    func testLocalCompletionOverridesImportedStaleTimestampAcrossRestartAndRemovesMarkerOnDelete() async throws {
        try withStore { store, repo, daily, defaults, _ in
            let today = Date().startOfDay
            var task = task("旧端残留完成日期", end: today.addingTimeInterval(-2 * 86400))
            task.completedAt = today.addingTimeInterval(-86400); task.syncStatus = .synced
            try repo.saveTask(task); store.reloadFromDatabase()
            store.setTaskStatus(taskID: task.id, status: .done)
            XCTAssertEqual(store.todayTaskGroups(date: today).completed.map(\.id), [task.id])
            let restarted = PlannerStore(repository: repo, dailyBoardRepository: daily, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            XCTAssertEqual(restarted.todayTaskGroups(date: today).completed.map(\.id), [task.id])
            XCTAssertTrue(restarted.todayTaskGroups(date: task.completedAt!).completed.isEmpty)
            XCTAssertEqual(try repo.loadTasks().first?.completedAt, task.completedAt, "Local display metadata must not rewrite the shared field")
            restarted.permanentlyDelete(try XCTUnwrap(restarted.tasks.first))
            let data = try XCTUnwrap(defaults.data(forKey: "seqra.today.localStatusTransitions.v1"))
            XCTAssertTrue(try JSONDecoder().decode([UUID: TodayLocalStatusTransition].self, from: data).isEmpty)
        }
    }

    func testOverdueAndCompletedReorderPreservesPlacementsAndSharedTaskRows() async throws {
        try withStore { store, repo, daily, _, _ in
            let day = Date().startOfDay
            let first = task("A", end: day.addingTimeInterval(-86400))
            let second = task("B", end: day.addingTimeInterval(-86400))
            try repo.saveTasks([first, second]); store.reloadFromDatabase()
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: [second.id, first.id], visibleIDs: [first.id, second.id]))
            XCTAssertEqual(store.todayTaskGroups(date: day).overdue.map(\.id), [second.id, first.id])
            store.toggleFocus(taskID: first.id, date: day)
            store.setTaskStatus(taskID: first.id, status: .done); store.setTaskStatus(taskID: second.id, status: .done)
            let rows = try repo.loadTasks(); let placements = try daily.fetchDailyPlacements(date: day)
            XCTAssertTrue(store.saveRegularTodayOrder(date: day, orderedIDs: [first.id, second.id], visibleIDs: [second.id, first.id]))
            XCTAssertEqual(store.todayTaskGroups(date: day).completed.map(\.id), [first.id, second.id])
            XCTAssertEqual(try repo.loadTasks(), rows)
            XCTAssertEqual(try daily.fetchDailyPlacements(date: day), placements)
        }
    }

    func testFailedWriteHasNoCompletionAndReadFailureRetainsLastGoodIndex() async throws {
        try withStore { store, repo, _, defaults, database in
            let day = Date().startOfDay
            let overdue = task("失败保护", end: day.addingTimeInterval(-86400))
            try repo.saveTask(overdue); store.reloadFromDatabase()
            try database.execute("CREATE TRIGGER reject_today_completion BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'fixture failure'); END;")
            // A separate store collects intentional failures without interrupting
            // the tested transaction with an AppKit alert.
            var errors: [String] = []
            let tested = PlannerStore(repository: repo, writeFailureReporter: { errors.append($0) }, statusPreferences: defaults)
            tested.setTaskStatus(taskID: overdue.id, status: .done)
            XCTAssertEqual(tested.todayTaskGroups(date: day).overdue.map(\.id), [overdue.id])
            XCTAssertTrue(tested.todayTaskGroups(date: day).completed.isEmpty)
            XCTAssertTrue(try repo.loadWorkActivities().isEmpty)
            XCTAssertEqual(errors.count, 1)
            try database.execute("DROP TRIGGER reject_today_completion;")
            tested.setTaskStatus(taskID: overdue.id, status: .done)
            XCTAssertEqual(tested.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            try database.execute("ALTER TABLE work_activity RENAME TO work_activity_unavailable;")
            tested.reloadFromDatabase()
            XCTAssertEqual(tested.todayTaskGroups(date: day).completed.map(\.id), [overdue.id])
            XCTAssertEqual(errors.count, 2)
            XCTAssertTrue(errors.last?.contains("完成记录") == true)
        }
    }

    private func task(_ title: String, end: Date) -> PlannerTask {
        PlannerTask(id: UUID(), title: title, owner: "我", start: end.addingTimeInterval(-86400), end: end,
                    order: 0, priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil)
    }

    private func event(_ task: PlannerTask, at date: Date, before: TaskStatus = .todo, status: TaskStatus = .done) -> WorkActivity {
        WorkActivity(taskID: task.id.uuidString, occurredAt: date, kind: before == status ? "备注更新（非完成证据）" : "状态变化",
                     title: task.title, beforeStatus: before.rawValue, status: status.rawValue)
    }

    private func withStore(_ body: (PlannerStore, SQLitePlannerRepository, SQLiteDailyBoardRepository, UserDefaults, SQLiteDatabase) throws -> Void) throws {
        let workspace = try TestWorkspace(); defer { workspace.cleanUp() }
        let repo = try SQLitePlannerRepository(database: workspace.database)
        let daily = try SQLiteDailyBoardRepository(database: workspace.database)
        let suite = "seqra.today-overdue." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repo, dailyBoardRepository: daily, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        try body(store, repo, daily, defaults, workspace.database)
    }
}
