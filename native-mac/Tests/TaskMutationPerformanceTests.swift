import Foundation
import Combine
import XCTest

@MainActor
final class TaskMutationPerformanceTests: XCTestCase {
    func testBatchMutationMeasurements() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let fixture = try roots(count: 1_500)
        try repository.saveTasks(fixture)
        let suite = "seqra.e1.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        var publications = 0
        let observation = store.$tasks.dropFirst().sink { _ in publications += 1 }
        defer { observation.cancel() }
        let first = try XCTUnwrap(fixture.first)
        let last = try XCTUnwrap(fixture.last)
        publications = 0
        var start = Date.timeIntervalSinceReferenceDate
        store.reorderTasks(visibleTasks: fixture, dragging: first.id, target: last.id)
        report("reorder1500", start: start, publications: publications)
        XCTAssertEqual(store.tasks.sorted { $0.order < $1.order }.last?.id, first.id)
        XCTAssertEqual(try repository.loadTasks().sorted { $0.order < $1.order }.last?.id, first.id)

        try repository.saveTasks(fixture)
        store.reloadFromDatabase()
        let remote = fixture.map { task -> PlannerTask in
            var next = task
            next.title += " remote"
            next.version = 2
            return next
        }
        publications = 0
        start = Date.timeIntervalSinceReferenceDate
        store.mergeRemoteTasks(remote)
        report("merge1500", start: start, publications: publications)
        XCTAssertTrue(store.tasks.allSatisfy { $0.title.hasSuffix(" remote") && $0.version == 2 })
        XCTAssertEqual(try repository.loadTasks().count, fixture.count)

        let receipt = SyncPushResultDTO(accepted: fixture.map { task in
            var next = task
            next.title += " receipt"
            next.version = 3
            return SyncPushItemDTO(id: task.id.uuidString, status: "updated", version: 3, task: ServerTaskDTO.from(next))
        }, rejected: [])
        publications = 0
        start = Date.timeIntervalSinceReferenceDate
        try store.applySyncPushResult(receipt)
        report("replace1500", start: start, publications: publications)
        XCTAssertTrue(store.tasks.allSatisfy { $0.title.hasSuffix(" receipt") && $0.version == 3 })
    }

    func testHistoryBatchMeasurement() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var fixture = try roots(count: 1_500)
        let parent = try XCTUnwrap(fixture.first)
        let parentID = parent.id
        for index in fixture.indices.dropFirst() {
            fixture[index].parentTaskID = parentID
            fixture[index].stepOrder = Double(index)
        }
        try repository.saveTasks(fixture)
        let suite = "seqra.e1.history.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        let firstStep = fixture[1]
        let lastStep = try XCTUnwrap(fixture.last)
        store.reorderSteps(parentID: parentID, dragging: firstStep.id, target: lastStep.id, placingAfterTarget: true)
        XCTAssertEqual(store.steps(for: parent).last?.id, firstStep.id)
        var publications = 0
        let observation = store.$tasks.dropFirst().sink { _ in publications += 1 }
        defer { observation.cancel() }
        let start = Date.timeIntervalSinceReferenceDate
        store.undoLastOperation()
        report("undo1499", start: start, publications: publications)
        XCTAssertEqual(store.tasks.count, fixture.count)
        XCTAssertTrue(store.tasks.allSatisfy { !$0.isDeleted })
        XCTAssertEqual(store.steps(for: parent).first?.id, firstStep.id)
        XCTAssertTrue(try repository.loadTasks().allSatisfy { !$0.isDeleted })
    }

    private func report(_ operation: String, start: TimeInterval, publications: Int) {
        let elapsed = (Date.timeIntervalSinceReferenceDate - start) * 1_000
        print(String(format: "E1_MEASURE %@ milliseconds=%.3f indexRebuilds=%d", operation, elapsed, publications))
        if ProcessInfo.processInfo.environment["SEQRA_PERFORMANCE_BASELINE"] != "1" {
            XCTAssertEqual(publications, 1, "One committed batch must publish tasks/rebuild indexes exactly once")
        }
    }

    private func roots(count: Int) throws -> [PlannerTask] {
        let day = try TestWorkspace.date(2030, 1, 2)
        return try (0..<count).map { index in
            let id = try XCTUnwrap(UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1)))
            return PlannerTask(id: id, title: "Task \(index)", owner: "我", start: day, end: day,
                               createdAt: day, order: Double(index * 10), priority: .medium,
                               status: .todo, noteColor: .paper, note: "", deletedAt: nil,
                               updatedAt: day, version: 1, syncStatus: .synced)
        }
    }
}
