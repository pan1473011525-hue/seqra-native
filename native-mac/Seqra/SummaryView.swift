import SwiftUI
import AppKit

enum PeriodMode: String, CaseIterable, Identifiable {
    case week = "周"
    case month = "月"
    case quarter = "季度"
    case year = "年度"
    var id: String { rawValue }
}

struct SummaryView: View {
    @EnvironmentObject private var store: PlannerStore
    let onEditTask: (PlannerTask) -> Void
    let onClose: () -> Void

    @State private var periodMode: PeriodMode = .week
    @State private var periodStart: Date
    @State private var toastMessage: String?
    @State private var isModePopoverPresented = false
    private let headerControlHeight: CGFloat = 52

    init(onEditTask: @escaping (PlannerTask) -> Void = { _ in }, onClose: @escaping () -> Void) {
        self.onEditTask = onEditTask
        self.onClose = onClose
        _periodStart = State(initialValue: Self.startOfWeek(for: Date()))
    }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                header
                Divider().padding(.horizontal, -20)
                statsBar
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

            copyActions
            periodNavigation
        }
    }

    // MARK: - Period Navigation

    private var periodNavigation: some View {
        HStack(spacing: 8) {
            Button {
                isModePopoverPresented.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(periodMode.rawValue)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .opacity(0.72)
                }
                .frame(width: 78)
            }
            .buttonStyle(HeaderAccentTextButtonStyle())
            .popover(isPresented: $isModePopoverPresented, arrowEdge: .bottom) {
                PeriodModePopover(selectedMode: periodMode, onSelect: { mode in
                    periodMode = mode
                    periodStart = Self.periodStart(for: mode, date: Date())
                    isModePopoverPresented = false
                })
            }
            .help("选择总结周期")

            Button {
                periodStart = prevPeriod()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 52)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("上一\(periodMode.rawValue)")

            Button {
                periodStart = currentPeriodStart()
            } label: {
                HeaderPeriodInfoButtonLabel(
                    title: "\(periodLabel) · \(periodOffsetLabel)",
                    subtitle: formattedPeriodRange
                )
            }
            .buttonStyle(.plain)
            .help("回到当前\(periodMode.rawValue)")

            Button {
                periodStart = nextPeriod()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 52)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("下一\(periodMode.rawValue)")
        }
    }

    // MARK: - Stats Bar

    private var statsBar: some View {
        let tasks = periodTasks
        let byStatus = Dictionary(grouping: tasks, by: { $0.status })
        let done = byStatus[.done]?.count ?? 0
        let active = byStatus[.active]?.count ?? 0
        let planning = byStatus[.planning]?.count ?? 0
        let todo = byStatus[.todo]?.count ?? 0
        let other = tasks.filter { !Self.statusOrder.contains($0.status) }.count
        let total = tasks.count
        let rate = total > 0 ? Double(done) / Double(total) : 0

        return HStack(spacing: 10) {
            statBox(label: "总计", value: "\(total)")
            statBox(label: "已完成", value: "\(done)")
            statBox(label: "推进中", value: "\(active)")
            statBox(label: "规划中", value: "\(planning)")
            statBox(label: "待开始", value: "\(todo)")
            statBox(label: "其他", value: "\(other)")
            statBox(label: "完成率", value: String(format: "%.0f%%", rate * 100))
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SeqraTheme.divider, lineWidth: 1))
    }

    private func statBox(label: String, value: String) -> some View {
        VStack(spacing: 6) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraTheme.secondaryText)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(SeqraTheme.text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 70)
        .padding(.horizontal, 8)
        .background(SeqraTheme.metricBackground, in: RoundedRectangle(cornerRadius: 8))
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
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
            }
        }
        .buttonStyle(HeaderAccentTextButtonStyle())
        .disabled(periodTasks.isEmpty)
    }

    private func copyToClipboard(_ text: String, toast: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        toastMessage = toast
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(SeqraMotion.selection) { toastMessage = nil }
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
        let byStatus = Dictionary(grouping: periodTasks, by: { $0.status })
        for status in Self.statusOrder {
            if let tasks = byStatus[status], !tasks.isEmpty { groups.append((status, tasks)) }
        }
        let knownStatuses = Set(Self.statusOrder)
        let unknown = periodTasks.filter { !knownStatuses.contains($0.status) }
        if !unknown.isEmpty { groups.append((.todo, unknown)) }
        return groups
    }

    private func buildReportText() -> String {
        let tasks = periodTasks
        let byStatus = Dictionary(grouping: tasks, by: { $0.status })
        let done = byStatus[.done]?.count ?? 0
        let active = byStatus[.active]?.count ?? 0
        let planning = byStatus[.planning]?.count ?? 0
        let todo = byStatus[.todo]?.count ?? 0
        let total = tasks.count
        let rate = total > 0 ? Int(Double(done) / Double(total) * 100) : 0

        var lines: [String] = []
        lines.append("\(reportTitle)（\(formattedPeriodRange)）")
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
                lines.append("\(index + 1). \(task.title)｜\(task.module)｜\(task.owner)｜截止 \(dateStr)")
                let note = sanitize(task.note)
                if !note.isEmpty { lines.append("   便签：\(note)") }
            }
        }
        return lines.joined(separator: "\n")
    }

    private func buildTableText() -> String {
        var lines: [String] = []
        lines.append("任务名称\t模块\t负责人\t状态\t开始日期\t截止日期\t便签")
        for task in periodTasks {
            let startStr = dateMMDD.string(from: task.start)
            let endStr = dateMMDD.string(from: task.end)
            let note = sanitize(task.note)
            lines.append("\(task.title)\t\(task.module)\t\(task.owner)\t\(task.status.rawValue)\t\(startStr)\t\(endStr)\t\(note)")
        }
        return lines.joined(separator: "\n")
    }

    private func sanitize(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\t", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var dateMMDD: DateFormatter { let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "MM.dd"; return f }

    private var reportTitle: String {
        switch periodMode {
        case .week: return "本周工作总结"
        case .month:
            let m = Calendar.planner.component(.month, from: periodStart)
            let y = Calendar.planner.component(.year, from: periodStart)
            return "\(y)年\(m)月工作总结"
        case .quarter:
            let y = Calendar.planner.component(.year, from: periodStart)
            let q = (Calendar.planner.component(.month, from: periodStart) - 1) / 3 + 1
            return "\(y)年第\(q)季度工作总结"
        case .year:
            let y = Calendar.planner.component(.year, from: periodStart)
            return "\(y)年度工作总结"
        }
    }

    // MARK: - Task List

    @ViewBuilder
    private var taskList: some View {
        let tasks = periodTasks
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
                Circle().fill(statusColor(for: status)).frame(width: 8, height: 8)
                Text(isUnknown ? "其他" : status.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(SeqraTheme.text)
                Text("\(tasks.count)").font(.system(size: 13, weight: .medium)).foregroundStyle(SeqraTheme.secondaryText)
            }
            ForEach(tasks) { task in SummaryTaskRow(task: task, onTap: { onEditTask(task) }) }
        }
    }

    private func statusColor(for status: TaskStatus) -> Color {
        switch status { case .done: .green; case .active: SeqraTheme.accent; case .planning: .orange; case .todo: SeqraTheme.secondaryText }
    }

    private var emptyTaskList: some View {
        VStack(spacing: 10) {
            Spacer().frame(height: 40)
            Image(systemName: "doc.text.magnifyingglass").font(.system(size: 32, weight: .light)).foregroundStyle(SeqraTheme.secondaryText)
            Text("暂无任务").font(.title3.weight(.semibold)).foregroundStyle(SeqraTheme.text)
            Text("当前\(periodMode.rawValue)暂无开始或截止日期落在范围内的任务").font(.callout).foregroundStyle(SeqraTheme.secondaryText).multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Period Logic

    private var periodEnd: Date {
        switch periodMode {
        case .week: return Calendar.planner.date(byAdding: .day, value: 6, to: periodStart) ?? periodStart
        case .month:
            return Calendar.planner.date(byAdding: DateComponents(month: 1, day: -1), to: periodStart) ?? periodStart
        case .quarter:
            return Calendar.planner.date(byAdding: DateComponents(month: 3, day: -1), to: periodStart) ?? periodStart
        case .year:
            return Calendar.planner.date(byAdding: DateComponents(year: 1, day: -1), to: periodStart) ?? periodStart
        }
    }

    private var periodTasks: [PlannerTask] {
        store.tasks.filter { task in
            guard task.deletedAt == nil else { return false }
            let s = task.start.startOfDay
            let e = task.end.startOfDay
            let ps = periodStart.startOfDay
            let pe = periodEnd.startOfDay
            return s <= pe && e >= ps
        }
    }

    private var formattedPeriodRange: String {
        let fmt = DateFormatter(); fmt.locale = Locale(identifier: "zh_CN")
        let sameYear = Calendar.planner.component(.year, from: periodStart) == Calendar.planner.component(.year, from: periodEnd)
        if sameYear {
            fmt.dateFormat = "yyyy.MM.dd"; let s = fmt.string(from: periodStart)
            fmt.dateFormat = "MM.dd"; let e = fmt.string(from: periodEnd)
            return "\(s) - \(e)"
        } else {
            fmt.dateFormat = "yyyy.MM.dd"
            return "\(fmt.string(from: periodStart)) - \(fmt.string(from: periodEnd))"
        }
    }

    private var periodLabel: String {
        switch periodMode {
        case .week:
            let cal = Calendar.planner; let wed = cal.date(byAdding: .day, value: 3, to: periodStart) ?? periodStart
            let m = cal.component(.month, from: wed); let y = cal.component(.year, from: wed)
            let first = cal.date(from: DateComponents(year: y, month: m, day: 1)) ?? wed
            let firstMon = Self.startOfWeek(for: first)
            let diff = cal.dateComponents([.day], from: firstMon, to: periodStart).day ?? 0
            return "\(m)月第\(diff / 7 + 1)周"
        case .month:
            let m = Calendar.planner.component(.month, from: periodStart)
            let y = Calendar.planner.component(.year, from: periodStart)
            return "\(y)年\(m)月"
        case .quarter:
            let y = Calendar.planner.component(.year, from: periodStart)
            let q = (Calendar.planner.component(.month, from: periodStart) - 1) / 3 + 1
            return "\(y)年第\(q)季度"
        case .year:
            return "\(Calendar.planner.component(.year, from: periodStart))年"
        }
    }

    private var periodOffsetLabel: String {
        let currentStart = Self.periodStart(for: periodMode, date: Date())
        let diff = Calendar.planner.dateComponents([.day], from: currentStart, to: periodStart).day ?? 0
        let units: Int
        switch periodMode {
        case .week: units = diff / 7
        case .month: units = diff / 30
        case .quarter: units = diff / 91
        case .year: units = diff / 365
        }
        if units == 0 { return "本\(periodMode.rawValue)" }
        if units == -1 { return "上\(periodMode.rawValue)" }
        if units == 1 { return "下\(periodMode.rawValue)" }
        if units < 0 { return "\(-units)\(periodMode.rawValue)前" }
        return "\(units)\(periodMode.rawValue)后"
    }

    private func currentPeriodStart() -> Date {
        Self.periodStart(for: periodMode, date: Date())
    }

    private func prevPeriod() -> Date {
        switch periodMode {
        case .week: return Calendar.planner.date(byAdding: .day, value: -7, to: periodStart) ?? periodStart
        case .month: return Calendar.planner.date(byAdding: .month, value: -1, to: periodStart) ?? periodStart
        case .quarter: return Calendar.planner.date(byAdding: .month, value: -3, to: periodStart) ?? periodStart
        case .year: return Calendar.planner.date(byAdding: .year, value: -1, to: periodStart) ?? periodStart
        }
    }

    private func nextPeriod() -> Date {
        switch periodMode {
        case .week: return Calendar.planner.date(byAdding: .day, value: 7, to: periodStart) ?? periodStart
        case .month: return Calendar.planner.date(byAdding: .month, value: 1, to: periodStart) ?? periodStart
        case .quarter: return Calendar.planner.date(byAdding: .month, value: 3, to: periodStart) ?? periodStart
        case .year: return Calendar.planner.date(byAdding: .year, value: 1, to: periodStart) ?? periodStart
        }
    }

    static func periodStart(for mode: PeriodMode, date: Date) -> Date {
        let cal = Calendar.planner
        switch mode {
        case .week:
            let wd = cal.component(.weekday, from: date)
            return cal.date(byAdding: .day, value: -((wd + 5) % 7), to: date.startOfDay) ?? date.startOfDay
        case .month:
            return cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date.startOfDay
        case .quarter:
            let m = cal.component(.month, from: date)
            let qm = ((m - 1) / 3) * 3 + 1
            return cal.date(from: DateComponents(year: cal.component(.year, from: date), month: qm, day: 1)) ?? date.startOfDay
        case .year:
            return cal.date(from: DateComponents(year: cal.component(.year, from: date), month: 1, day: 1)) ?? date.startOfDay
        }
    }

    private static func startOfWeek(for date: Date) -> Date {
        let cal = Calendar.planner
        let wd = cal.component(.weekday, from: date)
        return cal.date(byAdding: .day, value: -((wd + 5) % 7), to: date.startOfDay) ?? date.startOfDay
    }
}

// MARK: - Header Components

private struct HeaderPeriodInfoButtonLabel: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .center, spacing: 2) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraTheme.secondaryText)
                .lineLimit(1)
            Text(subtitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(SeqraTheme.text)
                .monospacedDigit()
                .lineLimit(1)
        }
        .multilineTextAlignment(.center)
        .fieldPill(height: 52, width: 242)
    }
}

// MARK: - Period Mode Popover

private struct PeriodModePopover: View {
    let selectedMode: PeriodMode
    let onSelect: (PeriodMode) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(PeriodMode.allCases) { mode in
                Button {
                    onSelect(mode)
                } label: {
                    Text(mode.rawValue)
                        .font(.body.weight(.bold))
                        .lineLimit(1)
                        .frame(width: 154, height: 42)
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: selectedMode == mode, height: 42, cornerRadius: 9))
            }
        }
        .padding(12)
        .background(SeqraTheme.sidebarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(SeqraTheme.controlStroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 8)
    }
}

// MARK: - Summary Task Row

private let summaryCardCornerRadius: CGFloat = 10

private struct SummaryTaskRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let task: PlannerTask
    let onTap: () -> Void

    private var isDarkCard: Bool { colorScheme == .dark }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 0) {
                RoundedRectangle(cornerRadius: 4).fill(task.priority.stripColor).frame(width: 4, height: 50).padding(.trailing, 14)

                VStack(alignment: .leading, spacing: 5) {
                    Text(task.title).font(.system(size: 15.5, weight: .semibold)).lineLimit(1).foregroundStyle(SeqraTheme.text)
                    HStack(spacing: 4) {
                        statusBadge.scaleEffect(0.92)
                        infoLine.font(.system(size: 12.5, weight: .medium)).foregroundStyle(SeqraTheme.secondaryText).lineLimit(1)
                    }
                }
                .frame(width: 260, alignment: .leading)

                Rectangle().fill(SeqraTheme.divider).frame(width: 1, height: 50).padding(.horizontal, 18)

                let note = task.note.trimmingCharacters(in: .whitespacesAndNewlines)
                Text(note.isEmpty ? "暂无便签" : note)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(note.isEmpty ? SeqraTheme.secondaryText.opacity(0.4) : SeqraTheme.secondaryText)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: summaryCardCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .background(cardBackground)
        .overlay(cardBorder)
        .clipShape(RoundedRectangle(cornerRadius: summaryCardCornerRadius, style: .continuous))
    }

    private var infoLine: Text { Text([task.module, task.owner, dateStr].filter { !$0.isEmpty }.joined(separator: " · ")) }
    private var dateStr: String { let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "MM/dd"; return f.string(from: task.end) }

    private var statusBadge: some View {
        Text(task.status.rawValue).font(.caption2.weight(.bold)).foregroundStyle(statusTextColor)
            .padding(.horizontal, 6).padding(.vertical, 3).background(statusBgColor, in: RoundedRectangle(cornerRadius: 4))
    }
    private var statusBgColor: Color {
        switch task.status { case .done: .green.opacity(0.15); case .active: SeqraTheme.accent.opacity(0.15); case .planning: .orange.opacity(0.15); case .todo: SeqraTheme.controlFill }
    }
    private var statusTextColor: Color {
        switch task.status { case .done: .green; case .active: SeqraTheme.accent; case .planning: .orange; case .todo: SeqraTheme.secondaryText }
    }

    private var cardBackground: some View {
        ZStack {
            RoundedRectangle(cornerRadius: summaryCardCornerRadius, style: .continuous).fill(isDarkCard ? SeqraTheme.darkTaskCardGlassBase : SeqraTheme.lightTaskCardGlassBase)
            RoundedRectangle(cornerRadius: summaryCardCornerRadius, style: .continuous).fill(task.noteColor.signal.opacity(isDarkCard ? SeqraTheme.darkTaskCardTintOpacity : SeqraTheme.lightTaskCardTintOpacity))
            RoundedRectangle(cornerRadius: summaryCardCornerRadius, style: .continuous).fill(task.noteColor.background.opacity(isDarkCard ? SeqraTheme.darkTaskCardWashOpacity : SeqraTheme.lightTaskCardWashOpacity))
        }
    }
    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: summaryCardCornerRadius, style: .continuous).strokeBorder(SeqraTheme.controlStroke, lineWidth: 1)
    }
}
