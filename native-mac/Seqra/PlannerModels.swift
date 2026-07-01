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
    case module
    case owner

    var id: String { rawValue }

    var title: String {
        switch self {
        case .manual: return "默认"
        case .startDate: return "开始日期"
        case .dueDate: return "截止日期"
        case .priority: return "优先级"
        case .status: return "状态"
        case .module: return "模块"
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
        case .module: return "按任务模块名称排序"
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

    var color: Color {
        switch self {
        case .high:
            return Color(red: 0.72, green: 0.20, blue: 0.17)
        case .medium:
            return Color(red: 0.89, green: 0.73, blue: 0.36)
        case .low:
            return Color(red: 0.33, green: 0.53, blue: 0.44)
        }
    }

    var foreground: Color {
        self == .medium ? Color(red: 0.20, green: 0.16, blue: 0.06) : .white
    }

    var stripColor: Color {
        switch self {
        case .high:
            return Color(red: 0.88, green: 0.19, blue: 0.16)
        case .medium:
            return Color(red: 0.93, green: 0.68, blue: 0.18)
        case .low:
            return Color(red: 0.22, green: 0.64, blue: 0.39)
        }
    }
}

enum TaskStatus: String, CaseIterable, Codable, Identifiable {
    case todo = "待开始"
    case planning = "规划中"
    case active = "推进中"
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
    var module: String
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

    var isDeleted: Bool { deletedAt != nil }

    init(
        id: UUID,
        title: String,
        module: String,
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
        lastModifiedBy: String = "local_user"
    ) {
        self.id = id
        self.title = title
        self.module = module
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
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case module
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
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        module = try container.decode(String.self, forKey: .module)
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
    }
}

struct PlannerData: Codable {
    var tasks: [PlannerTask]
    var modules: [String]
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
}
