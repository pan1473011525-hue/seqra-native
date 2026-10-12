import Foundation
import XCTest

/// Unhosted XCTest uses a disposable home, so even legacy UserDefaults.standard
/// calls cannot touch the app's preferences. Refuse to run without isolation.
@MainActor
final class TestWorkspace {
    let root: URL
    let database: SQLiteDatabase

    init() throws {
        let environment = ProcessInfo.processInfo.environment
        let testHome = try XCTUnwrap(environment["CFFIXED_USER_HOME"], "Run scripts/verify-mac-tests.sh to isolate preferences")
        let dataDirectory = try XCTUnwrap(environment["SEQRA_DATA_DIR"])
        guard (testHome.hasPrefix("/tmp/seqra-mac-tests.") || testHome.hasPrefix("/private/tmp/seqra-mac-tests.")),
              (dataDirectory.hasPrefix("/tmp/seqra-mac-tests.") || dataDirectory.hasPrefix("/private/tmp/seqra-mac-tests.")),
              FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path == URL(fileURLWithPath: testHome).standardizedFileURL.path else {
            throw NSError(domain: "SeqraTests.Isolation", code: 1, userInfo: [NSLocalizedDescriptionKey: "Test home was not isolated"])
        }
        root = URL(fileURLWithPath: dataDirectory, isDirectory: true).appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        database = SQLiteDatabase(databaseURL: root.appendingPathComponent("test.sqlite"))
    }

    func cleanUp() {
        do {
            try database.close()
            try FileManager.default.removeItem(at: root)
        } catch { XCTFail("Isolated test cleanup failed: \(error)") }
    }

    static func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try XCTUnwrap(Calendar.planner.date(from: DateComponents(year: year, month: month, day: day)))
    }

    static func task(title: String = "Validation task") throws -> PlannerTask {
        PlannerTask(id: UUID(), title: title, owner: "我", start: try date(2026, 8, 24),
                    end: try date(2026, 8, 24), order: 0, priority: .medium, status: .todo,
                    noteColor: .paper, note: "", deletedAt: nil)
    }
}
