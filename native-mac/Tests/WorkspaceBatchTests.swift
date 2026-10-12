import Foundation
import XCTest

@MainActor
final class WorkspaceBatchTests: XCTestCase {
    func testExactByteBoundaryAndOneMoreTask() async throws {
        let task = try TestWorkspace.task(title: "中文与转义 \" \\ 分块")
        let one = try ServerConnectionService.workspacePushBatches(tasks: [task], spaces: [], spaceModules: [], deviceId: "test")
        let exactLimit = try XCTUnwrap(one.first).count
        XCTAssertEqual(try ServerConnectionService.workspacePushBatches(tasks: [task], spaces: [], spaceModules: [], deviceId: "test", byteLimit: exactLimit).count, 1)
        var next = task
        next.id = UUID()
        let two = try ServerConnectionService.workspacePushBatches(tasks: [task, next], spaces: [], spaceModules: [], deviceId: "test", byteLimit: exactLimit)
        XCTAssertEqual(two.count, 2)
        XCTAssertTrue(two.allSatisfy { $0.count <= exactLimit })
        XCTAssertThrowsError(try ServerConnectionService.workspacePushBatches(tasks: [task], spaces: [], spaceModules: [], deviceId: "test", byteLimit: exactLimit - 1))
        print("PASS workspace chunks: exact byte boundary=1 batch; one more task=2; oversized entity rejected")
    }

    func testLargeIsolatedWorkspacePreservesEveryTaskAndParentOrder() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var tasks: [PlannerTask] = []
        for index in 0..<350 {
            var task = try TestWorkspace.task(title: "批量任务 \(index)")
            task.note = String(repeating: "较长备注与中文\n", count: 180)
            tasks.append(task)
            try repository.saveTask(task)
        }
        var step = try TestWorkspace.task(title: "最后的子任务")
        step.parentTaskID = tasks[349].id
        // Deliberately supply the child first. It must be sent after all parents.
        tasks.insert(step, at: 0)
        let batches = try ServerConnectionService.workspacePushBatches(tasks: tasks, spaces: [], spaceModules: [], deviceId: "bulk-test")
        XCTAssertGreaterThan(batches.count, 1)
        XCTAssertTrue(batches.allSatisfy { $0.count <= ServerConnectionService.workspaceBatchByteLimit })
        var received: [String] = []
        for batch in batches {
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: batch) as? [String: Any])
            let rows = try XCTUnwrap(object["tasks"] as? [[String: Any]])
            received += try rows.map { try XCTUnwrap($0["id"] as? String) }
        }
        XCTAssertEqual(received.count, 351)
        XCTAssertEqual(Set(received), Set(tasks.map { $0.id.uuidString }))
        XCTAssertEqual(received.last, step.id.uuidString)
        XCTAssertEqual(try repository.loadTasks().count, 350)
        print("PASS isolated 350-task workspace + step: \(batches.count) batches, \(batches.map(\.count)) bytes, no missing IDs")
    }

    func testCanonicalTaskEncodingOmitsDuplicateAliases() async throws {
        var task = try TestWorkspace.task()
        task.spaceID = UUID()
        task.spaceModuleID = UUID()
        let data = try JSONEncoder().encode(ServerTaskDTO.from(task))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["project_id"] as? String, task.spaceID?.uuidString)
        XCTAssertEqual(object["space_module_id"] as? String, task.spaceModuleID?.uuidString)
        for alias in ["projectId", "space_id", "spaceId", "spaceModuleId"] { XCTAssertNil(object[alias]) }
    }
}
