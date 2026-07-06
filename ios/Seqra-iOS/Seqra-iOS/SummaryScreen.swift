import SwiftUI

// MARK: - Summary Screen (Phase 2: Read-only Statistics)

struct SummaryScreen: View {
    let tasks: [TaskItem]
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void

    @State private var period: SummaryPeriod = .week
    @State private var referenceDate = Date()

    // MARK: - Period Bounds

    private var cal: Calendar { Calendar(identifier: .gregorian) }

    private var periodBounds: (start: Date, end: Date) {
        switch period {
        case .week:
            let weekday = cal.component(.weekday, from: referenceDate)
            let mondayOffset = weekday == 1 ? -6 : 2 - weekday
            let monday = cal.startOfDay(for: cal.date(byAdding: .day, value: mondayOffset, to: referenceDate)!)
            let sunday = cal.date(byAdding: .day, value: 6, to: monday)!
            return (monday, cal.date(byAdding: .day, value: 1, to: sunday)!)
        case .month:
            let start = cal.date(from: cal.dateComponents([.year, .month], from: referenceDate))!
            let end = cal.date(byAdding: .month, value: 1, to: start)!
            return (start, end)
        case .quarter:
            let month = cal.component(.month, from: referenceDate)
            let qStart = ((month - 1) / 3) * 3 + 1
            let start = cal.date(from: DateComponents(year: cal.component(.year, from: referenceDate), month: qStart, day: 1))!
            let end = cal.date(byAdding: .month, value: 3, to: start)!
            return (start, end)
        case .year:
            let start = cal.date(from: cal.dateComponents([.year], from: referenceDate))!
            let end = cal.date(byAdding: .year, value: 1, to: start)!
            return (start, end)
        }
    }

    // MARK: - Filtered Tasks (intersection rule, matching Mac)

    private var filteredTasks: [TaskItem] {
        let (start, end) = periodBounds
        return tasks.filter { task in
            task.deletedAt == nil && taskIntersects(task, start: start, end: end)
        }
    }

    private func taskIntersects(_ task: TaskItem, start: Date, end: Date) -> Bool {
        let hasStart = !cal.isDate(task.startDate, inSameDayAs: .distantPast)
        let hasEnd = !cal.isDate(task.dueDate, inSameDayAs: .distantFuture)

        // Quick check: start is .distantPast (default) means no real start; dueDate is distantFuture means no real end
        // Use the actual init values: Date() for both in the init — so we need a different heuristic
        // TaskItem startDate/dueDate are always set (from seed or sync).
        // Mac uses existence of both to decide intersection rule.
        // Since iOS always has both fields, use both for intersection.
        return task.startDate < end && task.dueDate >= start
    }

    // MARK: - Grouped

    private var grouped: [TaskStatus: [TaskItem]] {
        Dictionary(grouping: filteredTasks, by: { $0.status })
    }

    private let statusOrder: [TaskStatus] = [.done, .active, .planning, .todo]

    // MARK: - Stats

    private var totalCount: Int { filteredTasks.count }
    private var doneCount: Int { grouped[.done]?.count ?? 0 }
    private var otherCount: Int { totalCount - statusOrder.reduce(0) { $0 + (grouped[$1]?.count ?? 0) } }

    // MARK: - Body

    var body: some View {
        ZStack {
            Rectangle()
                .fill(SeqraIOSPalette.appBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                periodPicker
                statsBar

                if filteredTasks.isEmpty {
                    emptyState
                } else {
                    taskList
                }
            }
        }
        .navigationTitle("任务总结")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    // MARK: - Period Picker

    private var periodPicker: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(SummaryPeriod.allCases, id: \.self) { p in
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { period = p }
                    } label: {
                        Text(p.label)
                            .font(.subheadline.weight(period == p ? .bold : .medium))
                            .foregroundStyle(period == p ? .white : SeqraIOSPalette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(
                                Capsule()
                                    .fill(period == p ? SeqraIOSPalette.blue : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Capsule().fill(SeqraIOSPalette.controlSurface))

            // Prev / current / next
            HStack {
                Button { move(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.blue)
                }
                .buttonStyle(.plain)

                Spacer()
                Text(periodLabel)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Spacer()

                Button { move(1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.blue)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func move(_ delta: Int) {
        guard let next = cal.date(byAdding: period.calendarComponent, value: delta, to: referenceDate) else { return }
        withAnimation(.easeOut(duration: 0.16)) { referenceDate = next }
    }

    private var periodLabel: String {
        let (start, end) = periodBounds
        let df = DateFormatter()
        switch period {
        case .week:
            df.dateFormat = "M.d"
            let endMinus = cal.date(byAdding: .day, value: -1, to: end)!
            return "\(df.string(from: start)) - \(df.string(from: endMinus))"
        case .month:
            df.dateFormat = "yyyy年M月"
            return df.string(from: start)
        case .quarter:
            let m = cal.component(.month, from: referenceDate)
            let q = (m - 1) / 3 + 1
            return "\(cal.component(.year, from: referenceDate))年Q\(q)"
        case .year:
            return "\(cal.component(.year, from: referenceDate))年"
        }
    }

    // MARK: - Stats Bar

    private var statsBar: some View {
        let pct = totalCount > 0 ? Int(Double(doneCount) / Double(totalCount) * 100) : 0
        return HStack(spacing: 12) {
            StatItem(label: "总计", value: "\(totalCount)")
            StatItem(label: "已完成", value: "\(doneCount)")
            StatItem(label: "完成率", value: "\(pct)%")
            ForEach(statusOrder.filter { $0 != .done }, id: \.self) { s in
                StatItem(label: s.rawValue, value: "\(grouped[s]?.count ?? 0)")
            }
            StatItem(label: "其他", value: "\(otherCount)")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    // MARK: - Task List

    private var taskList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(statusOrder, id: \.self) { status in
                    if let items = grouped[status], !items.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(status.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SeqraIOSPalette.text)
                                Text("\(items.count)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(SeqraIOSPalette.tertiaryText)
                                Spacer()
                            }

                            ForEach(items) { task in
                                Button { onOpen(task) } label: {
                                    TaskCard(task: task, density: .todo)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                if otherCount > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("其他")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SeqraIOSPalette.text)
                                Text("\(otherCount)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(SeqraIOSPalette.tertiaryText)
                                Spacer()
                            }

                            let otherTasks = filteredTasks.filter { t in !statusOrder.contains(t.status) }
                            ForEach(otherTasks) { task in
                                Button { onOpen(task) } label: {
                                    TaskCard(task: task, density: .todo)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(SeqraIOSPalette.tertiaryText)
            Text("当前周期暂无任务")
                .font(.headline)
                .foregroundStyle(SeqraIOSPalette.text)
            Text("有开始或截止时间的任务会出现在这里")
                .font(.subheadline)
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Helpers

private enum SummaryPeriod: CaseIterable {
    case week, month, quarter, year

    var label: String {
        switch self {
        case .week: return "周"
        case .month: return "月"
        case .quarter: return "季"
        case .year: return "年"
        }
    }

    var calendarComponent: Calendar.Component {
        switch self {
        case .week: return .weekOfYear
        case .month: return .month
        case .quarter: return .month
        case .year: return .year
        }
    }
}

private struct StatItem: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.text)
            Text(label)
                .font(.caption2)
                .foregroundStyle(SeqraIOSPalette.tertiaryText)
        }
        .frame(maxWidth: .infinity)
    }
}
