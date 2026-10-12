import Foundation

/// One immutable, thread-safe wire format for Node, iOS and SQLite. Parse both
/// historical whole-second values and server timestamps containing milliseconds.
@MainActor
enum SyncTimestamp {
    enum ParseError: LocalizedError, Sendable {
        case invalid(String)

        nonisolated var errorDescription: String? {
            switch self {
            case .invalid(let field): return "同步数据中的日期格式无效（\(field)），已停止导入，请检查来源数据。"
            }
        }
    }

    nonisolated private static let fractional = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, includingFractionalSeconds: true)
    nonisolated private static let whole = Date.ISO8601FormatStyle(timeZoneSeparator: .colon)

    nonisolated static func string(from date: Date) -> String {
        fractional.format(date)
    }

    nonisolated static func date(from value: String, field: String) throws -> Date {
        do { return try fractional.parse(value) }
        catch {
            do { return try whole.parse(value) }
            catch {
                NSLog("[Timestamp] Invalid timestamp for %@", field)
                throw ParseError.invalid(field)
            }
        }
    }

    nonisolated static func optionalDate(from value: String?, field: String) throws -> Date? {
        try value.map { try date(from: $0, field: field) }
    }

    nonisolated static func dayOrTimestamp(from value: String, field: String) throws -> Date {
        if value.count == 10, let day = DateFormatter.plannerDay.date(from: value),
           DateFormatter.plannerDay.string(from: day) == value {
            return day
        }
        return try date(from: value, field: field)
    }
}

// MARK: - Daily Board Models

struct DailyTaskPlacement: Codable, Identifiable, Equatable {
    var id: String
    var date: String
    var taskId: String
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    var isDeleted: Bool { deletedAt != nil }

    init(id: String = UUID().uuidString,
         date: String,
         taskId: String,
         sortOrder: Int = 0,
         createdAt: Date = Date(),
         updatedAt: Date = Date(),
         deletedAt: Date? = nil) {
        self.id = id
        self.date = date
        self.taskId = taskId
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

struct DailyTaskItem: Identifiable, Equatable {
    var id: String { placement.id }
    var placement: DailyTaskPlacement
    var task: PlannerTask
}

/// Persistent mutation intent for Daily Focus. The relation remains independent
/// from Task and is safely replayed after an offline session.
struct DailyFocusMutation: Codable, Identifiable, Equatable {
    enum Operation: String, Codable { case add, remove, reorder }
    struct OrderItem: Codable, Equatable { var id: String; var sortOrder: Int }

    var id: UUID = UUID()
    var operation: Operation
    var placement: DailyTaskPlacement?
    var date: String?
    var orderItems: [OrderItem] = []
}

enum DailyFocusMutationQueue {
    private static let key = "seqra.dailyFocus.mutations"

    static func load() -> [DailyFocusMutation] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([DailyFocusMutation].self, from: data)) ?? []
    }

    static func enqueue(_ mutation: DailyFocusMutation) {
        var mutations = load()
        if mutation.operation == .reorder, let date = mutation.date {
            mutations.removeAll { $0.operation == .reorder && $0.date == date }
        }
        mutations.append(mutation)
        save(mutations)
    }

    static func remove(id: UUID) { save(load().filter { $0.id != id }) }

    /// The server deduplicates a Daily Focus by date+task and may return an
    /// existing placement created on another device. Rewrite pending mutations
    /// before replaying their later reorder/delete operation.
    static func remapPlacementID(from oldID: String, to newID: String) {
        guard oldID != newID else { return }
        var mutations = load()
        for index in mutations.indices {
            if mutations[index].placement?.id == oldID {
                mutations[index].placement?.id = newID
            }
            mutations[index].orderItems = mutations[index].orderItems.map { item in
                item.id == oldID ? DailyFocusMutation.OrderItem(id: newID, sortOrder: item.sortOrder) : item
            }
        }
        save(mutations)
    }

    private static func save(_ mutations: [DailyFocusMutation]) {
        guard let data = try? JSONEncoder().encode(mutations) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

enum SyncStatus: String, Codable, CaseIterable, Identifiable {
    case synced
    case pendingCreate = "pending_create"
    case pendingUpdate = "pending_update"
    case pendingDelete = "pending_delete"
    case conflict

    var id: String { rawValue }
}

struct UserRecord: Codable, Identifiable, Equatable {
    var id: String
    var displayName: String
    var createdAt: Date
    var updatedAt: Date
}

struct ProjectRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var description: String?
    /// Space 显示颜色（hex 字符串，如 "#7C6CF0"）；nil 时由 UI 循环取色。
    var color: String? = nil
    /// SF Symbol 名称；旧空间为空时回退 folder，保证升级后仍可识别。
    var icon: String = "folder"
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    /// Last server-issued optimistic-lock token; local edits never increment it.
    var version: Int = 1
}

/// Product name: Space. The physical SQLite table remains projects for data continuity.
struct SpaceModuleRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var spaceID: UUID
    var name: String
    var sortOrder: Double
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    /// Last server-issued optimistic-lock token; local edits never increment it.
    var version: Int = 1
}

// Older local encodings predate the server revision field. Their initial token
// remains 1, matching the SQLite migration default and server-created records.
extension ProjectRecord {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        description = try values.decodeIfPresent(String.self, forKey: .description)
        color = try values.decodeIfPresent(String.self, forKey: .color)
        icon = try values.decodeIfPresent(String.self, forKey: .icon) ?? "folder"
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
        deletedAt = try values.decodeIfPresent(Date.self, forKey: .deletedAt)
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
    }
}

extension SpaceModuleRecord {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        spaceID = try values.decode(UUID.self, forKey: .spaceID)
        name = try values.decode(String.self, forKey: .name)
        sortOrder = try values.decode(Double.self, forKey: .sortOrder)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
        deletedAt = try values.decodeIfPresent(Date.self, forKey: .deletedAt)
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
    }
}

struct CycleRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var spaceID: UUID
    var type: String
    var startDate: Date
    var endDate: Date
    var createdAt: Date
    var updatedAt: Date
}

struct ScheduleItemRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var description: String
    var module: String
    var status: TaskStatus
    var priority: TaskPriority
    var noteColor: NoteColor
    var ownerID: String
    var ownerName: String
    var projectID: UUID?
    var startDate: Date
    var dueDate: Date
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var version: Int
    var lastModifiedBy: String
    var syncStatus: SyncStatus
    var sortOrder: Double
    var spaceModuleID: UUID?
    var parentTaskID: UUID?
    var stepOrder: Double
    var startedAt: Date?
    var completedAt: Date?

    init(task: PlannerTask, createdAt: Date = Date(), updatedAt: Date = Date()) {
        id = task.id
        title = task.title
        description = task.note
        module = ""
        status = task.status
        priority = task.priority
        noteColor = task.noteColor
        ownerID = "local_user"
        ownerName = task.owner
        projectID = task.spaceID
        startDate = task.start
        dueDate = task.end
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        deletedAt = task.deletedAt
        version = task.version
        lastModifiedBy = task.lastModifiedBy
        syncStatus = task.syncStatus
        sortOrder = task.order
        spaceModuleID = task.spaceModuleID
        parentTaskID = task.parentTaskID
        stepOrder = task.stepOrder
        startedAt = task.startedAt
        completedAt = task.completedAt
    }

    var plannerTask: PlannerTask {
        PlannerTask(
            id: id,
            title: title,
            owner: ownerName,
            start: startDate,
            end: dueDate,
            createdAt: createdAt,
            order: sortOrder,
            priority: priority,
            status: status,
            noteColor: noteColor,
            note: description,
            deletedAt: deletedAt,
            updatedAt: updatedAt,
            version: version,
            syncStatus: syncStatus,
            lastModifiedBy: lastModifiedBy,
            spaceID: projectID,
            spaceModuleID: spaceModuleID,
            parentTaskID: parentTaskID,
            stepOrder: stepOrder,
            startedAt: startedAt,
            completedAt: completedAt
        )
    }
}

struct SyncStateRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var entityType: String
    var entityID: String
    var localVersion: Int
    var remoteVersion: Int?
    var syncStatus: SyncStatus
    var lastSyncedAt: Date?
    var lastError: String?
    var updatedAt: Date
}

// MARK: - Server API DTOs

struct ServerTaskDTO: Codable {
    var id: String
    var title: String
    var description: String?
    var status: String
    var priority: String
    var note_color: String
    var owner_id: String
    var owner_name: String
    var project_id: String?
    var projectId: String?
    var space_id: String?
    var spaceId: String?
    var space_module_id: String?
    var spaceModuleId: String?
    var cycle_id: String?
    var parent_task_id: String?
    var step_order: Double?
    var started_at: String?
    var completed_at: String?
    var start_date: String
    var due_date: String
    var created_at: String?
    var updated_at: String
    var deleted_at: String?
    var version: Int
    var last_modified_by: String?
    var sync_status: String
    var sort_order: Double
}

struct ServerModuleDTO: Codable {
    var id: String
    var name: String
    var sort_order: Double
    var created_at: String?
    var updated_at: String?
}

struct ServerDailyPlacementDTO: Codable {
    var id: String
    var date: String
    var task_id: String
    var sort_order: Int
    var created_at: String
    var updated_at: String
    var deleted_at: String?

    func toDailyTaskPlacement() throws -> DailyTaskPlacement? {
        guard !id.isEmpty, !date.isEmpty, !task_id.isEmpty else { return nil }
        let createdAt = try SyncTimestamp.date(from: created_at, field: "dailyPlacement.created_at")
        let updatedAt = try SyncTimestamp.date(from: updated_at, field: "dailyPlacement.updated_at")
        return DailyTaskPlacement(
            id: id,
            date: date,
            taskId: task_id,
            sortOrder: sort_order,
            createdAt: createdAt,
            updatedAt: updatedAt,
            deletedAt: try SyncTimestamp.optionalDate(from: deleted_at, field: "dailyPlacement.deleted_at")
        )
    }
}

struct ServerSpaceDTO: Codable {
    var id: String
    var name: String
    var description: String?
    var icon: String?
    var created_at: String?
    var updated_at: String?
    var deleted_at: String?
    var version: Int?

    static func from(_ space: ProjectRecord) -> ServerSpaceDTO {
        return ServerSpaceDTO(
            id: space.id.uuidString,
            name: space.name,
            description: space.description,
            icon: space.icon,
            created_at: SyncTimestamp.string(from: space.createdAt),
            updated_at: SyncTimestamp.string(from: space.updatedAt),
            deleted_at: space.deletedAt.map { SyncTimestamp.string(from: $0) },
            version: space.version
        )
    }
}

struct ServerSpaceModuleDTO: Codable {
    var id: String
    var project_id: String
    var name: String
    var sort_order: Double
    var created_at: String?
    var updated_at: String?
    var deleted_at: String?
    var version: Int?

    static func from(_ module: SpaceModuleRecord) -> ServerSpaceModuleDTO {
        return ServerSpaceModuleDTO(
            id: module.id.uuidString,
            project_id: module.spaceID.uuidString,
            name: module.name,
            sort_order: module.sortOrder,
            created_at: SyncTimestamp.string(from: module.createdAt),
            updated_at: SyncTimestamp.string(from: module.updatedAt),
            deleted_at: module.deletedAt.map { SyncTimestamp.string(from: $0) },
            version: module.version
        )
    }
}

struct ServerDeviceDTO: Codable {
    var id: String
    var user_id: String?
    var device_name: String
    var platform: String
    var last_seen_at: String?
    var created_at: String?
}

struct PairingGenerateResult: Codable {
    var pairingCode: String
    var serverURL: String
    var qrPayload: String
    var expiresAt: String
}

struct SyncPushResultDTO: Codable {
    var accepted: [SyncPushItemDTO]
    var rejected: [SyncPushItemDTO]
    var spaceAccepted: [SyncPushEntityDTO]? = nil
    var spaceRejected: [SyncPushEntityDTO]? = nil
    var moduleAccepted: [SyncPushEntityDTO]? = nil
    var moduleRejected: [SyncPushEntityDTO]? = nil

    var rejectionSummary: String? {
        let counts = [(rejected.count, "任务"), (spaceRejected?.count ?? 0, "空间"), (moduleRejected?.count ?? 0, "分支")]
        let details = counts.filter { $0.0 > 0 }.map { "\($0.0) 项\($0.1)" }
        return details.isEmpty ? nil : "同步未接受 " + details.joined(separator: "、") + "；本地修改已保留，请检查版本冲突或数据内容后重试。"
    }
}

/// Value-only wire data crosses the network task boundary without shared state.
struct SyncPushEntityDTO: Codable, Sendable {
    var id: String?
    var version: Int?
    var reason: String? = nil
    var clientVersion: Int? = nil
    var serverVersion: Int? = nil
}

struct SyncPushItemDTO: Codable {
    var id: String
    var status: String?
    var version: Int?
    var reason: String?
    var clientVersion: Int?
    var serverVersion: Int?
    var task: ServerTaskDTO?
}

struct SyncChangesResultDTO: Codable {
    var since: String
    var until: String
    var tasks: [ServerTaskDTO]
    var spaces: [ServerSpaceDTO]?
    var spaceModules: [ServerSpaceModuleDTO]?
}

struct SyncStatusResultDTO: Codable {
    var totalTasks: Int
    var totalSyncEvents: Int
    var lastSyncEvent: ServerSyncEventDTO?
}

struct ServerSyncEventDTO: Codable {
    var id: String
    var entity_type: String
    var entity_id: String
    var operation: String
    var created_at: String
}

struct APIResponse<T: Codable>: Codable {
    var ok: Bool
    var data: T?
    var count: Int?
}

extension ServerTaskDTO {
    private static func dayString(from date: Date) -> String {
        DateFormatter.plannerDay.string(from: date)
    }

    /// Only identity corruption is skipped. Invalid timestamps still abort the
    /// sync visibly rather than turning tombstones into live tasks.
    func toPlannerTaskSkippingInvalidID() throws -> PlannerTask? {
        guard UUID(uuidString: id) != nil else {
            NSLog("[SyncTasks] Skipping invalid task id: %@", id)
            return nil
        }
        return try toPlannerTask()
    }

    func toPlannerTask() throws -> PlannerTask {
        guard let taskID = UUID(uuidString: id) else {
            throw NSError(domain: "Seqra.Sync.Identity", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "服务器任务 ID 无效: \(id)"])
        }
        let updatedAt = try SyncTimestamp.date(from: updated_at, field: "task.updated_at")
        let resolvedSpaceID = project_id ?? projectId ?? space_id ?? spaceId
        let resolvedModuleID = space_module_id ?? spaceModuleId
        return PlannerTask(
            id: taskID,
            title: title,
            owner: owner_name,
            start: try SyncTimestamp.dayOrTimestamp(from: start_date, field: "task.start_date"),
            end: try SyncTimestamp.dayOrTimestamp(from: due_date, field: "task.due_date"),
            createdAt: try SyncTimestamp.optionalDate(from: created_at, field: "task.created_at") ?? updatedAt,
            order: sort_order,
            priority: TaskPriority(rawValue: priority) ?? .medium,
            status: TaskStatus(rawValue: status) ?? .todo,
            noteColor: NoteColor(rawValue: note_color) ?? .paper,
            note: description ?? "",
            deletedAt: try SyncTimestamp.optionalDate(from: deleted_at, field: "task.deleted_at"),
            updatedAt: updatedAt,
            version: version,
            syncStatus: SyncStatus(rawValue: sync_status) ?? .synced,
            lastModifiedBy: last_modified_by ?? "local_user",
            spaceID: resolvedSpaceID.flatMap(UUID.init(uuidString:)),
            spaceModuleID: resolvedModuleID.flatMap(UUID.init(uuidString:)),
            cycleID: cycle_id.flatMap(UUID.init(uuidString:)),
            parentTaskID: parent_task_id.flatMap(UUID.init(uuidString:)),
            stepOrder: step_order ?? 0,
            startedAt: try SyncTimestamp.optionalDate(from: started_at, field: "task.started_at"),
            completedAt: try SyncTimestamp.optionalDate(from: completed_at, field: "task.completed_at")
        )
    }

    static func from(_ task: PlannerTask) -> ServerTaskDTO {
        return ServerTaskDTO(
            id: task.id.uuidString,
            title: task.title,
            description: task.note,
            status: task.status.rawValue,
            priority: task.priority.rawValue,
            note_color: task.noteColor.rawValue,
            owner_id: "local_user",
            owner_name: task.owner,
            project_id: task.spaceID?.uuidString,
            projectId: nil,
            space_id: nil,
            spaceId: nil,
            space_module_id: task.spaceModuleID?.uuidString,
            spaceModuleId: nil,
            cycle_id: task.cycleID?.uuidString,
            parent_task_id: task.parentTaskID?.uuidString,
            step_order: task.stepOrder,
            started_at: task.startedAt.map { SyncTimestamp.string(from: $0) },
            completed_at: task.completedAt.map { SyncTimestamp.string(from: $0) },
            start_date: dayString(from: task.start),
            due_date: dayString(from: task.end),
            created_at: SyncTimestamp.string(from: task.createdAt),
            updated_at: SyncTimestamp.string(from: task.updatedAt),
            deleted_at: task.deletedAt.map { SyncTimestamp.string(from: $0) },
            version: task.version,
            last_modified_by: task.lastModifiedBy,
            sync_status: task.syncStatus.rawValue,
            sort_order: task.order
        )
    }
}

extension ServerSpaceDTO {
    func toProjectRecord() throws -> ProjectRecord? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        let updatedAt = try SyncTimestamp.date(from: updated_at ?? "", field: "space.updated_at")
        return ProjectRecord(
            id: uuid,
            name: name,
            description: description,
            icon: icon ?? "folder",
            createdAt: try SyncTimestamp.optionalDate(from: created_at, field: "space.created_at") ?? updatedAt,
            updatedAt: updatedAt,
            deletedAt: try SyncTimestamp.optionalDate(from: deleted_at, field: "space.deleted_at"),
            version: version ?? 1
        )
    }
}

extension ServerSpaceModuleDTO {
    func toSpaceModuleRecord() throws -> SpaceModuleRecord? {
        guard let uuid = UUID(uuidString: id), let parent = UUID(uuidString: project_id) else { return nil }
        let updatedAt = try SyncTimestamp.date(from: updated_at ?? "", field: "spaceModule.updated_at")
        return SpaceModuleRecord(
            id: uuid,
            spaceID: parent,
            name: name,
            sortOrder: sort_order,
            createdAt: try SyncTimestamp.optionalDate(from: created_at, field: "spaceModule.created_at") ?? updatedAt,
            updatedAt: updatedAt,
            deletedAt: try SyncTimestamp.optionalDate(from: deleted_at, field: "spaceModule.deleted_at"),
            version: version ?? 1
        )
    }
}
