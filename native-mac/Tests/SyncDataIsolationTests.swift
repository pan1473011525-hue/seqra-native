import Foundation
import XCTest

@MainActor
final class SyncDataIsolationTests: XCTestCase {
    func testDesktopTokenUsesBuildSupportDirectoryAndIgnoresReleaseToken() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let testHome = try XCTUnwrap(ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"])
        let support = AppBrand.supportDirectoryURL
        XCTAssertEqual(support.lastPathComponent, "Seqra-Debug")
        guard support.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: testHome).standardizedFileURL.path + "/") else {
            throw NSError(domain: "SyncDataIsolationTests", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Refusing token fixture outside disposable test HOME"])
        }
        let debugTokenURL = support.appendingPathComponent("security/desktop-token")
        let releaseTokenURL = support.deletingLastPathComponent()
            .appendingPathComponent("Seqra/security/desktop-token")
        let manager = FileManager.default
        for url in [debugTokenURL, releaseTokenURL] {
            guard !manager.fileExists(atPath: url.path) else { throw CocoaError(.fileWriteFileExists) }
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        defer {
            for url in [debugTokenURL, releaseTokenURL] where manager.fileExists(atPath: url.path) {
                do { try manager.removeItem(at: url) }
                catch { XCTFail("Token fixture cleanup failed: \(error)") }
            }
        }
        let releaseToken = String(repeating: "a", count: 64)
        let debugToken = String(repeating: "b", count: 64)
        try (releaseToken + "\n").write(to: releaseTokenURL, atomically: true, encoding: .utf8)
        XCTAssertNil(ServerConnectionService.desktopInstanceToken(), "Debug must not fall back to Release desktop credentials")
        try (debugToken + "\n").write(to: debugTokenURL, atomically: true, encoding: .utf8)
        XCTAssertEqual(ServerConnectionService.desktopInstanceToken(), debugToken)
        XCTAssertEqual(AppBrand.syncServerEnvironment["SEQRA_DATA_DIR"], support.path)
        XCTAssertEqual(AppBrand.syncLogDirectoryURL, support.appendingPathComponent("logs", isDirectory: true))
        try manager.removeItem(at: debugTokenURL)
        XCTAssertNil(ServerConnectionService.desktopInstanceToken(), "A missing Debug token must never select another build's token")
        XCTAssertEqual(try String(contentsOf: releaseTokenURL, encoding: .utf8), releaseToken + "\n")
        print("PASS desktop token follows Debug support directory; Release token remains untouched and is never used")
    }
}
