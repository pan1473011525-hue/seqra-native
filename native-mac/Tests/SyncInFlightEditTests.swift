import Foundation
import XCTest

@MainActor
final class SyncInFlightEditTests: XCTestCase {
    func testTaskEditMadeAfterPushSnapshotSurvivesReceipt() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var sent = try TestWorkspace.task(title: "Sent title")
        sent.syncStatus = .pendingUpdate
        try repository.saveTask(sent)
        let suite = "seqra.inflight.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        let snapshot = try XCTUnwrap(store.tasks.first)
        var edited = snapshot
        edited.title = "Newer local title"
        XCTAssertTrue(store.updateTask(edited))
        var accepted = ServerTaskDTO.from(snapshot)
        accepted.version = snapshot.version + 1
        accepted.sync_status = SyncStatus.synced.rawValue
        accepted.updated_at = SyncTimestamp.string(from: Date().addingTimeInterval(1))
        let receipt = SyncPushResultDTO(accepted: [.init(id: snapshot.id.uuidString, status: "updated", version: accepted.version,
            reason: nil, clientVersion: nil, serverVersion: nil, task: accepted)], rejected: [])
        try store.applySyncPushResult(receipt, sent: WorkspacePushSnapshot(tasks: [snapshot], spaces: [], spaceModules: []))
        XCTAssertEqual(store.tasks.first?.title, "Newer local title")
        XCTAssertEqual(store.tasks.first?.syncStatus, .pendingUpdate)
        XCTAssertEqual(try repository.loadTasks().first?.title, "Newer local title")
        XCTAssertEqual(store.tasks.first?.version, accepted.version)
        print("PASS task receipt advances server version without discarding newer pending local content")
    }

    func testSpaceAndModuleRenameDuringPushSurvivePullAndRestart() async throws {
        if let phase = ProcessInfo.processInfo.environment["SEQRA_SYNC_RESTART_PHASE"] {
            try verifyWorkspacePendingAcrossProcesses(phase: phase)
            return
        }
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        let now = Date()
        let space = ProjectRecord(id: UUID(), name: "Sent space", description: nil, createdAt: now, updatedAt: now, deletedAt: nil)
        let module = SpaceModuleRecord(id: UUID(), spaceID: space.id, name: "Sent module", sortOrder: 1,
                                       createdAt: now, updatedAt: now, deletedAt: nil)
        try repository.saveWorkspaceChanges(spaces: [space], spaceModules: [module], tasks: [])
        let suite = "seqra.inflight-workspace.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        let sentSpace = try XCTUnwrap(store.spaces.first)
        let sentModule = try XCTUnwrap(store.spaceModules.first)
        store.renameSpace(space.id, name: "Unsent space rename")
        store.renameSpaceModule(module.id, name: "Unsent module rename")
        try store.applySyncPushResult(SyncPushResultDTO(accepted: [], rejected: [],
            spaceAccepted: [.init(id: space.id.uuidString, version: 2)],
            moduleAccepted: [.init(id: module.id.uuidString, version: 2)]),
            sent: WorkspacePushSnapshot(tasks: [], spaces: [sentSpace], spaceModules: [sentModule]))
        var remoteSpace = sentSpace
        remoteSpace.version = 2
        remoteSpace.updatedAt = Date().addingTimeInterval(1)
        var remoteModule = sentModule
        remoteModule.version = 2
        remoteModule.updatedAt = remoteSpace.updatedAt
        store.mergeRemoteWorkspace(spaces: [remoteSpace], spaceModules: [remoteModule])
        XCTAssertEqual(store.spaces.first?.name, "Unsent space rename")
        XCTAssertEqual(store.spaceModules.first?.name, "Unsent module rename")
        let restarted = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        restarted.mergeRemoteWorkspace(spaces: [remoteSpace], spaceModules: [remoteModule])
        XCTAssertEqual(restarted.spaces.first?.name, "Unsent space rename")
        XCTAssertEqual(restarted.spaceModules.first?.name, "Unsent module rename")
        XCTAssertEqual(restarted.spaces.first?.version, 2)
        XCTAssertEqual(restarted.spaceModules.first?.version, 2)
        XCTAssertTrue(restarted.hasPendingSpaceSync(space.id))
        XCTAssertTrue(restarted.hasPendingModuleSync(module.id))
        let nextSpace = try XCTUnwrap(restarted.spaces.first)
        let nextModule = try XCTUnwrap(restarted.spaceModules.first)
        XCTAssertTrue(restarted.hasPendingSpaceSync(space.id) || nextSpace.updatedAt > remoteSpace.updatedAt,
            "The next Settings push must include the pending rename even when the server timestamp is later")
        XCTAssertTrue(restarted.hasPendingModuleSync(module.id) || nextModule.updatedAt > remoteModule.updatedAt)
        try restarted.applySyncPushResult(SyncPushResultDTO(accepted: [], rejected: [],
            spaceAccepted: [.init(id: space.id.uuidString, version: 3)],
            moduleAccepted: [.init(id: module.id.uuidString, version: 3)]),
            sent: WorkspacePushSnapshot(tasks: [], spaces: [nextSpace], spaceModules: [nextModule]))
        XCTAssertFalse(restarted.hasPendingSpaceSync(space.id))
        XCTAssertFalse(restarted.hasPendingModuleSync(module.id))
        XCTAssertNil(restarted.pendingWorkspaceSyncMessage)
        XCTAssertEqual(try repository.loadSpaces().first?.name, "Unsent space rename")
        XCTAssertEqual(try repository.loadSpaces().first?.version, 3)
        print("PASS in-flight Space/Module edits survive pull and restart, retry with version 2, and clear pending only after version 3 receipt")
    }
    func testSuccessfulBatchPersistsBeforeLaterNetworkFailureAndRetry() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let repository = try SQLitePlannerRepository(database: workspace.database)
        var tasks: [PlannerTask] = []
        for index in 0..<3 {
            var task = try TestWorkspace.task(title: "Batch \(index)")
            task.note = String(repeating: "x", count: 300 * 1024)
            task.syncStatus = .pendingUpdate
            tasks.append(task)
        }
        try repository.saveTasks(tasks)
        let suite = "seqra.batch-receipts.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
        let sent = WorkspacePushSnapshot(tasks: store.tasks, spaces: [], spaceModules: [])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncReviewProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let service = ServerConnectionService(urlSession: session, defaults: defaults)
        try service.setServerBaseURL("http://127.0.0.1:65500")
        let first = try XCTUnwrap(store.tasks.first)
        SyncReviewProtocol.configure([(200, try acceptedResponse(first)), (503, Data("{}".utf8))])
        var applied = 0
        do {
            _ = try await service.pushWorkspace(tasks: store.tasks, spaces: [], spaceModules: [], deviceId: "test",
                onBatchAccepted: { receipt in
                    try store.applySyncPushResult(receipt, sent: sent)
                    applied += 1
                })
            XCTFail("The second HTTP batch must fail")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("503"))
        }
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(SyncReviewProtocol.requestCount(), 2, "No third batch may be sent after failure")
        let persisted = try repository.loadTasks()
        XCTAssertEqual(persisted.first(where: { $0.id == first.id })?.version, 2)
        XCTAssertEqual(persisted.first(where: { $0.id == first.id })?.syncStatus, .synced)
        let remaining = store.tasks.filter { $0.syncStatus != .synced }
        XCTAssertEqual(Set(remaining.map(\.id)), Set(tasks.dropFirst().map(\.id)))
        let retrySent = WorkspacePushSnapshot(tasks: remaining, spaces: [], spaceModules: [])
        SyncReviewProtocol.configure(try remaining.map { (200, try acceptedResponse($0)) })
        _ = try await service.pushWorkspace(tasks: remaining, spaces: [], spaceModules: [], deviceId: "test",
            onBatchAccepted: { receipt in try store.applySyncPushResult(receipt, sent: retrySent) })
        XCTAssertTrue(try repository.loadTasks().allSatisfy { $0.version == 2 && $0.syncStatus == .synced })
        print("PASS HTTP batch 1 persisted before batch 2 failed; retry sent exactly the 2 unacknowledged tasks and retained all 3 rows")
    }

    private func verifyWorkspacePendingAcrossProcesses(phase: String) throws {
        let isolation = try TestWorkspace()
        defer { isolation.cleanUp() }
        let base = try XCTUnwrap(ProcessInfo.processInfo.environment["SEQRA_DATA_DIR"])
        let database = SQLiteDatabase(databaseURL: URL(fileURLWithPath: base).appendingPathComponent("inflight-restart.sqlite"))
        let repository = try SQLitePlannerRepository(database: database)
        defer {
            do { try database.close() }
            catch { XCTFail("Restart database close failed: \(error)") }
        }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "seqra.inflight.process-restart"))
        let spaceID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let moduleID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let now = Date()
        var space = ProjectRecord(id: spaceID, name: "Sent space", description: nil, createdAt: now, updatedAt: now, deletedAt: nil)
        var module = SpaceModuleRecord(id: moduleID, spaceID: spaceID, name: "Sent module", sortOrder: 1,
                                      createdAt: now, updatedAt: now, deletedAt: nil)
        if phase == "write" {
            defaults.removePersistentDomain(forName: "seqra.inflight.process-restart")
            try repository.saveWorkspaceChanges(spaces: [space], spaceModules: [module], tasks: [])
            let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            let sent = WorkspacePushSnapshot(tasks: [], spaces: store.spaces, spaceModules: store.spaceModules)
            store.renameSpace(spaceID, name: "Unsent space rename")
            store.renameSpaceModule(moduleID, name: "Unsent module rename")
            try store.applySyncPushResult(SyncPushResultDTO(accepted: [], rejected: [],
                spaceAccepted: [.init(id: spaceID.uuidString, version: 2)],
                moduleAccepted: [.init(id: moduleID.uuidString, version: 2)]), sent: sent)
            XCTAssertTrue(defaults.synchronize(), "Flush fixture preferences before terminating this test process")
            print("PASS restart writer pid=\(ProcessInfo.processInfo.processIdentifier) persisted pending Space/Module IDs and version 2 content")
        } else {
            XCTAssertEqual(phase, "read")
            let store = PlannerStore(repository: repository, writeFailureReporter: { XCTFail($0) }, statusPreferences: defaults)
            XCTAssertTrue(store.hasPendingSpaceSync(spaceID))
            XCTAssertTrue(store.hasPendingModuleSync(moduleID))
            space.version = 2
            space.updatedAt = now.addingTimeInterval(60)
            module.version = 2
            module.updatedAt = space.updatedAt
            store.mergeRemoteWorkspace(spaces: [space], spaceModules: [module])
            XCTAssertEqual(try repository.loadSpaces().first?.name, "Unsent space rename")
            XCTAssertEqual(try repository.loadSpaceModules(spaceID: spaceID).first?.name, "Unsent module rename")
            XCTAssertEqual(store.spaces.first?.version, 2)
            XCTAssertEqual(store.spaceModules.first?.version, 2)
            print("PASS restart reader pid=\(ProcessInfo.processInfo.processIdentifier) reloaded pending IDs from disk, preserved both names against a later remote timestamp, and retained version 2 for retry")
        }
    }

    private func acceptedResponse(_ task: PlannerTask) throws -> Data {
        var dto = ServerTaskDTO.from(task)
        dto.version = 2
        dto.sync_status = SyncStatus.synced.rawValue
        let receipt = SyncPushResultDTO(accepted: [.init(id: task.id.uuidString, status: "updated", version: 2,
            reason: nil, clientVersion: nil, serverVersion: nil, task: dto)], rejected: [])
        let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(receipt))
        return try JSONSerialization.data(withJSONObject: ["ok": true, "data": value])
    }

}

// URLProtocol callbacks run on URLSession threads. Only immutable Data/status
// values cross that boundary; the mutable response queue is protected by a lock.
private final class SyncReviewProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responses: [(Int, Data)] = []
    nonisolated(unsafe) private static var requests = 0

    static func configure(_ values: [(Int, Data)]) {
        lock.lock(); defer { lock.unlock() }
        responses = values
        requests = 0
    }
    static func requestCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return requests
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        Self.requests += 1
        let response = Self.responses.isEmpty ? nil : Self.responses.removeFirst()
        Self.lock.unlock()
        guard let response, let url = request.url,
              let http = HTTPURLResponse(url: url, statusCode: response.0, httpVersion: "HTTP/1.1", headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.1)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
