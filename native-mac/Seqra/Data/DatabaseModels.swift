import Foundation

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
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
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

    init(task: PlannerTask, createdAt: Date = Date(), updatedAt: Date = Date()) {
        id = task.id
        title = task.title
        description = task.note
        module = task.module
        status = task.status
        priority = task.priority
        noteColor = task.noteColor
        ownerID = "local_user"
        ownerName = task.owner
        projectID = nil
        startDate = task.start
        dueDate = task.end
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        deletedAt = task.deletedAt
        version = task.version
        lastModifiedBy = task.lastModifiedBy
        syncStatus = task.syncStatus
        sortOrder = task.order
    }

    var plannerTask: PlannerTask {
        PlannerTask(
            id: id,
            title: title,
            module: module,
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
            lastModifiedBy: lastModifiedBy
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
    var module: String
    var status: String
    var priority: String
    var note_color: String
    var owner_id: String
    var owner_name: String
    var project_id: String?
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
}

struct SyncPushItemDTO: Codable {
    var id: String
    var status: String?
    var version: Int?
    var reason: String?
    var clientVersion: Int?
    var serverVersion: Int?
}

struct SyncChangesResultDTO: Codable {
    var since: String
    var until: String
    var tasks: [ServerTaskDTO]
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
    private static func makeTimestampFormatter() -> ISO8601DateFormatter {
        ISO8601DateFormatter()
    }

    private static func parseDay(_ value: String) -> Date? {
        if let day = DateFormatter.plannerDay.date(from: value) {
            return day
        }
        return makeTimestampFormatter().date(from: value)
    }

    private static func dayString(from date: Date) -> String {
        DateFormatter.plannerDay.string(from: date)
    }

    func toPlannerTask() -> PlannerTask {
        let timestampFormatter = Self.makeTimestampFormatter()
        return PlannerTask(
            id: UUID(uuidString: id) ?? UUID(),
            title: title,
            module: module,
            owner: owner_name,
            start: Self.parseDay(start_date) ?? Date(),
            end: Self.parseDay(due_date) ?? Date(),
            createdAt: created_at.flatMap { timestampFormatter.date(from: $0) } ?? Date(),
            order: sort_order,
            priority: TaskPriority(rawValue: priority) ?? .medium,
            status: TaskStatus(rawValue: status) ?? .todo,
            noteColor: NoteColor(rawValue: note_color) ?? .paper,
            note: description ?? "",
            deletedAt: deleted_at.flatMap { timestampFormatter.date(from: $0) },
            updatedAt: timestampFormatter.date(from: updated_at) ?? Date(),
            version: version,
            syncStatus: SyncStatus(rawValue: sync_status) ?? .synced,
            lastModifiedBy: last_modified_by ?? "local_user"
        )
    }

    static func from(_ task: PlannerTask) -> ServerTaskDTO {
        let timestampFormatter = makeTimestampFormatter()
        return ServerTaskDTO(
            id: task.id.uuidString,
            title: task.title,
            description: task.note,
            module: task.module,
            status: task.status.rawValue,
            priority: task.priority.rawValue,
            note_color: task.noteColor.rawValue,
            owner_id: "local_user",
            owner_name: task.owner,
            project_id: nil,
            start_date: dayString(from: task.start),
            due_date: dayString(from: task.end),
            created_at: timestampFormatter.string(from: task.createdAt),
            updated_at: timestampFormatter.string(from: task.updatedAt),
            deleted_at: task.deletedAt.map { timestampFormatter.string(from: $0) },
            version: task.version,
            last_modified_by: task.lastModifiedBy,
            sync_status: task.syncStatus.rawValue,
            sort_order: task.order
        )
    }
}
