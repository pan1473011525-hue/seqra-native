import Foundation

struct ServerConnectionService: @unchecked Sendable {
    private static let defaultsKey = AppBrand.serverDefaultsKey
    private static let expectedSyncGuardVersion = "seqra-2.4-secure-sync-2026-08-31"
    private static let syncProtocolVersion = 5
    private let urlSession: URLSession
    private let defaults: UserDefaults

    private struct WorkspaceSyncRequest: Encodable {
        let tasks: [ServerTaskDTO]
        let spaces: [ServerSpaceDTO]
        let spaceModules: [ServerSpaceModuleDTO]
        let deviceId: String
        let userId: String
        let platform: String
        let syncProtocolVersion: Int
    }

    init(urlSession: URLSession? = nil, defaults: UserDefaults = .standard) {
        self.urlSession = urlSession ?? Self.makeSession(timeout: 10)
        self.defaults = defaults
    }

    private static func makeSession(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    // MARK: - Server Base URL

    func getServerBaseURL() -> URL? {
        guard let raw = defaults.string(forKey: Self.defaultsKey),
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return URL(string: normalize(raw))
    }

    func setServerBaseURL(_ urlString: String) throws {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearServerBaseURL()
            return
        }

        let normalized = normalize(trimmed)
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw ServerConnectionError.invalidURL(trimmed)
        }

        guard url.host != nil, !(url.host ?? "").isEmpty else {
            throw ServerConnectionError.invalidURL(trimmed)
        }

        defaults.set(normalized, forKey: Self.defaultsKey)
    }

    func clearServerBaseURL() {
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    private func normalize(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") {
            value = String(value.dropLast())
        }
        return value
    }

    // MARK: - Health Check

    func checkHealth() async -> ServerHealthResult {
        guard let baseURL = getServerBaseURL() else {
            return .notConfigured()
        }

        let healthURL = baseURL.appendingPathComponent("health")
        var request = URLRequest(url: healthURL)
        request.httpMethod = "GET"
        authorizeDesktopRequest(&request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            return .unreachable(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            return .unreachable("HTTP status \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .incompatible("JSON 解析失败")
        }

        guard let ok = json["ok"] as? Bool, ok == true else {
            return .incompatible("响应 ok 不为 true")
        }

        guard let service = json["service"] as? String,
              Self.isCompatibleServiceName(service) else {
            return .incompatible("service 不匹配")
        }

        guard let syncGuardVersion = json["syncGuardVersion"] as? String,
              syncGuardVersion == Self.expectedSyncGuardVersion else {
            return .incompatible("同步服务版本过旧，请点击「刷新服务」后重试")
        }

        guard let protocolInfo = json["protocol"] as? [String: Any],
              let minimum = protocolInfo["minimum"] as? Int,
              let maximum = protocolInfo["maximum"] as? Int,
              minimum <= Self.syncProtocolVersion,
              maximum >= Self.syncProtocolVersion else {
            return .incompatible("同步协议不兼容，请将电脑端和移动端都升级到 2.4.0")
        }

        let serverId = json["serverId"] as? String
        let schemaVersion = json["schemaVersion"] as? String

        return .reachable(
            serverId: serverId ?? "unknown",
            schemaVersion: schemaVersion ?? "unknown"
        )
    }

    // MARK: - Bootstrap

    func fetchBootstrap() async -> ServerBootstrapResult {
        guard let baseURL = getServerBaseURL() else {
            return .notConfigured()
        }

        let bootstrapURL = baseURL.appendingPathComponent("api/v1/bootstrap")
        var request = URLRequest(url: bootstrapURL)
        request.httpMethod = "GET"
        authorizeDesktopRequest(&request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            return .unreachable(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            return .unreachable("HTTP status \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .incompatible("JSON 解析失败")
        }

        guard let ok = json["ok"] as? Bool, ok == true,
              let dataDict = json["data"] as? [String: Any] else {
            return .incompatible("响应结构不匹配")
        }

        guard let server = dataDict["server"] as? [String: Any],
              let service = server["service"] as? String,
              Self.isCompatibleServiceName(service) else {
            return .incompatible("server.service 不匹配")
        }

        let serverId = server["serverId"] as? String ?? "unknown"
        let schemaVersion = server["schemaVersion"] as? String ?? "unknown"
        let apiVersion = server["apiVersion"] as? String ?? "unknown"

        let defaults = dataDict["defaults"] as? [String: Any]
        let currentUserId = defaults?["currentUserId"] as? String

        let counts = (dataDict["counts"] as? [String: Int]) ?? [:]

        return .success(
            serverId: serverId,
            schemaVersion: schemaVersion,
            apiVersion: apiVersion,
            currentUserId: currentUserId ?? "unknown",
            counts: counts
        )
    }

    private static func isCompatibleServiceName(_ service: String) -> Bool {
        service == AppBrand.serverServiceName || service == AppBrand.legacyServerServiceName
    }

    // MARK: - Sync API Methods

    func fetchTasks() async throws -> [ServerTaskDTO] {
        try await getList("/api/v1/tasks?includeDeleted=1")
    }

    func fetchModules() async throws -> [ServerModuleDTO] {
        try await getList("/api/v1/modules")
    }

    func fetchSpaces() async throws -> [ServerSpaceDTO] {
        try await getList("/api/v1/spaces")
    }

    func fetchSpaceModules() async throws -> [ServerSpaceModuleDTO] {
        try await getList("/api/v1/space-modules")
    }

    func fetchDailyFocusPlacements() async throws -> [DailyTaskPlacement] {
        try await getList("/api/v1/daily-task-placements")
            .compactMap { (dto: ServerDailyPlacementDTO) in dto.toDailyTaskPlacement() }
    }

    func fetchWorkspaceSnapshot() async throws -> ServerWorkspaceSnapshot {
        async let tasks = fetchTasks()
        async let spaces = fetchSpaces()
        async let spaceModules = fetchSpaceModules()
        async let dailyFocusPlacements = fetchDailyFocusPlacements()
        let resolved = try await (tasks, spaces, spaceModules, dailyFocusPlacements)
        return ServerWorkspaceSnapshot(
            tasks: resolved.0,
            spaces: resolved.1,
            spaceModules: resolved.2,
            dailyFocusPlacements: resolved.3
        )
    }

    @discardableResult
    func pushDailyFocusMutation(_ mutation: DailyFocusMutation) async throws -> ServerDailyPlacementDTO? {
        switch mutation.operation {
        case .add:
            guard let placement = mutation.placement else { return nil }
            struct Body: Encodable { let id: String; let date: String; let task_id: String }
            let result: APIResponse<ServerDailyPlacementDTO> = try await syncPost(
                "/api/v1/daily-task-placements",
                body: Body(id: placement.id, date: placement.date, task_id: placement.taskId)
            )
            return result.data
        case .remove:
            guard let id = mutation.placement?.id else { return nil }
            let _: APIResponse<ServerDailyPlacementDTO> = try await syncDelete("/api/v1/daily-task-placements/\(id)")
        case .reorder:
            guard let date = mutation.date, !mutation.orderItems.isEmpty else { return nil }
            struct Item: Encodable { let id: String; let sort_order: Int }
            struct Body: Encodable { let date: String; let items: [Item] }
            let body = Body(date: date, items: mutation.orderItems.map { Item(id: $0.id, sort_order: $0.sortOrder) })
            let _: APIResponse<[String: String]> = try await syncPatch("/api/v1/daily-task-placements/reorder", body: body)
        }
        return nil
    }

    /// Replays durable Daily Focus mutations FIFO. A failed request leaves that
    /// mutation and everything after it intact for a later retry.
    @discardableResult
    func flushPendingDailyFocusMutations() async throws -> Int {
        var flushed = 0
        for mutation in DailyFocusMutationQueue.load() {
            let accepted = try await pushDailyFocusMutation(mutation)
            if let localID = mutation.placement?.id, let accepted, localID != accepted.id {
                DailyFocusMutationQueue.remapPlacementID(from: localID, to: accepted.id)
            }
            DailyFocusMutationQueue.remove(id: mutation.id)
            flushed += 1
        }
        return flushed
    }

    func listDevices() async throws -> [ServerDeviceDTO] {
        try await getList("/api/v1/devices")
    }

    func removeDevice(id: String) async throws {
        let _: APIResponse<[String: String]> = try await syncDelete("/api/v1/devices/\(id)")
    }

    func generatePairing(serverURL: String) async throws -> PairingGenerateResult {
        let body = ["serverURL": serverURL]
        let result: APIResponse<PairingGenerateResult> = try await syncPost("/api/v1/pairing/generate", body: body)
        guard let data = result.data else {
            throw ServerConnectionError.invalidURL("pairing response missing data")
        }
        return data
    }

    func pushWorkspace(
        tasks: [PlannerTask],
        spaces: [ProjectRecord],
        spaceModules: [SpaceModuleRecord],
        deviceId: String
    ) async throws -> SyncPushResultDTO {
        let dtos = tasks.map { ServerTaskDTO.from($0) }
        let request = WorkspaceSyncRequest(
            tasks: dtos,
            spaces: spaces.map(ServerSpaceDTO.from),
            spaceModules: spaceModules.map(ServerSpaceModuleDTO.from),
            deviceId: deviceId,
            userId: "local_user",
            platform: "macos",
            syncProtocolVersion: Self.syncProtocolVersion
        )
        let result: APIResponse<SyncPushResultDTO> = try await syncPost("/api/v1/sync/push", body: request)
        guard let data = result.data else {
            throw ServerConnectionError.invalidURL("sync push response missing data")
        }
        return data
    }

    func pushTasks(_ tasks: [PlannerTask], deviceId: String) async throws -> SyncPushResultDTO {
        try await pushWorkspace(tasks: tasks, spaces: [], spaceModules: [], deviceId: deviceId)
    }

    func fetchChanges(since: Date) async throws -> [ServerTaskDTO] {
        let iso = ISO8601DateFormatter().string(from: since)
        let result: APIResponse<SyncChangesResultDTO> = try await syncGet(
            "/api/v1/sync/changes?since=\(iso)&syncProtocolVersion=\(Self.syncProtocolVersion)"
        )
        guard let data = result.data else {
            throw ServerConnectionError.invalidURL("sync changes response missing data")
        }
        return data.tasks
    }

    func fetchSyncStatus() async throws -> SyncStatusResultDTO {
        let result: APIResponse<SyncStatusResultDTO> = try await syncGet("/api/v1/sync/status")
        guard let data = result.data else {
            throw ServerConnectionError.invalidURL("sync status response missing data")
        }
        return data
    }

    // MARK: - HTTP helpers

    private func syncGet<T: Codable>(_ path: String) async throws -> APIResponse<T> {
        guard let baseURL = getServerBaseURL() else {
            throw ServerConnectionError.invalidURL("not configured")
        }
        let url = urlFromPath(path, baseURL: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        return try await syncPerform(request)
    }

    private func getList<T: Codable>(_ path: String) async throws -> [T] {
        let response: APIResponse<[T]> = try await syncGet(path)
        guard let data = response.data else {
            throw ServerConnectionError.invalidURL("\(path) response missing data")
        }
        return data
    }

    private func syncPost<T: Codable>(_ path: String, body: some Encodable) async throws -> APIResponse<T> {
        guard let baseURL = getServerBaseURL() else {
            throw ServerConnectionError.invalidURL("not configured")
        }
        let url = urlFromPath(path, baseURL: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(body)
        return try await syncPerform(request)
    }

    private func syncPatch<T: Codable>(_ path: String, body: some Encodable) async throws -> APIResponse<T> {
        guard let baseURL = getServerBaseURL() else { throw ServerConnectionError.invalidURL("not configured") }
        var request = URLRequest(url: urlFromPath(path, baseURL: baseURL))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await syncPerform(request)
    }

    private func syncPostData<T: Codable>(_ path: String, body: Data) async throws -> APIResponse<T> {
        guard let baseURL = getServerBaseURL() else {
            throw ServerConnectionError.invalidURL("not configured")
        }
        let url = urlFromPath(path, baseURL: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await syncPerform(request)
    }

    private func syncDelete<T: Codable>(_ path: String) async throws -> APIResponse<T> {
        guard let baseURL = getServerBaseURL() else {
            throw ServerConnectionError.invalidURL("not configured")
        }
        let url = urlFromPath(path, baseURL: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        return try await syncPerform(request)
    }

    private func urlFromPath(_ path: String, baseURL: URL) -> URL {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appendingPathComponent(trimmed)
    }

    private func syncPerform<T: Codable>(_ originalRequest: URLRequest) async throws -> APIResponse<T> {
        var request = originalRequest
        authorizeDesktopRequest(&request)
        let (data, response) = try await urlSession.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ServerConnectionError.invalidURL("Not an HTTP response")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ServerConnectionError.invalidURL("HTTP \(httpResponse.statusCode): \(body)")
        }

        let decoder = JSONDecoder()
        return try decoder.decode(APIResponse<T>.self, from: data)
    }

    private func authorizeDesktopRequest(_ request: inout URLRequest) {
        guard let host = request.url?.host?.lowercased(),
              host == "127.0.0.1" || host == "localhost" || host == "::1",
              let token = Self.desktopInstanceToken() else { return }
        request.setValue(token, forHTTPHeaderField: "X-Seqra-Desktop-Token")
    }

    private static func desktopInstanceToken() -> String? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let url = base
            .appendingPathComponent(AppBrand.nameEN, isDirectory: true)
            .appendingPathComponent("security", isDirectory: true)
            .appendingPathComponent("desktop-token")
        return try? String(contentsOf: url, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum ServerConnectionError: LocalizedError {
    case invalidURL(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let raw):
            return "无效的服务器地址: \(raw)"
        }
    }
}
