import Foundation
import XCTest

@MainActor
final class WorkspaceVersionTests: XCTestCase {
    func testWorkspaceVersionsPersistAndEncodeServerTokens() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var (space, module) = try fixtures()
        space.version = 7
        module.version = 4
        try repository.saveWorkspaceChanges(spaces: [space], spaceModules: [module], tasks: [])
        try workspace.database.close()
        try workspace.database.open()

        let loadedSpace = try XCTUnwrap(repository.loadSpaces().first)
        let loadedModule = try XCTUnwrap(repository.loadSpaceModules(spaceID: space.id).first)
        XCTAssertEqual(loadedSpace.version, 7)
        XCTAssertEqual(loadedModule.version, 4)
        let spaceDTO = ServerSpaceDTO.from(loadedSpace)
        let moduleDTO = ServerSpaceModuleDTO.from(loadedModule)
        XCTAssertEqual(try spaceDTO.toProjectRecord()?.version, 7)
        XCTAssertEqual(try moduleDTO.toSpaceModuleRecord()?.version, 4)
        let encodedSpace = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(spaceDTO)) as? [String: Any])
        let encodedModule = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(moduleDTO)) as? [String: Any])
        XCTAssertEqual(encodedSpace["version"] as? Int, 7)
        XCTAssertEqual(encodedModule["version"] as? Int, 4)

        let suiteName = "seqra.workspace-versions.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        store.renameSpace(space.id, name: "Local rename")
        store.renameSpaceModule(module.id, name: "Local branch rename")
        XCTAssertEqual(store.spaces.first?.version, 7, "Local edits must not mint a server revision")
        XCTAssertEqual(store.spaceModules.first?.version, 4)
        try store.applySyncPushResult(SyncPushResultDTO(accepted: [], rejected: [],
            spaceAccepted: [.init(id: space.id.uuidString, version: 8)],
            moduleAccepted: [.init(id: module.id.uuidString, version: 5)]))
        XCTAssertEqual(try repository.loadSpaces().first?.version, 8)
        XCTAssertEqual(try repository.loadSpaceModules(spaceID: space.id).first?.version, 5)
        XCTAssertEqual(ServerSpaceDTO.from(try XCTUnwrap(store.spaces.first)).version, 8)
        XCTAssertEqual(ServerSpaceModuleDTO.from(try XCTUnwrap(store.spaceModules.first)).version, 5)
        print("PASS workspace version SQLite/DTO roundtrip and server receipt persistence")
    }

    func testWorkspaceRejectionsAreVisibleAndPreserveLocalContentAcrossRestart() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let (space, module) = try fixtures()
        try repository.saveWorkspaceChanges(spaces: [space], spaceModules: [module], tasks: [])
        let suiteName = "seqra.workspace-conflicts.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let response = """
        {"accepted":[],"rejected":[],"spaceRejected":[{"id":"\(space.id.uuidString)","reason":"version_conflict","clientVersion":1,"serverVersion":2}],"moduleRejected":[{"id":"\(module.id.uuidString)","reason":"version_conflict","clientVersion":1,"serverVersion":2}]}
        """
        let receipt = try JSONDecoder().decode(SyncPushResultDTO.self, from: Data(response.utf8))
        XCTAssertEqual(receipt.spaceRejected?.first?.serverVersion, 2)
        XCTAssertEqual(receipt.moduleRejected?.first?.serverVersion, 2)
        let message = try XCTUnwrap(receipt.rejectionSummary)
        XCTAssertTrue(message.contains("1 项空间"))
        XCTAssertTrue(message.contains("1 项分支"))
        var remoteSpace = space
        remoteSpace.name = "Remote name"
        remoteSpace.updatedAt = space.updatedAt.addingTimeInterval(60)
        remoteSpace.version = 2
        var remoteModule = module
        remoteModule.name = "Remote branch"
        remoteModule.updatedAt = module.updatedAt.addingTimeInterval(60)
        remoteModule.version = 2
        do {
            let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            try store.applySyncPushResult(receipt)
            store.mergeRemoteWorkspace(spaces: [remoteSpace], spaceModules: [remoteModule])
            XCTAssertEqual(store.spaces.first?.name, space.name)
            XCTAssertEqual(store.spaceModules.first?.name, module.name)
        }
        let restarted = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        restarted.mergeRemoteWorkspace(spaces: [remoteSpace], spaceModules: [remoteModule])
        XCTAssertTrue(try XCTUnwrap(restarted.unresolvedWorkspaceSyncMessage).contains("未解决"))
        XCTAssertEqual(restarted.spaces.first?.name, space.name)
        XCTAssertEqual(restarted.spaceModules.first?.name, module.name)
        XCTAssertEqual(try repository.loadSpaces().first?.name, space.name)
        XCTAssertEqual(try repository.loadSpaceModules(spaceID: space.id).first?.name, module.name)
        print("PASS workspace rejections remain visible and preserve local edits across restart")
    }

    func testOldLocalEncodingsDefaultToInitialServerVersion() async throws {
        let (space, module) = try fixtures()
        var spaceObject = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(space)) as? [String: Any])
        var moduleObject = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(module)) as? [String: Any])
        spaceObject.removeValue(forKey: "version")
        moduleObject.removeValue(forKey: "version")
        XCTAssertEqual(try JSONDecoder().decode(ProjectRecord.self, from: JSONSerialization.data(withJSONObject: spaceObject)).version, 1)
        XCTAssertEqual(try JSONDecoder().decode(SpaceModuleRecord.self, from: JSONSerialization.data(withJSONObject: moduleObject)).version, 1)
    }

    func testReceiptWriteFailureDoesNotAdvanceMemoryVersion() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let (space, module) = try fixtures()
        try repository.saveWorkspaceChanges(spaces: [space], spaceModules: [module], tasks: [])
        let suiteName = "seqra.workspace-write-failure.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var errors: [String] = []
        let store = PlannerStore(repository: repository, writeFailureReporter: { errors.append($0) }, statusPreferences: defaults)
        try workspace.database.close()
        XCTAssertThrowsError(try store.applySyncPushResult(SyncPushResultDTO(accepted: [], rejected: [],
            spaceAccepted: [.init(id: space.id.uuidString, version: 2)])))
        XCTAssertEqual(store.spaces.first?.version, 1)
        XCTAssertEqual(errors.count, 1, "Failed receipt persistence must reach the user-facing reporter")
    }

    private func fixtures() throws -> (ProjectRecord, SpaceModuleRecord) {
        let date = try TestWorkspace.date(2026, 10, 12)
        let space = ProjectRecord(id: UUID(), name: "Local space", description: nil,
                                  createdAt: date, updatedAt: date, deletedAt: nil)
        let module = SpaceModuleRecord(id: UUID(), spaceID: space.id, name: "Local module", sortOrder: 10,
                                       createdAt: date, updatedAt: date, deletedAt: nil)
        return (space, module)
    }
}
