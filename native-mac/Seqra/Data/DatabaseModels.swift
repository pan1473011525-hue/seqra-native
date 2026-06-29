import Foundation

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
        version = 1
        lastModifiedBy = "local_user"
        syncStatus = .synced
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
            deletedAt: deletedAt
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
