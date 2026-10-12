import Foundation

/// 周期模式（自然派生：周 / 月 / 季度）。
///
/// Seqra 2.0 的周期统计不再依赖 cycles 表记录，一律由
/// "锚定日期 + 周期模式" 派生日期范围（spec §0-2 / P0-3）。
enum CycleMode: String, CaseIterable, Identifiable, Codable {
    case week
    case month
    case quarter

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "周视图"
        case .month: return "月视图"
        case .quarter: return "季度视图"
        }
    }

    /// 回到本期按钮文案。
    var currentPeriodTitle: String {
        switch self {
        case .week: return "本周"
        case .month: return "本月"
        case .quarter: return "本季"
        }
    }
}

/// 一次派生的自然周期：范围 + 显示文案 + 上/下一期锚点。
struct DerivedCycle: Equatable {
    let mode: CycleMode
    let anchorDate: Date
    let interval: DateInterval
    /// 周="M月d日 – M月d日（第N周）"、月="Y年M月"、季度="Y年 Qn"。
    let displayText: String
    let previousAnchor: Date
    let nextAnchor: Date

    var range: ClosedRange<Date> {
        interval.start...interval.end
    }
}

enum CycleDerivation {
    private static var calendar: Calendar { Calendar.planner }

    /// 给定模式 + 锚定日期，派生自然周期。
    static func derive(mode: CycleMode, anchor: Date) -> DerivedCycle {
        let day = anchor.startOfDay
        let start: Date
        let end: Date

        switch mode {
        case .week:
            let weekday = calendar.component(.weekday, from: day)
            let delta = (weekday + 5) % 7
            start = calendar.date(byAdding: .day, value: -delta, to: day) ?? day
            end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        case .month:
            let components = calendar.dateComponents([.year, .month], from: day)
            start = calendar.date(from: components) ?? day
            end = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? start
        case .quarter:
            let year = calendar.component(.year, from: day)
            let month = calendar.component(.month, from: day)
            let quarterStartMonth = ((month - 1) / 3) * 3 + 1
            start = calendar.date(from: DateComponents(year: year, month: quarterStartMonth, day: 1)) ?? day
            end = calendar.date(byAdding: DateComponents(month: 3, day: -1), to: start) ?? start
        }

        return DerivedCycle(
            mode: mode,
            anchorDate: day,
            interval: DateInterval(start: start.startOfDay, end: end.startOfDay),
            displayText: displayText(mode: mode, start: start.startOfDay, end: end.startOfDay),
            previousAnchor: shiftedAnchor(mode: mode, anchor: day, direction: -1),
            nextAnchor: shiftedAnchor(mode: mode, anchor: day, direction: 1)
        )
    }

    /// 上一期 / 下一期锚点（保持在当期内部平移，派生后仍落在目标期）。
    static func shiftedAnchor(mode: CycleMode, anchor: Date, direction: Int) -> Date {
        let component: Calendar.Component
        let amount: Int
        switch mode {
        case .week:
            component = .weekOfYear
            amount = direction
        case .month:
            component = .month
            amount = direction
        case .quarter:
            component = .month
            amount = direction * 3
        }
        return (calendar.date(byAdding: component, value: amount, to: anchor.startOfDay) ?? anchor.startOfDay).startOfDay
    }

    // MARK: - Display Text

    private static func displayText(mode: CycleMode, start: Date, end: Date) -> String {
        switch mode {
        case .week:
            let weekOfYear = calendar.component(.weekOfYear, from: start)
            return "\(monthDay(start)) – \(monthDay(end))（第\(weekOfYear)周）"
        case .month:
            let year = calendar.component(.year, from: start)
            let month = calendar.component(.month, from: start)
            return "\(year)年\(month)月"
        case .quarter:
            let year = calendar.component(.year, from: start)
            let quarter = (calendar.component(.month, from: start) - 1) / 3 + 1
            return "\(year)年 Q\(quarter)"
        }
    }

    private static func monthDay(_ date: Date) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(month)月\(day)日"
    }
}

/// Inclusive start/end days shared by the rendered Gantt chart and its tests.
@MainActor
struct CycleGanttColumn: Identifiable, Equatable {
    let id: Int
    let start: Date
    let end: Date
    let containsToday: Bool
}

@MainActor
enum CycleGanttLayout {
    static func columns(for cycle: DerivedCycle, today: Date) -> [CycleGanttColumn] {
        let calendar = Calendar.planner
        let rangeStart = cycle.interval.start.startOfDay
        let rangeEnd = cycle.interval.end.startOfDay
        let today = today.startOfDay
        var columns: [CycleGanttColumn] = []
        var start = cycle.mode == .month ? calendar.startOfPlannerWeek(for: rangeStart) : rangeStart
        let daysPerColumn = cycle.mode == .week ? 1 : 7
        while start <= rangeEnd {
            let rawEnd = calendar.date(byAdding: .day, value: daysPerColumn - 1, to: start) ?? start
            let end = min(rawEnd, rangeEnd)
            columns.append(CycleGanttColumn(id: columns.count, start: start, end: end,
                                           containsToday: today >= start && today <= end))
            guard let next = calendar.date(byAdding: .day, value: daysPerColumn, to: start), next > start else { break }
            start = next
        }
        return columns
    }

    static func barSpan(for task: PlannerTask, in columns: [CycleGanttColumn]) -> (first: Int, last: Int)? {
        let taskStart = task.start.startOfDay
        let taskEnd = task.end.startOfDay
        guard let first = columns.firstIndex(where: { $0.end >= taskStart }),
              let last = columns.lastIndex(where: { $0.start <= taskEnd }), first <= last
        else { return nil }
        return (first, last)
    }
}

extension Calendar {
    /// 含 date 的自然周起始日（planner 历法 firstWeekday = 周一，startOfDay）。
    func startOfPlannerWeek(for date: Date) -> Date {
        let day = date.startOfDay
        let leading = (component(.weekday, from: day) - firstWeekday + 7) % 7
        return self.date(byAdding: .day, value: -leading, to: day) ?? day
    }
}
