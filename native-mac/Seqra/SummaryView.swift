import SwiftUI
import AppKit

struct SummaryView: View {
    @EnvironmentObject private var store: PlannerStore
    let onEditTask: (PlannerTask) -> Void
    let onClose: () -> Void

    @State private var weekStart: Date
    @State private var toastMessage: String?
    private let headerControlHeight: CGFloat = 52

    init(onEditTask: @escaping (PlannerTask) -> Void = { _ in }, onClose: @escaping () -> Void) {
        self.onEditTask = onEditTask
        self.onClose = onClose
        _weekStart = State(initialValue: Self.startOfWeek(for: Date()))
    }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                header
                Divider().padding(.horizontal, -20)
                statsBar
                if !weekTasks.isEmpty {
                    copyActions
                }
                taskList
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .background(SeqraTheme.appBackground)

            if let msg = toastMessage {
                toastView(msg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(SeqraMotion.selection, value: toastMessage)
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

    // MARK: - Copy Actions

    private var copyActions: some View {
        HStack(spacing: 8) {
            copyButton("复制汇报文本", icon: "doc.plaintext") {
                copyToClipboard(buildReportText(), toast: "已复制汇报文本")
            }
            copyButton("复制表格", icon: "tablecells") {
                copyToClipboard(buildTableText(), toast: "已复制表格")
            }
        }
    }

    private func copyButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 6))
    }

    private func copyToClipboard(_ text: String, toast: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        toastMessage = toast
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(SeqraMotion.selection) {
                toastMessage = nil
            }
        }
    }

    private func toastView(_ message: String) -> some View {
        Text(message)
            .font(.callout.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(SeqraTheme.accent, in: RoundedRectangle(cornerRadius: 8))
            .padding(.bottom, 24)
    }

    // MARK: - Copy Text Builders

    private static let statusOrder: [TaskStatus] = [.done, .active, .planning, .todo]

    private var groupedTasks: [(status: TaskStatus, tasks: [PlannerTask])] {
        var groups: [(TaskStatus, [PlannerTask])] = []
        let byStatus = Dictionary(grouping: weekTasks, by: { $0.status })
        for status in Self.statusOrder {
            if let tasks = byStatus[status], !tasks.isEmpty {
                groups.append((status, tasks))
            }
        }
        // Catch-all: unknown statuses
        let knownStatuses = Set(Self.statusOrder)
        let unknown = weekTasks.filter { !knownStatuses.contains($0.status) }
        if !unknown.isEmpty {
            // Group unknown under .todo as fallback display label "其他"
            groups.append((.todo, unknown))
        }
        return groups
    }

    private func buildReportText() -> String {
        let tasks = weekTasks
        let byStatus = Dictionary(grouping: tasks, by: { $0.status })
        let done = byStatus[.done]?.count ?? 0
        let active = byStatus[.active]?.count ?? 0
        let planning = byStatus[.planning]?.count ?? 0
        let todo = byStatus[.todo]?.count ?? 0
        let total = tasks.count
        let rate = total > 0 ? Int(Double(done) / Double(total) * 100) : 0

        var lines: [String] = []
        lines.append("本周工作总结（\(formattedWeekRange)）")
        lines.append("总计：\(total) 项")
        lines.append("已完成：\(done) 项")
        lines.append("推进中：\(active) 项")
        lines.append("规划中：\(planning) 项")
        lines.append("待开始：\(todo) 项")
        lines.append("完成率：\(rate)%")

        for status in Self.statusOrder {
            guard let group = byStatus[status], !group.isEmpty else { continue }
            lines.append("\(status.rawValue)（\(group.count)）：")
            for (index, task) in group.enumerated() {
                let dateStr = dateMMDD.string(from: task.end)
                var taskLine = "\(index + 1). \(task.title)｜\(task.module)｜\(task.owner)｜截止 \(dateStr)"
                lines.append(taskLine)
                let note = sanitize(task.note)
                if !note.isEmpty {
                    lines.append("   便签：\(note)")
                }
            }
        }

        return lines.joined(separator: "\n")
    }

    private func buildTableText() -> String {
        var lines: [String] = []
        lines.append("任务名称\t模块\t负责人\t状态\t开始日期\t截止日期\t便签")
        for task in weekTasks {
            let startStr = dateMMDD.string(from: task.start)
            let endStr = dateMMDD.string(from: task.end)
            let note = sanitize(task.note)
            lines.append("\(task.title)\t\(task.module)\t\(task.owner)\t\(task.status.rawValue)\t\(startStr)\t\(endStr)\t\(note)")
        }
        return lines.joined(separator: "\n")
    }

    private func sanitize(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var dateMMDD: DateFormatter {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "MM.dd"
        return fmt
    }

    // MARK: - Task List

    @ViewBuilder
    private var taskList: some View {
        let tasks = weekTasks
        if tasks.isEmpty {
            emptyTaskList
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(groupedTasks.enumerated()), id: \.offset) { _, group in
                        let isUnknown = !Self.statusOrder.contains(group.status)
                        taskGroup(status: group.status, tasks: group.tasks, isUnknown: isUnknown)
                    }
                }
                .padding(.bottom, 20)
            }
        }
    }

    private func taskGroup(status: TaskStatus, tasks: [PlannerTask], isUnknown: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor(for: status))
                    .frame(width: 8, height: 8)
                Text(isUnknown ? "其他" : status.rawValue)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SeqraTheme.text)
                Text("\(tasks.count)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            ForEach(tasks) { task in
                SummaryTaskRow(task: task, onTap: { onEditTask(task) })
            }
        }
    }

    private func statusColor(for status: TaskStatus) -> Color {
        switch status {
        case .done: return .green
        case .active: return SeqraTheme.accent
        case .planning: return .orange
        case .todo: return SeqraTheme.secondaryText
        }
    }

    private var emptyTaskList: some View {
        VStack(spacing: 10) {
            Spacer().frame(height: 40)
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(SeqraTheme.secondaryText)
            Text("本周暂无任务")
                .font(.title3.weight(.semibold))
                .foregroundStyle(SeqraTheme.text)
            Text("当前周暂无开始或截止日期落在范围内的任务")
                .font(.callout)
                .foregroundStyle(SeqraTheme.secondaryText)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        let wednesday = calendar.date(byAdding: .day, value: 3, to: weekStart) ?? weekStart
        let month = calendar.component(.month, from: wednesday)
        let year = calendar.component(.year, from: wednesday)
        let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? wednesday
        let firstMondayOfMonth = Self.startOfWeek(for: firstOfMonth)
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
        let start = task.start.startOfDay
        let end = task.end.startOfDay
        let ws = weekStart.startOfDay
        let we = weekEnd.startOfDay
        return start <= we && end >= ws
    }

    private static func startOfWeek(for date: Date) -> Date {
        let calendar = Calendar.planner
        let weekday = calendar.component(.weekday, from: date)
        let delta = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -delta, to: date.startOfDay) ?? date.startOfDay
    }
}

// MARK: - Summary Task Row

private struct SummaryTaskRow: View {
    let task: PlannerTask
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(task.noteColor.signal)
                    .frame(width: 3)
                    .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(SeqraTheme.text)

                    HStack(spacing: 6) {
                        Text(task.module)
                            .font(.caption)
                            .foregroundStyle(SeqraTheme.secondaryText)
                        if !task.module.isEmpty && !task.owner.isEmpty {
                            Text("·")
                                .font(.caption)
                                .foregroundStyle(SeqraTheme.secondaryText.opacity(0.5))
                        }
                        Text(task.owner)
                            .font(.caption)
                            .foregroundStyle(SeqraTheme.secondaryText)
                        if (!task.module.isEmpty || !task.owner.isEmpty) {
                            Text("·")
                                .font(.caption)
                                .foregroundStyle(SeqraTheme.secondaryText.opacity(0.5))
                        }
                        Text(dueDateStr)
                            .font(.caption)
                            .foregroundStyle(SeqraTheme.secondaryText)
                    }

                    let note = task.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !note.isEmpty {
                        Text(note)
                            .font(.system(size: 12.5, weight: .regular))
                            .foregroundStyle(SeqraTheme.secondaryText)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Spacer()
            }
            .padding(10)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SeqraTheme.controlStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var dueDateStr: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "MM/dd"
        return fmt.string(from: task.end)
    }
}
