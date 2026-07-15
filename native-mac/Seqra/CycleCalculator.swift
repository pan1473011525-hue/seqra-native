import Foundation

enum CycleType: String, CaseIterable, Identifiable, Codable {
    case day
    case week
    case month
    case quarter
    case halfYear
    case year

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return "Day"
        case .week: return "Week"
        case .month: return "Month"
        case .quarter: return "Quarter"
        case .halfYear: return "Half Year"
        case .year: return "Year"
        }
    }

    var chineseTitle: String {
        switch self {
        case .day: return "日"
        case .week: return "周"
        case .month: return "月"
        case .quarter: return "季度"
        case .halfYear: return "半年"
        case .year: return "年"
        }
    }
}

struct CycleSelection: Equatable {
    var type: CycleType
    var referenceDate: Date

    init(type: CycleType, referenceDate: Date = Date()) {
        self.type = type
        self.referenceDate = referenceDate.startOfDay
    }

    var range: ClosedRange<Date> {
        CycleCalculator.range(for: type, referenceDate: referenceDate)
    }
}

/// Seqra 全平台统一的固定自然周期计算服务。
/// 周起始日始终为周一，不读取系统地区的 firstWeekday 配置。
enum CycleCalculator {
    static func todayRange(referenceDate: Date) -> ClosedRange<Date> {
        dayRange(startingAt: referenceDate)
    }

    static func weekRange(referenceDate: Date) -> ClosedRange<Date> {
        let day = calendar.startOfDay(for: referenceDate)
        let weekday = calendar.component(.weekday, from: day)
        let daysFromMonday = (weekday + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -daysFromMonday, to: day) ?? day
        return dayRange(startingAt: monday, dayCount: 7)
    }

    static func monthRange(referenceDate: Date) -> ClosedRange<Date> {
        let day = calendar.startOfDay(for: referenceDate)
        let components = calendar.dateComponents([.year, .month], from: day)
        let firstDay = calendar.date(from: components) ?? day
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: firstDay) ?? firstDay
        return firstDay...endOfPreviousSecond(nextMonth)
    }

    static func quarterRange(referenceDate: Date) -> ClosedRange<Date> {
        let day = calendar.startOfDay(for: referenceDate)
        let year = calendar.component(.year, from: day)
        let month = calendar.component(.month, from: day)
        let firstMonth = ((month - 1) / 3) * 3 + 1
        let firstDay = calendar.date(from: DateComponents(year: year, month: firstMonth, day: 1)) ?? day
        let nextQuarter = calendar.date(byAdding: .month, value: 3, to: firstDay) ?? firstDay
        return firstDay...endOfPreviousSecond(nextQuarter)
    }

    static func halfYearRange(referenceDate: Date) -> ClosedRange<Date> {
        let day = calendar.startOfDay(for: referenceDate)
        let year = calendar.component(.year, from: day)
        let month = calendar.component(.month, from: day)
        let firstMonth = month <= 6 ? 1 : 7
        let firstDay = calendar.date(from: DateComponents(year: year, month: firstMonth, day: 1)) ?? day
        let nextHalfYear = calendar.date(byAdding: .month, value: 6, to: firstDay) ?? firstDay
        return firstDay...endOfPreviousSecond(nextHalfYear)
    }

    static func yearRange(referenceDate: Date) -> ClosedRange<Date> {
        let day = calendar.startOfDay(for: referenceDate)
        let year = calendar.component(.year, from: day)
        let firstDay = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? day
        let nextYear = calendar.date(byAdding: .year, value: 1, to: firstDay) ?? firstDay
        return firstDay...endOfPreviousSecond(nextYear)
    }

    static func range(for type: CycleType, referenceDate: Date) -> ClosedRange<Date> {
        switch type {
        case .day: return todayRange(referenceDate: referenceDate)
        case .week: return weekRange(referenceDate: referenceDate)
        case .month: return monthRange(referenceDate: referenceDate)
        case .quarter: return quarterRange(referenceDate: referenceDate)
        case .halfYear: return halfYearRange(referenceDate: referenceDate)
        case .year: return yearRange(referenceDate: referenceDate)
        }
    }

    static func shiftedReferenceDate(for type: CycleType, referenceDate: Date, direction: Int) -> Date {
        let component: Calendar.Component
        switch type {
        case .day: component = .day
        case .week: component = .weekOfYear
        case .month: component = .month
        case .quarter, .halfYear: component = .month
        case .year: component = .year
        }
        let amount: Int
        switch type {
        case .quarter: amount = direction * 3
        case .halfYear: amount = direction * 6
        default: amount = direction
        }
        return calendar.date(byAdding: component, value: amount, to: referenceDate) ?? referenceDate
    }

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .current
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 1
        return value
    }

    private static func dayRange(startingAt date: Date, dayCount: Int = 1) -> ClosedRange<Date> {
        let start = calendar.startOfDay(for: date)
        let next = calendar.date(byAdding: .day, value: dayCount, to: start) ?? start
        return start...endOfPreviousSecond(next)
    }

    private static func endOfPreviousSecond(_ date: Date) -> Date {
        date.addingTimeInterval(-1)
    }
}
