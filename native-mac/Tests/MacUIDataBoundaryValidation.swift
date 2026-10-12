import Foundation
import XCTest

@MainActor
final class MacUIDataBoundaryValidation: XCTestCase {
    func testTaskEncodingExcludesDeviceLocalFolderMetadata() async throws {
        let task = try TestWorkspace.task()
        for payload in [try JSONEncoder().encode(task), try JSONEncoder().encode(ServerTaskDTO.from(task))] {
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
            for forbidden in ["folderPath", "folderURL", "bookmark", "folder_path"] {
                XCTAssertNil(object[forbidden], "Device-local metadata escaped into a shared task")
            }
        }
    }

    func testAllBuiltInThemesProduceValidPalettes() async throws {
        XCTAssertEqual(Set(ThemeOption.allCases.map(\.rawValue)),
                       Set(["seqraPurple", "nightBlue", "ricePaper", "inkGreen", "sakuraPink", "graphite"]))
        for option in ThemeOption.allCases {
            XCTAssertNotNil(ThemeRGB(hexString: option.accentHex))
            XCTAssertNotNil(ThemeRGB(hexString: option.backgroundHex))
            XCTAssertNotNil(ThemeRGB(hexString: option.foregroundHex))
            _ = option.palette
        }
    }

    func testRemoteDailyFocusMergeUsesDateAndTaskIdentity() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let tasks = try SQLitePlannerRepository(database: workspace.database)
        let task = try TestWorkspace.task()
        try tasks.saveTask(task)
        let repository = try SQLiteDailyBoardRepository(database: workspace.database)
        let firstDate = try TestWorkspace.date(2026, 8, 24)
        let secondDate = try TestWorkspace.date(2026, 8, 25)
        let first = DailyTaskPlacement(date: "2026-08-24", taskId: task.id.uuidString)
        let replacement = DailyTaskPlacement(date: "2026-08-24", taskId: task.id.uuidString, sortOrder: 2)
        let second = DailyTaskPlacement(date: "2026-08-25", taskId: task.id.uuidString)
        try repository.mergeRemoteDailyPlacements([first, replacement, second])
        XCTAssertEqual(try repository.fetchDailyPlacements(date: firstDate).map(\.id), [replacement.id])
        XCTAssertEqual(try repository.fetchDailyPlacements(date: secondDate).map(\.id), [second.id])
    }
}
