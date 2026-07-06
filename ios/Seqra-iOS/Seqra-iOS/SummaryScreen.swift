import SwiftUI
import UIKit

// MARK: - Summary Screen (Phase 3: Copy)

struct SummaryScreen: View {
    let tasks: [TaskItem]
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void

    @State private var period: SummaryPeriod = .week
    @State private var referenceDate = Date()
    @State private var isActionBarCollapsed = false
    @State private var copyFeedback: String?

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

    // MARK: - Filtered

    private var filteredTasks: [TaskItem] {
        let (start, end) = periodBounds
        return tasks.filter { task in
            task.deletedAt == nil && task.startDate < end && task.dueDate >= start
        }
    }

    private var grouped: [TaskStatus: [TaskItem]] {
        Dictionary(grouping: filteredTasks, by: { $0.status })
    }

    private let statusOrder: [TaskStatus] = [.done, .active, .planning, .todo]

    // MARK: - Stats (no 其他)

    private var totalCount: Int { filteredTasks.count }
    private var doneCount: Int { grouped[.done]?.count ?? 0 }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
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
            .safeAreaPadding(.bottom, 74)

            // Bottom action bar
            actionBar
                .padding(.horizontal, 18)
                .padding(.bottom, 4)

            // Copy feedback toast
            if let feedback = copyFeedback {
                VStack {
                    Spacer()
                    Text(feedback)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.78)))
                        .padding(.bottom, 100)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .animation(.easeOut(duration: 0.3), value: copyFeedback)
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
                            .background(Capsule().fill(period == p ? SeqraIOSPalette.blue : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Capsule().fill(SeqraIOSPalette.controlSurface))

            HStack {
                Button { move(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.blue)
                }.buttonStyle(.plain)
                Spacer()
                Text(periodLabel).font(.headline.weight(.semibold)).foregroundStyle(SeqraIOSPalette.text)
                Spacer()
                Button { move(1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.blue)
                }.buttonStyle(.plain)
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
            return "\(df.string(from: start)) - \(df.string(from: cal.date(byAdding: .day, value: -1, to: end)!))"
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

    // MARK: - Stats Bar (order: 总计/已完成/推进中/规划中/待开始/完成率)

    private var statsBar: some View {
        let pct = totalCount > 0 ? Int(Double(doneCount) / Double(totalCount) * 100) : 0
        return HStack(spacing: 12) {
            StatItem(label: "总计", value: "\(totalCount)")
            StatItem(label: "已完成", value: "\(doneCount)")
            ForEach(statusOrder.filter { $0 != .done }, id: \.self) { s in
                StatItem(label: s.rawValue, value: "\(grouped[s]?.count ?? 0)")
            }
            StatItem(label: "完成率", value: "\(pct)%")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    // MARK: - Task List (no 其他)

    private var taskList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(statusOrder, id: \.self) { status in
                    if let items = grouped[status], !items.isEmpty {
                        statusSection(status, items: items)
                    }
                }
            }
            .padding(20)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 22)
                .onEnded { value in
                    if value.translation.height < -28 {
                        withAnimation(.easeOut(duration: 0.20)) { isActionBarCollapsed = true }
                    } else if value.translation.height > 28 {
                        withAnimation(.easeOut(duration: 0.20)) { isActionBarCollapsed = false }
                    }
                }
        )
    }

    private func statusSection(_ status: TaskStatus, items: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(status.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(SeqraIOSPalette.text)
                Text("\(items.count)").font(.caption.weight(.medium)).foregroundStyle(SeqraIOSPalette.tertiaryText)
                Spacer()
            }
            ForEach(items) { task in
                Button { onOpen(task) } label: { TaskCard(task: task, density: .todo) }
                    .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 40, weight: .light)).foregroundStyle(SeqraIOSPalette.tertiaryText)
            Text("当前周期暂无任务").font(.headline).foregroundStyle(SeqraIOSPalette.text)
            Text("有开始或截止时间的任务会出现在这里").font(.subheadline).foregroundStyle(SeqraIOSPalette.secondaryText)
            Spacer()
        }.frame(maxWidth: .infinity)
    }

    // MARK: - Action Bar (matches LiquidFlatTabBar design)

    private var actionBar: some View {
        HStack {
            Spacer(minLength: 0)
            ZStack(alignment: .trailing) {
                expandedBar
                    .opacity(isActionBarCollapsed ? 0 : 1)
                    .offset(x: isActionBarCollapsed ? 68 : 0, y: 0)
                    .allowsHitTesting(!isActionBarCollapsed)

                if isActionBarCollapsed {
                    collapsedButton
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .animation(.easeOut(duration: 0.20), value: isActionBarCollapsed)
    }

    private var expandedBar: some View {
        HStack(spacing: 12) {
            Button { copyReport() } label: {
                Label("复制汇报文本", systemImage: "doc.on.doc")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
            }
            .buttonStyle(.plain)
            .foregroundStyle(SeqraIOSPalette.text)

            Button { copyTable() } label: {
                Label("复制表格", systemImage: "tablecells")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
            }
            .buttonStyle(.plain)
            .foregroundStyle(SeqraIOSPalette.text)
        }
        .padding(5)
        .background {
            RoundedRectangle(cornerRadius: 29)
                .fill(SeqraIOSPalette.tabBarBackground)
                .overlay(RoundedRectangle(cornerRadius: 29).fill(SeqraIOSPalette.glassOverlay))
                .overlay(RoundedRectangle(cornerRadius: 29).stroke(SeqraIOSPalette.tabBarStroke, lineWidth: 1))
        }
    }

    private var collapsedButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.20)) {
                isActionBarCollapsed = false
            }
        } label: {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background {
                    Circle()
                        .fill(SeqraIOSPalette.primaryButtonBackground)
                        .overlay(Circle().fill(SeqraIOSPalette.glassOverlay))
                        .overlay(Circle().stroke(SeqraIOSPalette.highlightStroke, lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.24), radius: 12, x: 0, y: 5)
                }
        }
    }

    // MARK: - Copy Logic

    private func showFeedback(_ msg: String) {
        withAnimation(.easeOut(duration: 0.2)) { copyFeedback = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeOut(duration: 0.3)) { copyFeedback = nil }
        }
    }

    private func copyReport() {
        UIPasteboard.general.string = buildReportText()
        showFeedback("已复制汇报文本")
    }

    private func copyTable() {
        UIPasteboard.general.string = buildTableText()
        showFeedback("已复制表格")
    }

    // MARK: - Report Text (no 其他)

    private func buildReportText() -> String {
        let (start, end) = periodBounds
        let df = DateFormatter(); df.dateFormat = "yyyy.M.d"
        let pct = totalCount > 0 ? Int(Double(doneCount) / Double(totalCount) * 100) : 0

        var lines: [String] = []
        lines.append(titleForPeriod)
        lines.append("")
        lines.append("\(df.string(from: start)) - \(df.string(from: cal.date(byAdding: .day, value: -1, to: end)!))")
        lines.append("")
        lines.append("总计：\(totalCount)")
        lines.append("已完成：\(doneCount)")
        for s in statusOrder.filter({ $0 != .done }) {
            lines.append("\(s.rawValue)：\(grouped[s]?.count ?? 0)")
        }
        lines.append("完成率：\(pct)%")
        lines.append("")

        for status in statusOrder {
            guard let items = grouped[status], !items.isEmpty else { continue }
            lines.append("【\(status.rawValue)】")
            for (i, task) in items.enumerated() {
                var parts: [String] = []
                parts.append("\(i + 1). \(task.title)")
                if !task.module.isEmpty { parts.append("   模块：\(task.module)") }
                if !task.owner.isEmpty && task.owner != "我" { parts.append("   负责人：\(task.owner)") }
                let d = DateFormatter(); d.dateFormat = "yyyy.MM.dd"
                parts.append("   截止：\(d.string(from: task.dueDate))")
                if !task.note.isEmpty {
                    let clean = task.note.replacingOccurrences(of: "\n", with: " ")
                    parts.append("   便签：\(clean)")
                }
                lines.append(parts.joined(separator: "\n"))
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private var titleForPeriod: String {
        switch period {
        case .week: return "本周工作总结"
        case .month:
            let m = cal.component(.month, from: referenceDate)
            return "\(cal.component(.year, from: referenceDate))年\(m)月工作总结"
        case .quarter:
            let m = cal.component(.month, from: referenceDate); let q = (m - 1) / 3 + 1
            return "\(cal.component(.year, from: referenceDate))年第\(q)季度工作总结"
        case .year: return "\(cal.component(.year, from: referenceDate))年度工作总结"
        }
    }

    // MARK: - Table Text (Tab-separated, no 其他)

    private func buildTableText() -> String {
        var lines: [String] = ["名称\t模块\t负责人\t状态\t开始\t截止\t便签"]
        let df = DateFormatter(); df.dateFormat = "yyyy.MM.dd"

        for status in statusOrder {
            guard let items = grouped[status], !items.isEmpty else { continue }
            for task in items {
                let cleanNote = task.note.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
                lines.append([
                    task.title,
                    task.module,
                    task.owner,
                    task.status.rawValue,
                    df.string(from: task.startDate),
                    df.string(from: task.dueDate),
                    cleanNote
                ].joined(separator: "\t"))
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Helpers

private enum SummaryPeriod: CaseIterable {
    case week, month, quarter, year
    var label: String {
        switch self {
        case .week: return "周"; case .month: return "月"
        case .quarter: return "季"; case .year: return "年"
        }
    }
    var calendarComponent: Calendar.Component {
        switch self {
        case .week: return .weekOfYear; case .month: return .month
        case .quarter: return .month; case .year: return .year
        }
    }
}

private struct StatItem: View {
    let label: String; let value: String
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.weight(.bold)).foregroundStyle(SeqraIOSPalette.text)
            Text(label).font(.caption2).foregroundStyle(SeqraIOSPalette.tertiaryText)
        }.frame(maxWidth: .infinity)
    }
}
