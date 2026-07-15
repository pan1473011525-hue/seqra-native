import SwiftUI

/// Seqra 2.0 Today 工作台的组合容器。
struct TodayView<Header: View, Focus: View, Tasks: View, Timeline: View, Weekly: View, Recent: View>: View {
    private let header: Header
    private let focus: Focus
    private let tasks: Tasks
    private let timeline: Timeline
    private let weekly: Weekly
    private let recent: Recent

    init(@ViewBuilder header: () -> Header, @ViewBuilder focus: () -> Focus, @ViewBuilder tasks: () -> Tasks,
         @ViewBuilder timeline: () -> Timeline, @ViewBuilder weekly: () -> Weekly, @ViewBuilder recent: () -> Recent) {
        self.header = header()
        self.focus = focus()
        self.tasks = tasks()
        self.timeline = timeline()
        self.weekly = weekly()
        self.recent = recent()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TodayHeader { header }
                focus
                tasks
                timeline
                weekly
                recent
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(SeqraTheme.appBackground)
    }
}

struct TodayHeader<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View { content.frame(minHeight: 42) }
}

/// Route 层的 Today 工作区边界，允许旧任务逻辑逐步迁入 Today 页面。
struct TodayWorkspaceView<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
    }
}

/// 任务中心的独立页面边界，Phase 1.3 暂时复用旧任务工作区。
struct TaskWorkspaceView<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
    }
}

struct TodayFocusSection: View {
    let tasks: [PlannerTask]
    let onSelect: (PlannerTask) -> Void

    var body: some View {
        TodaySectionContainer(title: "今日重点", systemImage: "flame.fill") {
            if tasks.isEmpty {
                TodayEmptyState(text: "今天还没有安排中的任务")
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(tasks.sorted(by: focusSort).prefix(3))) { task in
                        TodayTaskRow(task: task, onSelect: onSelect)
                    }
                }
            }
        }
    }

    private func focusSort(_ lhs: PlannerTask, _ rhs: PlannerTask) -> Bool {
        if lhs.priority != rhs.priority { return priorityRank(lhs.priority) < priorityRank(rhs.priority) }
        return lhs.order < rhs.order
    }

    private func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority { case .high: return 0; case .medium: return 1; case .low: return 2 }
    }
}

struct TodayTaskSection<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        TodaySectionContainer(title: "今日任务", systemImage: "checklist") { content }
    }
}

struct TodayTimelineSection: View {
    let tasks: [PlannerTask]
    let onSelect: (PlannerTask) -> Void

    var body: some View {
        TodaySectionContainer(title: "今日时间线", systemImage: "timeline.selection") {
            if tasks.isEmpty {
                TodayEmptyState(text: "完成任务后，时间线会在这里留下记录")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(tasks.sorted(by: timelineSort).prefix(8))) { task in
                        Button { onSelect(task) } label: {
                            HStack(spacing: 10) {
                                Circle().fill(task.priority.stripColor).frame(width: 8, height: 8)
                                Text(task.start.formatted(.dateTime.month().day()))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SeqraTheme.secondaryText)
                                    .frame(width: 52, alignment: .leading)
                                Text(task.title)
                                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: 8)
                                Text(task.status.rawValue).font(.caption).foregroundStyle(SeqraTheme.secondaryText)
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if task.id != tasks.sorted(by: timelineSort).prefix(8).last?.id { Divider().opacity(0.55) }
                    }
                }
            }
        }
    }

    private func timelineSort(_ lhs: PlannerTask, _ rhs: PlannerTask) -> Bool {
        lhs.start == rhs.start ? lhs.order < rhs.order : lhs.start < rhs.start
    }
}

struct WeeklyProgressSection: View {
    let tasks: [PlannerTask]
    private var completed: Int { tasks.filter { $0.status == .done }.count }
    private var active: Int { tasks.filter { $0.status == .active }.count }
    private var total: Int { tasks.count }

    var body: some View {
        TodaySectionContainer(title: "本周推进", systemImage: "chart.line.uptrend.xyaxis") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("完成率").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(completionPercent)%")
                        .font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(SeqraTheme.accent)
                }
                ProgressView(value: Double(completed), total: Double(max(total, 1))).tint(SeqraTheme.accent)
                HStack(spacing: 0) {
                    TodayMetric(label: "全部", value: total)
                    TodayMetric(label: "推进中", value: active)
                    TodayMetric(label: "已完成", value: completed)
                }
            }
        }
    }

    private var completionPercent: Int {
        guard total > 0 else { return 0 }
        return Int((Double(completed) / Double(total) * 100).rounded())
    }
}

struct RecentTasksSection: View {
    let tasks: [PlannerTask]
    let onSelect: (PlannerTask) -> Void
    var body: some View {
        TodaySectionContainer(title: "最近任务", systemImage: "clock.arrow.circlepath") {
            if tasks.isEmpty {
                TodayEmptyState(text: "还没有最近任务")
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(tasks.sorted { $0.updatedAt > $1.updatedAt }.prefix(5))) { task in
                        TodayTaskRow(task: task, onSelect: onSelect)
                    }
                }
            }
        }
    }
}

private struct TodaySectionContainer<Content: View>: View {
    let title: String
    let systemImage: String
    private let content: Content
    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.systemImage = systemImage; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage).font(.headline).foregroundStyle(SeqraTheme.text)
            content
        }
        .padding(14)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

private struct TodayTaskRow: View {
    let task: PlannerTask
    let onSelect: (PlannerTask) -> Void
    var body: some View {
        Button { onSelect(task) } label: {
            HStack(spacing: 10) {
                Circle()
                    .stroke(task.status == .done ? Color.green : SeqraTheme.secondaryText, lineWidth: 1.5)
                    .background(Circle().fill(task.status == .done ? Color.green.opacity(0.15) : .clear))
                    .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).font(.subheadline.weight(.semibold)).foregroundStyle(SeqraTheme.text).lineLimit(1)
                    Text(task.module).font(.caption).foregroundStyle(SeqraTheme.secondaryText).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(task.status.rawValue).font(.caption).foregroundStyle(SeqraTheme.secondaryText)
            }
            .padding(10)
            .background(SeqraTheme.appBackground, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct TodayMetric: View {
    let label: String
    let value: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(value)").font(.title3.weight(.bold).monospacedDigit())
            Text(label).font(.caption).foregroundStyle(SeqraTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TodayEmptyState: View {
    let text: String
    var body: some View {
        Text(text).font(.callout).foregroundStyle(SeqraTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
    }
}
