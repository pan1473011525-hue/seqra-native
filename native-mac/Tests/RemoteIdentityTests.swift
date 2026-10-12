import Foundation
import XCTest

@MainActor
final class RemoteIdentityTests: XCTestCase {
    func testInvalidRemoteIdentityIsSkippedWithoutSwallowingTimestampErrors() async throws {
        let task = try TestWorkspace.task()
        var dto = ServerTaskDTO.from(task)
        dto.id = "invalid-server-task-id"
        XCTAssertThrowsError(try dto.toPlannerTask())
        XCTAssertNil(try dto.toPlannerTaskSkippingInvalidID())
        XCTAssertNil(try dto.toPlannerTaskSkippingInvalidID())
        dto.id = task.id.uuidString
        XCTAssertEqual(try dto.toPlannerTaskSkippingInvalidID()?.id, task.id)
        dto.deleted_at = "invalid-tombstone"
        XCTAssertThrowsError(try dto.toPlannerTaskSkippingInvalidID())
        print("PASS malformed remote identity is skipped; malformed tombstone remains an explicit error")
    }
}
