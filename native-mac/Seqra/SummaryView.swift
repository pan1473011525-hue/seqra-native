import SwiftUI

struct SummaryView: View {
    @EnvironmentObject private var store: PlannerStore
    let onClose: () -> Void

    @State private var weekStart: Date
    private let headerControlHeight: CGFloat = 52

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        _weekStart = State(initialValue: Self.startOfWeek(for: Date()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider().padding(.horizontal, -20)
            statsBar
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .background(SeqraTheme.appBackground)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                onClose()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: headerControlHeight, height: headerControlHeight)
                    .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 8))
            .help("返回看板")

            Text("任务总结")
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)

            Spacer(minLength: 12)

            weekNavigation
        }
    }

    // MARK: - Week Navigation

    private var weekNavigation: some View {
        HStack(spacing: 6) {
            Button {
                weekStart = Calendar.planner.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 52)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("上周")

            Button {
                weekStart = Self.startOfWeek(for: Date())
            } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Text(monthWeekLabel)
                            .font(.system(size: 12, weight: .semibold))
                        Text("·")
                            .font(.system(size: 12))
                            .foregroundStyle(SeqraTheme.secondaryText)
                        Text(weekOffsetLabel)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(SeqraTheme.secondaryText)
                    }
                    Text(formattedWeekRange)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                .padding(.horizontal, 12)
                .frame(minWidth: 170, minHeight: 52)
                .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(SeqraTheme.controlStroke, lineWidth: 1))
            .help("回到本周")

            Button {
                weekStart = Calendar.planner.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 52)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("下周")
        }
    }

    // MARK: - Stats Bar

    private var statsBar: some View {
        let tasks = weekTasks
        let byStatus = Dictionary(grouping: tasks, by: { $0.status })
        let done = byStatus[.done]?.count ?? 0
        let active = byStatus[.active]?.count ?? 0
        let planning = byStatus[.planning]?.count ?? 0
        let todo = byStatus[.todo]?.count ?? 0
        let total = tasks.count
        let rate = total > 0 ? Double(done) / Double(total) : 0

        return HStack(spacing: 16) {
            statBox(label: "总计", value: "\(total)")
            statBox(label: "已完成", value: "\(done)")
            statBox(label: "推进中", value: "\(active)")
            statBox(label: "规划中", value: "\(planning)")
            statBox(label: "待开始", value: "\(todo)")
            statBox(label: "完成率", value: String(format: "%.0f%%", rate * 100))
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SeqraTheme.controlStroke, lineWidth: 1))
    }

    private func statBox(label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(SeqraTheme.secondaryText)
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(SeqraTheme.text)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Week Logic

    private var formattedWeekRange: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        let sameYear = Calendar.planner.component(.year, from: weekStart) == Calendar.planner.component(.year, from: weekEnd)
        if sameYear {
            fmt.dateFormat = "yyyy.MM.dd"
            let startStr = fmt.string(from: weekStart)
            fmt.dateFormat = "MM.dd"
            let endStr = fmt.string(from: weekEnd)
            return "\(startStr) - \(endStr)"
        } else {
            fmt.dateFormat = "yyyy.MM.dd"
            return "\(fmt.string(from: weekStart)) - \(fmt.string(from: weekEnd))"
        }
    }

    private var weekOffsetLabel: String {
        let currentWeekStart = Self.startOfWeek(for: Date())
        let diff = Calendar.planner.dateComponents([.day], from: currentWeekStart, to: weekStart).day ?? 0
        let weeks = diff / 7
        switch weeks {
        case 0: return "本周"
        case -1: return "上周"
        case 1: return "下周"
        case ..<0: return "\(-weeks) 周前"
        default: return "\(weeks) 周后"
        }
    }

    private var monthWeekLabel: String {
        let calendar = Calendar.planner
        // Use Wednesday of the week to determine month ownership
        let wednesday = calendar.date(byAdding: .day, value: 3, to: weekStart) ?? weekStart
        let month = calendar.component(.month, from: wednesday)
        let year = calendar.component(.year, from: wednesday)

        // Find the Monday of the week that contains the 1st of this month
        let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? wednesday
        let firstMondayOfMonth = Self.startOfWeek(for: firstOfMonth)

        // Calculate which week of the month this is (1-based)
        let dayDiff = calendar.dateComponents([.day], from: firstMondayOfMonth, to: weekStart).day ?? 0
        let weekNumber = (dayDiff / 7) + 1

        return "\(month)月第\(weekNumber)周"
    }

    private var weekEnd: Date {
        Calendar.planner.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
    }

    private var weekTasks: [PlannerTask] {
        store.tasks.filter { task in
            guard task.deletedAt == nil else { return false }
            return taskIntersectsWeek(task)
        }
    }

    private func taskIntersectsWeek(_ task: PlannerTask) -> Bool {
        // Rule: task time range intersects current week
        let start = task.start.startOfDay
        let end = task.end.startOfDay
        let ws = weekStart.startOfDay
        let we = weekEnd.startOfDay

        if start <= we && end >= ws {
            return true
        }

        return false
    }

    private static func startOfWeek(for date: Date) -> Date {
        let calendar = Calendar.planner
        let weekday = calendar.component(.weekday, from: date)
        let delta = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -delta, to: date.startOfDay) ?? date.startOfDay
    }
}
