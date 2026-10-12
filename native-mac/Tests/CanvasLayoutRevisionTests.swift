import Foundation
import XCTest

@MainActor
final class CanvasLayoutRevisionTests: XCTestCase {
    func testNotesAndSyncMetadataDoNotAnimateCanvasLayout() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let store = PlannerStore(repository: LegacyJSONPlannerRepository(dataFileURL: workspace.root.appendingPathComponent("tasks.json")), writeFailureReporter: { XCTFail($0) })
        var tasks = try fixture()
        store.tasks = tasks
        let originalRevision = store.canvasTaskLayoutRevision
        tasks[999].note = "An edited detail note"
        tasks[999].updatedAt = Date()
        tasks[999].version += 1
        tasks[999].syncStatus = .pendingUpdate
        store.tasks = tasks
        XCTAssertEqual(store.canvasTaskLayoutRevision, originalRevision)
        tasks[999].title = "Visible title changes can alter card height"
        store.tasks = tasks
        XCTAssertEqual(store.canvasTaskLayoutRevision, originalRevision + 1)
        tasks[999].status = .done
        store.tasks = tasks
        XCTAssertEqual(store.canvasTaskLayoutRevision, originalRevision + 2)
        tasks[999].spaceModuleID = UUID()
        store.tasks = tasks
        XCTAssertEqual(store.canvasTaskLayoutRevision, originalRevision + 3)
        tasks[999].deletedAt = Date()
        store.tasks = tasks
        XCTAssertEqual(store.canvasTaskLayoutRevision, originalRevision + 4)
        tasks.removeLast()
        store.tasks = tasks
        XCTAssertEqual(store.canvasTaskLayoutRevision, originalRevision + 4, "Removing an already hidden card does not animate the canvas")
    }

    /// Reports the equality operation performed by animation(value:), not an
    /// end-to-end frame rate. Both paths compare the same 1,000-task fixture.
    func testAnimationEqualityBenchmark() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let store = PlannerStore(repository: LegacyJSONPlannerRepository(dataFileURL: workspace.root.appendingPathComponent("tasks.json")), writeFailureReporter: { XCTFail($0) })
        let original = try fixture()
        store.tasks = original
        let originalRevision = store.canvasTaskLayoutRevision
        var edited = original
        edited[999].note += "x"
        store.tasks = edited
        let editedRevision = store.canvasTaskLayoutRevision
        let iterations = 300
        var oldChanges = 0
        let oldStart = ContinuousClock.now
        for _ in 0..<iterations { if original != edited { oldChanges += 1 } }
        let oldElapsed = oldStart.duration(to: .now)
        var newChanges = 0
        let newStart = ContinuousClock.now
        for _ in 0..<iterations { if originalRevision != editedRevision { newChanges += 1 } }
        let newElapsed = newStart.duration(to: .now)
        XCTAssertEqual(oldChanges, iterations)
        XCTAssertEqual(newChanges, 0)
        print("E2 fixture=1000 tasks, comparisons=\(iterations), before_array=\(oldElapsed), after_revision=\(newElapsed), note_animation_triggers=\(oldChanges)->\(newChanges)")
    }

    private func fixture() throws -> [PlannerTask] {
        let prototype = try TestWorkspace.task(title: "Canvas fixture")
        let spaceID = UUID()
        let modules = (0..<10).map { _ in UUID() }
        return (0..<1_000).map { index in
            var task = prototype
            task.id = UUID()
            task.title = "Canvas fixture \(index)"
            task.order = Double(index)
            task.spaceID = spaceID
            task.spaceModuleID = modules[index % modules.count]
            task.note = String(repeating: "Detail note ", count: 20)
            return task
        }
    }
}
