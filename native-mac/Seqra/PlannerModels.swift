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
    case paper
    case sage
    case sky
    case lavender
    case peach
    case wheat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .paper: return "纸白"
        case .sage: return "鼠尾草绿"
        case .sky: return "浅空蓝"
        case .lavender: return "淡雾紫"
        case .peach: return "柔桃"
        case .wheat: return "浅麦"
        }
    }

    var background: Color {
        switch self {
        case .paper: return Color(red: 0.98, green: 0.98, blue: 0.96)
        case .sage: return Color(red: 0.93, green: 0.96, blue: 0.93)
        case .sky: return Color(red: 0.93, green: 0.96, blue: 0.98)
        case .lavender: return Color(red: 0.95, green: 0.94, blue: 0.98)
        case .peach: return Color(red: 0.98, green: 0.94, blue: 0.92)
        case .wheat: return Color(red: 0.97, green: 0.95, blue: 0.90)
        }
    }

    var accent: Color {
        switch self {
        case .paper: return Color(red: 0.87, green: 0.86, blue: 0.82)
        case .sage: return Color(red: 0.76, green: 0.85, blue: 0.76)
        case .sky: return Color(red: 0.75, green: 0.84, blue: 0.91)
        case .lavender: return Color(red: 0.82, green: 0.78, blue: 0.88)
        case .peach: return Color(red: 0.89, green: 0.78, blue: 0.72)
        case .wheat: return Color(red: 0.86, green: 0.79, blue: 0.60)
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
    var order: Double
    var priority: TaskPriority
    var status: TaskStatus
    var noteColor: NoteColor
    var note: String
    var deletedAt: Date?

    var isDeleted: Bool { deletedAt != nil }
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
