import Foundation

enum ServerConnectionStatus: String {
    case notConfigured
    case reachable
    case unreachable
    case invalidURL
    case incompatible
}

struct ServerHealthResult {
    let status: ServerConnectionStatus
    let serverId: String?
    let schemaVersion: String?
    let message: String
    let checkedAt: Date

    static func notConfigured() -> ServerHealthResult {
        ServerHealthResult(
            status: .notConfigured,
            serverId: nil,
            schemaVersion: nil,
            message: "未配置服务器地址。",
            checkedAt: Date()
        )
    }

    static func invalidURL(_ detail: String) -> ServerHealthResult {
        ServerHealthResult(
            status: .invalidURL,
            serverId: nil,
            schemaVersion: nil,
            message: "服务器地址无效: \(detail)",
            checkedAt: Date()
        )
    }

    static func unreachable(_ detail: String) -> ServerHealthResult {
        ServerHealthResult(
            status: .unreachable,
            serverId: nil,
            schemaVersion: nil,
            message: "无法连接服务器: \(detail)",
            checkedAt: Date()
        )
    }

    static func incompatible(_ detail: String) -> ServerHealthResult {
        ServerHealthResult(
            status: .incompatible,
            serverId: nil,
            schemaVersion: nil,
            message: "服务器不兼容: \(detail)",
            checkedAt: Date()
        )
    }

    static func reachable(serverId: String, schemaVersion: String) -> ServerHealthResult {
        ServerHealthResult(
            status: .reachable,
            serverId: serverId,
            schemaVersion: schemaVersion,
            message: "连接成功 (serverId: \(serverId), schema: v\(schemaVersion))",
            checkedAt: Date()
        )
    }
}

struct ServerBootstrapResult {
    let status: ServerConnectionStatus
    let serverId: String?
    let schemaVersion: String?
    let apiVersion: String?
    let currentUserId: String?
    let counts: [String: Int]
    let message: String
    let checkedAt: Date

    static func notConfigured() -> ServerBootstrapResult {
        ServerBootstrapResult(
            status: .notConfigured,
            serverId: nil,
            schemaVersion: nil,
            apiVersion: nil,
            currentUserId: nil,
            counts: [:],
            message: "未配置服务器地址。",
            checkedAt: Date()
        )
    }

    static func invalidURL(_ detail: String) -> ServerBootstrapResult {
        ServerBootstrapResult(
            status: .invalidURL,
            serverId: nil,
            schemaVersion: nil,
            apiVersion: nil,
            currentUserId: nil,
            counts: [:],
            message: "服务器地址无效: \(detail)",
            checkedAt: Date()
        )
    }

    static func unreachable(_ detail: String) -> ServerBootstrapResult {
        ServerBootstrapResult(
            status: .unreachable,
            serverId: nil,
            schemaVersion: nil,
            apiVersion: nil,
            currentUserId: nil,
            counts: [:],
            message: "无法连接服务器: \(detail)",
            checkedAt: Date()
        )
    }

    static func incompatible(_ detail: String) -> ServerBootstrapResult {
        ServerBootstrapResult(
            status: .incompatible,
            serverId: nil,
            schemaVersion: nil,
            apiVersion: nil,
            currentUserId: nil,
            counts: [:],
            message: "服务器不兼容: \(detail)",
            checkedAt: Date()
        )
    }

    static func success(
        serverId: String,
        schemaVersion: String,
        apiVersion: String,
        currentUserId: String,
        counts: [String: Int]
    ) -> ServerBootstrapResult {
        ServerBootstrapResult(
            status: .reachable,
            serverId: serverId,
            schemaVersion: schemaVersion,
            apiVersion: apiVersion,
            currentUserId: currentUserId,
            counts: counts,
            message: "bootstrap 成功 (users: \(counts["users"] ?? 0), modules: \(counts["modules"] ?? 0))",
            checkedAt: Date()
        )
    }
}

/// Complete cross-device workspace snapshot. Device-local data such as
/// `task_folder_links`, canvas image paths, backups and UI preferences are
/// deliberately absent from this contract.
struct ServerWorkspaceSnapshot {
    let tasks: [ServerTaskDTO]
    let spaces: [ServerSpaceDTO]
    let spaceModules: [ServerSpaceModuleDTO]
    let dailyFocusPlacements: [DailyTaskPlacement]
}
