import Foundation

// MARK: - Daily Board Models (iOS)

/// Placement of a task on the daily board for a given date.
/// Mirrors the Mac-side `daily_task_placements` schema.
/// Codable struct — not a SwiftData @Model to avoid auto-discovery migration issues.
/// Will be promoted to @Model when the migration path is resolved.
struct DailyTaskPlacement: Codable, Identifiable, Equatable {
    /// UUID string, matching Mac-side `id TEXT PRIMARY KEY`
    var id: String

    /// yyyy-MM-dd date string
    var date: String

    /// The referenced TaskItem's UUID string
    var taskId: String

    /// Display order within the date (lower = earlier)
    var sortOrder: Int

    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    var isDeleted: Bool { deletedAt != nil }

    init(
        id: String = UUID().uuidString,
        date: String,
        taskId: String,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.date = date
        self.taskId = taskId
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

// MARK: - Composite view model

/// A placement paired with its resolved TaskItem for UI display.
/// Not persisted — constructed on read.
struct DailyTaskItem: Identifiable, Equatable {
    var id: String { placement.id }
    let placement: DailyTaskPlacement
    let task: TaskItem
}
