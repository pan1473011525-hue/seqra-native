import SwiftUI

/// Seqra 2.0 统一工作上下文面板。
///
/// 面板只接收 AppState 和 PlannerStore 派生的只读输入，
/// 不直接访问 SQLite、Repository 或 Sync。
struct ContextPanelView: View {
    let selectedTask: PlannerTask?
    let currentRoute: SeqraRoute
    let selectedCycle: CycleSelection
    let tasks: [PlannerTask]
    let onEdit: (PlannerTask) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ContextHeader(selectedTask: selectedTask, currentRoute: currentRoute, onClose: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TaskContextSection(task: selectedTask)
                    CycleContextSection(selection: selectedCycle, tasks: tasks)
                    SpaceContextSection(currentRoute: currentRoute)
                    FutureContextSection()
                    ActionSection(task: selectedTask, onEdit: onEdit)
                }
                .padding(16)
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SeqraTheme.panelBackground)
    }
}

private struct ContextHeader: View {
    let selectedTask: PlannerTask?
    let currentRoute: SeqraRoute
    let onClose: () -> Void

    private var title: String {
        if selectedTask != nil { return "任务上下文" }
        if currentRoute == .space { return "空间上下文" }
        return "工作上下文"
    }

    private var objectType: String {
        if selectedTask != nil { return "Task" }
        if currentRoute == .space { return "Space" }
        return "Context"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline.weight(.bold))
                HStack(spacing: 6) {
                    Text(objectType)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SeqraTheme.accent)
                    if let selectedTask {
                        Text(selectedTask.status.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SeqraTheme.secondaryText)
                    }
                }
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("关闭上下文面板")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct TaskContextSection: View {
    let task: PlannerTask?

    var body: some View {
        ContextSection(title: "任务") {
            if let task {
                VStack(alignment: .leading, spacing: 12) {
                    Text(task.title)
                        .font(.title3.weight(.bold))
                        .lineLimit(4)
                    HStack(spacing: 6) {
                        ContextTag(text: task.module)
                        ContextTag(text: task.status.rawValue)
                        ContextTag(text: task.priority.rawValue)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ContextDetailRow(title: "日期", value: "\(shortDate(task.start)) – \(shortDate(task.end))")
                        ContextDetailRow(title: "负责人", value: task.owner.isEmpty ? "我" : task.owner)
                    }
                    if !task.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("便签")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SeqraTheme.secondaryText)
                            Text(task.note)
                                .font(.callout)
                                .foregroundStyle(SeqraTheme.text)
                                .lineLimit(6)
                        }
                        .padding(10)
                        .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            } else {
                ContextEmptyState(systemImage: "checklist", title: "暂无任务上下文", message: "选择任务后查看详细上下文。")
            }
        }
    }

    private func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.year().month().day())
    }
}

private struct CycleContextSection: View {
    let selection: CycleSelection
    let tasks: [PlannerTask]

    private var cycleTasks: [PlannerTask] {
        let range = selection.range
        return tasks.filter { !$0.isDeleted && $0.start <= range.upperBound && $0.end >= range.lowerBound }
    }

    private var completedCount: Int {
        cycleTasks.filter { $0.status == .done }.count
    }

    private var progress: Double {
        guard !cycleTasks.isEmpty else { return 0 }
        return Double(completedCount) / Double(cycleTasks.count)
    }

    var body: some View {
        ContextSection(title: "当前周期") {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    Text(selection.type.chineseTitle)
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Text(rangeTitle)
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                ContextDetailRow(title: "周期任务", value: "\(cycleTasks.count)")
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("完成进度")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SeqraTheme.secondaryText)
                        Spacer()
                        Text("\(completedCount) / \(cycleTasks.count)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(SeqraTheme.accent)
                    }
                    ProgressView(value: progress)
                        .tint(SeqraTheme.accent)
                }
            }
        }
    }

    private var rangeTitle: String {
        let start = selection.range.lowerBound.formatted(.dateTime.year().month().day())
        let end = selection.range.upperBound.formatted(.dateTime.year().month().day())
        return "\(start) – \(end)"
    }
}

private struct SpaceContextSection: View {
    let currentRoute: SeqraRoute

    var body: some View {
        ContextSection(title: "空间") {
            if currentRoute == .space {
                HStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2")
                        .foregroundStyle(SeqraTheme.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("当前空间")
                            .font(.subheadline.weight(.semibold))
                        Text("工作上下文")
                            .font(.caption)
                            .foregroundStyle(SeqraTheme.secondaryText)
                    }
                }
            } else {
                ContextEmptyState(systemImage: "square.grid.2x2", title: "暂无空间上下文", message: "进入空间工作台后查看空间信息。")
            }
        }
    }
}

private struct FutureContextSection: View {
    var body: some View {
        ContextSection(title: "后续上下文") {
            VStack(spacing: 8) {
                FutureContextRow(title: "Goals")
                FutureContextRow(title: "Activity")
            }
        }
    }
}

private struct ActionSection: View {
    let task: PlannerTask?
    let onEdit: (PlannerTask) -> Void

    @ViewBuilder
    var body: some View {
        if let task {
            Button("编辑任务") { onEdit(task) }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true))
        }
    }
}

private struct ContextSection<Content: View>: View {
    let title: String
    private let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraTheme.secondaryText)
            content
        }
    }
}

private struct ContextDetailRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(SeqraTheme.secondaryText)
            Spacer(minLength: 6)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SeqraTheme.text)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
    }
}

private struct ContextTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(SeqraTheme.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(SeqraTheme.controlFill, in: Capsule())
    }
}

private struct FutureContextRow: View {
    let title: String

    var body: some View {
        HStack {
            Text(title)
                .font(.callout.weight(.semibold))
            Spacer()
            Text("Coming later")
                .font(.caption)
                .foregroundStyle(SeqraTheme.secondaryText)
        }
        .padding(.vertical, 2)
    }
}

private struct ContextEmptyState: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: systemImage)
                .foregroundStyle(SeqraTheme.secondaryText)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
