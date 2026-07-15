import SwiftUI

struct SpaceView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    private var tasks: [PlannerTask] {
        store.tasks
            .filter { !$0.isDeleted }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.order < rhs.order : lhs.start < rhs.start
            }
    }

    private var activeTaskCount: Int {
        tasks.filter { $0.status == .active }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SpaceHeader()
                SpaceOverview(taskCount: tasks.count, activeTaskCount: activeTaskCount)
                SpaceTaskArea(tasks: tasks, selectedTask: appState.selectedTask, onSelect: appState.selectTask)
                SpaceCanvasPlaceholder()
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(SeqraTheme.appBackground)
    }
}

struct SpaceHeader: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("空间")
                    .font(.system(size: 24, weight: .bold))
                Text("围绕工作主题组织任务、关系和视觉上下文")
                    .font(.callout)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            Spacer()

            Text("工作上下文")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SeqraTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(SeqraTheme.controlFill, in: Capsule())
        }
    }
}

struct SpaceOverview: View {
    let taskCount: Int
    let activeTaskCount: Int

    var body: some View {
        HStack(spacing: 10) {
            SpaceMetric(title: "当前任务", value: taskCount)
            SpaceMetric(title: "进行中", value: activeTaskCount)
            VStack(alignment: .leading, spacing: 5) {
                Text("空间状态")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                Text("内存工作区")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SeqraTheme.text)
            }
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .padding(.horizontal, 12)
        }
        .padding(14)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

struct SpaceTaskArea: View {
    let tasks: [PlannerTask]
    let selectedTask: PlannerTask?
    let onSelect: (PlannerTask) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("空间任务")
                    .font(.headline)
                Spacer()
                Text("PlannerTask · 只读展示")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            if tasks.isEmpty {
                Text("暂无可展示任务")
                    .font(.callout)
                    .foregroundStyle(SeqraTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 18)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(tasks) { task in
                        SpaceTaskRow(
                            task: task,
                            isSelected: selectedTask?.id == task.id,
                            onSelect: onSelect
                        )
                        if task.id != tasks.last?.id {
                            Divider().opacity(0.55)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

struct SpaceCanvasPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("空间画布")
                    .font(.headline)
                Spacer()
                Text("未来入口")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            HStack(spacing: 14) {
                Image(systemName: "square.grid.2x2")
                    .font(.title2)
                    .foregroundStyle(SeqraTheme.accent)
                    .frame(width: 38, height: 38)
                    .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 9))

                VStack(alignment: .leading, spacing: 4) {
                    Text("视觉关系将在这里展开")
                        .font(.subheadline.weight(.semibold))
                    Text("Phase 3.1 只建立入口占位，不接入任务级 TaskCanvas 数据。")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        }
        .padding(14)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

private struct SpaceTaskRow: View {
    let task: PlannerTask
    let isSelected: Bool
    let onSelect: (PlannerTask) -> Void

    var body: some View {
        Button { onSelect(task) } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(task.priority.stripColor)
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SeqraTheme.text)
                        .lineLimit(1)
                    Text("(task.module) · (task.status.rawValue)")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }

                Spacer(minLength: 8)

                Text(task.start.formatted(.dateTime.month().day()))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(SeqraTheme.secondaryText)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(isSelected ? SeqraTheme.controlFill : .clear, in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct SpaceMetric: View {
    let title: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SeqraTheme.secondaryText)
            Text("\(value)")
                .font(.title2.weight(.bold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .padding(.horizontal, 12)
    }
}
