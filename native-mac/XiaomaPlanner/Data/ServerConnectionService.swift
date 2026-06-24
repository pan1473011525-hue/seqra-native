import Foundation

struct ServerConnectionService: @unchecked Sendable {
    private static let defaultsKey = AppBrand.serverDefaultsKey
    private let urlSession: URLSession
    private let defaults: UserDefaults

    init(urlSession: URLSession = .shared, defaults: UserDefaults = .standard) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        self.urlSession = URLSession(configuration: config)
        self.defaults = defaults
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
