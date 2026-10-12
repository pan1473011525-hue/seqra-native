import Foundation
import XCTest

@MainActor
final class TaskPagePerformanceTests: XCTestCase {
    func testGroupedPageMatchesPreviousFiltersAndMeasuresOneBodyDerivation() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let now = Date()
        let fixture = try tasks(parents: 800, today: now)
        let repository = LegacyJSONPlannerRepository(dataFileURL: workspace.root.appendingPathComponent("fixture.json"))
        try repository.saveTasks(fixture)
        let suite = "seqra.e7.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        for filter in TaskReviewFilter.allCases {
            let beforeStart = Date.timeIntervalSinceReferenceDate
            let old = previousBodyGroups(store: store, filter: filter, today: now)
            let beforeMS = (Date.timeIntervalSinceReferenceDate - beforeStart) * 1000
            let afterStart = Date.timeIntervalSinceReferenceDate
            let snapshot = TaskPageSnapshot(executionTasks: store.executionTasks(), allTasks: store.tasks, filter: filter, today: now)
            let afterMS = (Date.timeIntervalSinceReferenceDate - afterStart) * 1000
            for status in TaskDisplayStatus.allCases {
                XCTAssertEqual(snapshot.groups[status, default: []].map(\.id), old[status, default: []].map(\.id), "\(filter) / \(status)")
            }
            XCTAssertEqual(snapshot.openGroupOrder.first == .overdue, !old[.overdue, default: []].isEmpty)
            print(String(format: "E7_MEASURE filter=%@ tasks=%d parents=800 before_ms=%.3f after_ms=%.3f", filter.rawValue, fixture.count, beforeMS, afterMS))
        }
    }

    /// Exact work done by the previous body: emptiness, overdue-order check,
    /// then four open groups and the completed group each reran visibleTasks.
    private func previousBodyGroups(store: PlannerStore, filter: TaskReviewFilter, today: Date) -> [TaskDisplayStatus: [PlannerTask]] {
        func rank(_ priority: TaskPriority) -> Int {
            switch priority { case .high: return 0; case .medium: return 1; case .low: return 2 }
        }
        func visible() -> [PlannerTask] {
            store.executionTasks().filter { !$0.isDeleted && filter.includes($0, store: store, today: today) }
        }
        func group(_ status: TaskDisplayStatus) -> [PlannerTask] {
            visible().filter { $0.displayStatus == status }.sorted { lhs, rhs in
                let lp = rank(lhs.priority)
                let rp = rank(rhs.priority)
                if lp != rp { return lp < rp }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
        guard !visible().isEmpty else { return [:] }
        let workflow: [TaskDisplayStatus] = [.todo, .planning, .active]
        let order = group(.overdue).isEmpty ? workflow + [.overdue] : [.overdue] + workflow
        var result: [TaskDisplayStatus: [PlannerTask]] = [:]
        for status in order + [.done] { result[status] = group(status) }
        return result
    }

    private func tasks(parents: Int, today: Date) throws -> [PlannerTask] {
        let statuses: [TaskStatus] = [.todo, .planning, .active, .done]
        let priorities: [TaskPriority] = [.low, .medium, .high]
        let old = today.addingTimeInterval(-30 * 86400)
        var result: [PlannerTask] = []
        for index in 0..<parents {
            let parentID = try XCTUnwrap(UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index * 4 + 1)))
            let end = today.addingTimeInterval(index.isMultiple(of: 2) ? -86400 : 86400)
            let parent = PlannerTask(id: parentID, title: "Parent \(index)", owner: "我", start: old, end: end,
                                     createdAt: old, order: Double(index), priority: priorities[index % 3],
                                     status: statuses[index % 4], noteColor: .paper, note: "", deletedAt: nil,
                                     updatedAt: index.isMultiple(of: 5) ? today : old)
            result.append(parent)
            for childIndex in 0..<3 {
                let id = try XCTUnwrap(UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index * 4 + childIndex + 2)))
                result.append(PlannerTask(id: id, title: "Step \(index)-\(childIndex)", owner: "我", start: old, end: end,
                                          createdAt: old, order: 0, priority: .medium,
                                          status: index.isMultiple(of: 3) ? .done : statuses[childIndex], noteColor: .paper,
                                          note: "", deletedAt: childIndex == 2 && index.isMultiple(of: 7) ? today : nil,
                                          updatedAt: index.isMultiple(of: 11) ? today : old,
                                          parentTaskID: parentID, stepOrder: Double(childIndex)))
            }
        }
        return result
    }
}
