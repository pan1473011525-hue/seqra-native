import Foundation
import SwiftUI

enum PlannerViewMode: String, CaseIterable, Identifiable {
    case week = "周"
    case month = "月"
    case quarter = "季度"
    case all = "全览"

    var id: String { rawValue }
}

enum PlannerQuickView: String, CaseIterable, Identifiable {
    case current = "当前周期"
    case incomplete = "未完成"
    case done = "已完成"
    case trash = "回收站"

    var id: String { rawValue }
}

enum TaskSortMode: String, CaseIterable, Identifiable {
    case manual
    case startDate = "createdAt"
    case dueDate
    case priority
    case status
    case owner

    var id: String { rawValue }

    var title: String {
        switch self {
        case .manual: return "默认"
        case .startDate: return "开始日期"
        case .dueDate: return "截止日期"
        case .priority: return "优先级"
        case .status: return "状态"
        case .owner: return "负责人"
        }
    }

    var helpText: String {
        switch self {
        case .manual: return "保持手动排列和拖拽顺序"
        case .startDate: return "按任务卡片的开始日期排序"
        case .dueDate: return "按任务结束日期排序"
        case .priority: return "按高、中、低优先级排序"
        case .status: return "按任务推进状态排序"
        case .owner: return "按负责人名称排序"
        }
    }
}

enum TaskSortDirection: String, CaseIterable, Identifiable {
    case ascending
    case descending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ascending: return "正序"
        case .descending: return "倒序"
        }
    }

    var systemImage: String {
        switch self {
        case .ascending: return "arrow.up"
        case .descending: return "arrow.down"
        }
    }
}

enum TaskPriority: String, CaseIterable, Codable, Identifiable {
    case high = "高"
    case medium = "中"
    case low = "低"

    var id: String { rawValue }
}

enum TaskStatus: String, CaseIterable, Codable, Identifiable {
    case todo = "待开始"
    case planning = "规划中"
    case active = "推进中"
    case done = "已完成"

    var id: String { rawValue }
}

/// 任务页和数据页使用的展示状态。逾期是由截止日期派生出来的状态，
/// 不写入 TaskStatus，也不提供给用户手动选择。
enum TaskDisplayStatus: String, CaseIterable, Identifiable, Hashable {
    case overdue = "已逾期"
    case planning = "规划中"
    case active = "推进中"
    case todo = "待开始"
    case done = "已完成"

    var id: String { rawValue }
}

enum NoteColor: String, CaseIterable, Codable, Identifiable {
    case sage
    case sky
    case lavender
    case wheat
    case peach
    case paper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sage: return "月雾青"
        case .sky: return "冷湖蓝"
        case .lavender: return "薄藤紫"
        case .wheat: return "烛金琥珀"
        case .peach: return "樱雾粉"
        case .paper: return "雾钢蓝"
        }
    }

    var background: Color {
        switch self {
        case .sage: return Color(red: 0.91, green: 0.98, blue: 0.95)
        case .sky: return Color(red: 0.90, green: 0.97, blue: 1.00)
        case .lavender: return Color(red: 0.95, green: 0.93, blue: 1.00)
        case .wheat: return Color(red: 1.00, green: 0.96, blue: 0.88)
        case .peach: return Color(red: 1.00, green: 0.92, blue: 0.95)
        case .paper: return Color(red: 0.93, green: 0.96, blue: 0.98)
        }
    }

    var accent: Color {
        switch self {
        case .sage: return Color(red: 0.47, green: 0.78, blue: 0.63)
        case .sky: return Color(red: 0.44, green: 0.72, blue: 0.87)
        case .lavender: return Color(red: 0.66, green: 0.60, blue: 0.91)
        case .wheat: return Color(red: 0.88, green: 0.68, blue: 0.44)
        case .peach: return Color(red: 0.87, green: 0.56, blue: 0.64)
        case .paper: return Color(red: 0.56, green: 0.63, blue: 0.71)
        }
    }

    var signal: Color {
        switch self {
        case .sage: return Color(red: 0.47, green: 0.78, blue: 0.63)
        case .sky: return Color(red: 0.44, green: 0.72, blue: 0.87)
        case .lavender: return Color(red: 0.66, green: 0.60, blue: 0.91)
        case .wheat: return Color(red: 0.88, green: 0.68, blue: 0.44)
        case .peach: return Color(red: 0.87, green: 0.56, blue: 0.64)
        case .paper: return Color(red: 0.56, green: 0.63, blue: 0.71)
        }
    }
}

struct PlannerTask: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var owner: String
    var start: Date
    var end: Date
    var createdAt: Date
    var order: Double
    var priority: TaskPriority
    var status: TaskStatus
    var noteColor: NoteColor
    var note: String
    var deletedAt: Date?
    var updatedAt: Date
    var version: Int
    var syncStatus: SyncStatus
    var lastModifiedBy: String
    /// Product-level Space root. Persisted as tasks.project_id.
    var spaceID: UUID?
    /// One-level Space Module relation. Persisted as tasks.space_module_id.
    var spaceModuleID: UUID?
    /// Cycle relation. Persisted as tasks.cycle_id.
    var cycleID: UUID?
    /// A Task Step is represented by a child Task pointing at its parent.
    var parentTaskID: UUID?
    /// Stable sibling order for Task Steps.
    var stepOrder: Double
    /// 子任务开始推进的时间点。仅由子任务状态进入推进中或首次完成时自动记录。
    var startedAt: Date?
    /// 子任务完成的时间点。仅由子任务进入已完成时自动记录。
    var completedAt: Date?

    var isDeleted: Bool { deletedAt != nil }

    /// 已逾期是展示层派生状态，已完成任务永远不算逾期。
    var isOverdue: Bool { status != .done && end.startOfDay < Date().startOfDay }

    var displayStatus: TaskDisplayStatus {
        if isOverdue { return .overdue }
        switch status {
        case .todo: return .todo
        case .planning: return .planning
        case .active: return .active
        case .done: return .done
        }
    }

    /// 根据开始/完成节点计算实际耗时。未完成但已开始的子任务显示当前累计时长。
    var actualDurationMinutes: Int? {
        guard let startedAt else { return nil }
        let end = completedAt ?? Date()
        return max(0, Int((end.timeIntervalSince(startedAt) / 60).rounded()))
    }

    init(
        id: UUID,
        title: String,
        owner: String,
        start: Date,
        end: Date,
        createdAt: Date = Date(),
        order: Double,
        priority: TaskPriority,
        status: TaskStatus,
        noteColor: NoteColor,
        note: String,
        deletedAt: Date?,
        updatedAt: Date = Date(),
        version: Int = 1,
        syncStatus: SyncStatus = .synced,
        lastModifiedBy: String = "local_user",
        spaceID: UUID? = nil,
        spaceModuleID: UUID? = nil,
        cycleID: UUID? = nil,
        parentTaskID: UUID? = nil,
        stepOrder: Double = 0,
        startedAt: Date? = nil,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.owner = owner
        self.start = start
        self.end = end
        self.createdAt = createdAt
        self.order = order
        self.priority = priority
        self.status = status
        self.noteColor = noteColor
        self.note = note
        self.deletedAt = deletedAt
        self.updatedAt = updatedAt
        self.version = version
        self.syncStatus = syncStatus
        self.lastModifiedBy = lastModifiedBy
        self.spaceID = spaceID
        self.spaceModuleID = spaceModuleID
        self.cycleID = cycleID
        self.parentTaskID = parentTaskID
        self.stepOrder = stepOrder
        self.startedAt = startedAt
        self.completedAt = completedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case owner
        case start
        case end
        case createdAt
        case order
        case priority
        case status
        case noteColor
        case note
        case deletedAt
        case updatedAt
        case version
        case syncStatus
        case lastModifiedBy
        case spaceID
        case spaceModuleID
        case cycleID
        case parentTaskID
        case stepOrder
        case startedAt
        case completedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        owner = try container.decode(String.self, forKey: .owner)
        start = try container.decode(Date.self, forKey: .start)
        end = try container.decode(Date.self, forKey: .end)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? start
        order = try container.decode(Double.self, forKey: .order)
        priority = try container.decode(TaskPriority.self, forKey: .priority)
        status = try container.decode(TaskStatus.self, forKey: .status)
        noteColor = try container.decode(NoteColor.self, forKey: .noteColor)
        note = try container.decode(String.self, forKey: .note)
        deletedAt = try container.decodeIfPresent(Date.self, forKey: .deletedAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        syncStatus = try container.decodeIfPresent(SyncStatus.self, forKey: .syncStatus) ?? .synced
        lastModifiedBy = try container.decodeIfPresent(String.self, forKey: .lastModifiedBy) ?? "local_user"
        spaceID = try container.decodeIfPresent(UUID.self, forKey: .spaceID)
        spaceModuleID = try container.decodeIfPresent(UUID.self, forKey: .spaceModuleID)
        cycleID = try container.decodeIfPresent(UUID.self, forKey: .cycleID)
        parentTaskID = try container.decodeIfPresent(UUID.self, forKey: .parentTaskID)
        stepOrder = try container.decodeIfPresent(Double.self, forKey: .stepOrder) ?? 0
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
    }
}

struct PlannerData: Codable {
    var tasks: [PlannerTask]
}

// MARK: - Seqra 2.0 Core Models

/// Product-level Space. Mirrors ProjectRecord for the UI layer.
struct Space: Identifiable, Equatable, Codable {
    var id: UUID
    var name: String
    var icon: String?
    var color: String?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
}

/// Space Module for task categorization within a Space.
struct SpaceModule: Identifiable, Equatable, Codable {
    var id: UUID
    var spaceID: UUID
    var name: String
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
}

/// A time-boxed execution cycle within a Space.
struct Cycle: Identifiable, Equatable, Codable {
    enum CycleType: String, Codable, CaseIterable, Identifiable {
        case week
        case month
        case quarter

        var id: String { rawValue }
    }

    var id: UUID
    var spaceID: UUID
    var type: CycleType
    var startDate: Date
    var endDate: Date
    var createdAt: Date
    var updatedAt: Date
}

extension Calendar {
    static var planner: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = .current
        return calendar
    }
}

extension Date {
    var startOfDay: Date {
        Calendar.planner.startOfDay(for: self)
    }
}

extension DateFormatter {
    static let plannerDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static let plannerShortDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yy-M-d"
        return formatter
    }()

    static let plannerShortDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M/d HH:mm"
        return formatter
    }()
}
