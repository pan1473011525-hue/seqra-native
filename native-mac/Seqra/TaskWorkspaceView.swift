import SwiftUI
import UniformTypeIdentifiers

/// Seqra 2.0 Task 一级工作台。
///
/// 这里只组合现有 PlannerStore、PlannerTask 和任务卡片行为，
/// 不引入新的任务模型，也不直接承担 Repository 或 Sync 职责。
struct TaskWorkspaceView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @AppStorage(AppSettings.Keys.showCompletedInCurrent) private var showCompletedInCurrent = true
    @AppStorage(AppSettings.Keys.taskDensity) private var preferredTaskDensity = SeqraTaskDensitySetting.standard.rawValue
    @AppStorage(AppSettings.Keys.taskSortMode) private var taskSortModeRaw = TaskSortMode.manual.rawValue
    @AppStorage(AppSettings.Keys.taskSortDirection) private var taskSortDirectionRaw = TaskSortDirection.ascending.rawValue

    let onAddTask: () -> Void
    let onEditTask: (PlannerTask) -> Void
    let onOpenCanvas: (PlannerTask) -> Void

    @State private var quickView: PlannerQuickView = .incomplete
    @State private var activeModule = "全部"
    @State private var query = ""
    @State private var taskDensity: TaskWorkspaceDensity = .standard
    @State private var isShowingSortPopover = false
    @State private var draggingTaskID: UUID?

    init(
        onAddTask: @escaping () -> Void,
        onEditTask: @escaping (PlannerTask) -> Void,
        onOpenCanvas: @escaping (PlannerTask) -> Void
    ) {
        self.onAddTask = onAddTask
        self.onEditTask = onEditTask
        self.onOpenCanvas = onOpenCanvas
        _taskDensity = State(initialValue: AppSettings.taskDensity == .overview ? .overview : .standard)
    }

    private var visibleTasks: [PlannerTask] {
        store.visibleTasks(
            mode: appState.currentCycleMode,
            quickView: quickView,
            anchor: appState.currentCycleDate,
            activeModule: activeModule,
            query: query,
            showCompletedInCurrent: showCompletedInCurrent,
            sortMode: taskSortMode,
            sortDirection: taskSortDirection
        )
    }

    private var taskSortMode: TaskSortMode {
        TaskSortMode(rawValue: taskSortModeRaw) ?? .manual
    }

    private var taskSortDirection: TaskSortDirection {
        TaskSortDirection(rawValue: taskSortDirectionRaw) ?? .ascending
    }

    private var title: String {
        switch quickView {
        case .incomplete: return "未完成任务"
        case .done: return "已完成任务"
        case .trash: return "回收站"
        case .current: return "当前任务"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TaskHeader(title: title, taskCount: visibleTasks.count, onAddTask: onAddTask)
                TaskFilter(
                    quickView: $quickView,
                    activeModule: $activeModule,
                    query: $query,
                    modules: store.modules,
                    sortMode: taskSortMode,
                    sortDirection: taskSortDirection,
                    taskDensity: $taskDensity,
                    isShowingSortPopover: $isShowingSortPopover,
                    onToggleSortDirection: toggleSortDirection,
                    onSelectSortMode: selectSortMode
                )
                TaskList(
                    tasks: visibleTasks,
                    density: taskDensity,
                    canReorder: taskSortMode == .manual,
                    draggingTaskID: $draggingTaskID,
                    onEditTask: onEditTask,
                    onOpenCanvas: onOpenCanvas,
                    onSelectTask: appState.selectTask
                )
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(SeqraTheme.appBackground)
        .onChange(of: preferredTaskDensity) { _, newValue in
            taskDensity = newValue == SeqraTaskDensitySetting.overview.rawValue ? .overview : .standard
        }
        .onChange(of: taskDensity) { _, newValue in
            preferredTaskDensity = newValue == .overview
                ? SeqraTaskDensitySetting.overview.rawValue
                : SeqraTaskDensitySetting.standard.rawValue
        }
    }

    private func toggleSortDirection() {
        taskSortDirectionRaw = taskSortDirection == .ascending
            ? TaskSortDirection.descending.rawValue
            : TaskSortDirection.ascending.rawValue
    }

    private func selectSortMode(_ mode: TaskSortMode) {
        taskSortModeRaw = mode.rawValue
    }
}

private enum TaskWorkspaceDensity: String, CaseIterable, Identifiable {
    case overview = "速览"
    case standard = "默认"

    var id: String { rawValue }
}

private struct TaskHeader: View {
    let title: String
    let taskCount: Int
    let onAddTask: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("任务")
                    .font(.system(size: 24, weight: .bold))
                Text(title)
                    .font(.callout)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            Spacer()

            Text("\(taskCount) 项")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(SeqraTheme.secondaryText)

            Button(action: onAddTask) {
                Label("新建任务", systemImage: "plus")
            }
            .buttonStyle(HeaderAccentTextButtonStyle())
        }
    }
}

private struct TaskFilter: View {
    @Binding var quickView: PlannerQuickView
    @Binding var activeModule: String
    @Binding var query: String
    let modules: [String]
    let sortMode: TaskSortMode
    let sortDirection: TaskSortDirection
    @Binding var taskDensity: TaskWorkspaceDensity
    @Binding var isShowingSortPopover: Bool
    let onToggleSortDirection: () -> Void
    let onSelectSortMode: (TaskSortMode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("任务范围", selection: $quickView) {
                    Text("未完成").tag(PlannerQuickView.incomplete)
                    Text("当前周期").tag(PlannerQuickView.current)
                    Text("已完成").tag(PlannerQuickView.done)
                    Text("回收站").tag(PlannerQuickView.trash)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)

                Spacer()

                Picker("模块", selection: $activeModule) {
                    Text("全部模块").tag("全部")
                    ForEach(modules, id: \.self) { module in
                        Text(module).tag(module)
                    }
                }
                .frame(width: 130)

                TaskSortControls(
                    sortMode: sortMode,
                    sortDirection: sortDirection,
                    taskDensity: $taskDensity,
                    isShowingSortPopover: $isShowingSortPopover,
                    onToggleSortDirection: onToggleSortDirection,
                    onSelectSortMode: onSelectSortMode
                )
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SeqraTheme.secondaryText)
                TextField("搜索标题、模块、负责人或便签", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
        }
        .padding(14)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

private struct TaskSortControls: View {
    let sortMode: TaskSortMode
    let sortDirection: TaskSortDirection
    @Binding var taskDensity: TaskWorkspaceDensity
    @Binding var isShowingSortPopover: Bool
    let onToggleSortDirection: () -> Void
    let onSelectSortMode: (TaskSortMode) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(sortMode.title) {
                isShowingSortPopover.toggle()
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, height: 32, cornerRadius: 7))
            .popover(isPresented: $isShowingSortPopover, arrowEdge: .bottom) {
                SortModePopover(selectedMode: sortMode) { mode in
                    onSelectSortMode(mode)
                    isShowingSortPopover = false
                }
            }
            .help("选择任务排序方式")

            Button(action: onToggleSortDirection) {
                Image(systemName: sortDirection.systemImage)
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .disabled(sortMode == .manual)
            .help("切换排序方向")

            Picker("密度", selection: $taskDensity) {
                ForEach(TaskWorkspaceDensity.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 120)
        }
    }
}

private struct TaskList: View {
    @EnvironmentObject private var store: PlannerStore
    let tasks: [PlannerTask]
    let density: TaskWorkspaceDensity
    let canReorder: Bool
    @Binding var draggingTaskID: UUID?
    let onEditTask: (PlannerTask) -> Void
    let onOpenCanvas: (PlannerTask) -> Void
    let onSelectTask: (PlannerTask) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("任务列表")
                    .font(.headline)
                Spacer()
                Text(canReorder ? "手动顺序" : "按当前排序")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            if tasks.isEmpty {
                TaskEmptyState()
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: density == .overview ? 220 : 300), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(tasks) { task in
                        Group {
                            if density == .overview {
                                CompactTaskCardView(task: task, onEdit: onEditTask, onOpenCanvas: onOpenCanvas, onSelect: onSelectTask)
                            } else {
                                TaskCardView(task: task, onEdit: onEditTask, onOpenCanvas: onOpenCanvas, onSelect: onSelectTask)
                            }
                        }
                        .environmentObject(store)
                        .motionHoverLift()
                        .overlay(alignment: .top) {
                            if canReorder {
                                TaskDragHandle(taskID: task.id, draggingTaskID: $draggingTaskID)
                            }
                        }
                        .onDrop(
                            of: [.text],
                            delegate: TaskReorderDropDelegate(
                                targetTask: task,
                                visibleTasks: tasks,
                                draggingTaskID: $draggingTaskID,
                                store: store
                            )
                        )
                    }
                }
            }
        }
        .padding(14)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

private struct TaskEmptyState: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: "checklist")
                .font(.title2)
                .foregroundStyle(SeqraTheme.accent)
            Text("当前范围没有任务")
                .font(.headline)
            Text("可以调整筛选条件，或从右上角创建新的任务。")
                .font(.callout)
                .foregroundStyle(SeqraTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .leading)
        .padding(18)
    }
}
