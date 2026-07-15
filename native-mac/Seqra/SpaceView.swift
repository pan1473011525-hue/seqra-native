import SwiftUI

struct SpaceView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @StateObject private var viewState = SpaceViewState()

    private var tasks: [PlannerTask] {
        store.tasks
            .filter { !$0.isDeleted }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.order < rhs.order : lhs.start < rhs.start
            }
    }

    private var taskIDs: [UUID] {
        tasks.map(\.id)
    }

    private var activeTaskCount: Int {
        tasks.filter { $0.status == .active }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SpaceHeader()
                SpaceOverview(taskCount: tasks.count, activeTaskCount: activeTaskCount)
                SpaceVisualContext(
                    tasks: tasks,
                    viewState: viewState,
                    onSelectTask: appState.selectTask
                )
                SpaceTaskArea(
                    tasks: tasks,
                    selectedTask: appState.selectedTask,
                    onSelect: appState.selectTask
                )
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(SeqraTheme.appBackground)
        .onAppear {
            viewState.synchronize(taskIDs: taskIDs)
        }
        .onChange(of: taskIDs) { _, newTaskIDs in
            viewState.synchronize(taskIDs: newTaskIDs)
        }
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

struct SpaceVisualContext: View {
    let tasks: [PlannerTask]
    @ObservedObject var viewState: SpaceViewState
    let onSelectTask: (PlannerTask) -> Void

    private var taskByID: [UUID: PlannerTask] {
        Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
    }

    private var canvasHeight: CGFloat {
        let rowCount = max((viewState.nodes.count + 1) / 2, 1)
        return max(420, CGFloat(rowCount) * 150 + 70)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("视觉上下文")
                        .font(.headline)
                    Text("任务节点仅用于当前会话的空间观察")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }

                Spacer()

                Button("重置布局") {
                    viewState.resetLayout()
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: false, height: 30, cornerRadius: 7))
                .disabled(viewState.nodes.isEmpty)
            }

            if viewState.nodes.isEmpty {
                SpaceEmptyState()
            } else {
                ZStack(alignment: .topLeading) {
                    SeqraTheme.appBackground

                    ForEach(viewState.nodes) { node in
                        if let task = taskByID[node.taskID] {
                            SpaceNodeCard(
                                task: task,
                                node: node,
                                isSelected: viewState.selectedNodeID == node.id,
                                onSelect: {
                                    viewState.selectNode(node.id)
                                    onSelectTask(task)
                                },
                                onMove: { translation in
                                    viewState.moveNode(node.id, by: translation)
                                }
                            )
                            .position(node.position)
                        }
                    }
                }
                .scaleEffect(viewState.zoomScale, anchor: .topLeading)
                .frame(maxWidth: .infinity, minHeight: canvasHeight, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))
            }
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
                Text("任务索引")
                    .font(.headline)
                Spacer()
                Text("PlannerTask · 只读展示")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            if tasks.isEmpty {
                SpaceEmptyState()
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

private struct SpaceNodeCard: View {
    let task: PlannerTask
    let node: SpaceNode
    let isSelected: Bool
    let onSelect: () -> Void
    let onMove: (CGSize) -> Void

    @State private var dragTranslation: CGSize = .zero

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(task.priority.stripColor)
                        .frame(width: 8, height: 8)
                    Text(task.module)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SeqraTheme.secondaryText)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption2)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }

                Text(task.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SeqraTheme.text)
                    .lineLimit(2)

                Text(task.status.rawValue)
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }
            .padding(12)
            .frame(width: node.size.width, height: node.size.height, alignment: .topLeading)
            .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? SeqraTheme.accent : SeqraTheme.divider, lineWidth: isSelected ? 1.5 : 1)
            )
            .shadow(color: .black.opacity(isSelected ? 0.10 : 0.04), radius: isSelected ? 6 : 2, y: 2)
        }
        .buttonStyle(.plain)
        .offset(dragTranslation)
        .simultaneousGesture(
            DragGesture()
                .onChanged { value in
                    dragTranslation = value.translation
                }
                .onEnded { value in
                    onMove(value.translation)
                    dragTranslation = .zero
                }
        )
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

private struct SpaceEmptyState: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "square.grid.2x2")
                .font(.title2)
                .foregroundStyle(SeqraTheme.accent)
            Text("暂无可展示任务")
                .font(.subheadline.weight(.semibold))
            Text("Space 会在现有 PlannerTask 出现后生成临时视觉节点。")
                .font(.caption)
                .foregroundStyle(SeqraTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 18)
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
