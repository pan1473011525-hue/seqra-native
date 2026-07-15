import SwiftUI

struct CycleView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CycleHeader(selection: selectionBinding)
                CycleOverview(tasks: cycleTasks)
                CycleTaskList(tasks: cycleTasks, onSelect: appState.selectTask)
                CycleModuleDistribution(tasks: cycleTasks)
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(SeqraTheme.appBackground)
    }

    private var selectionBinding: Binding<CycleSelection> {
        Binding(
            get: { appState.selectedCycle },
            set: { appState.selectedCycle = $0 }
        )
    }

    private var cycleTasks: [PlannerTask] {
        let range = appState.selectedCycle.range
        return store.tasks
            .filter { task in
                !task.isDeleted && task.start <= range.upperBound && task.end >= range.lowerBound
            }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.order < rhs.order : lhs.start < rhs.start
            }
    }
}

struct CycleSelector: View {
    @Binding var selection: CycleSelection

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(CycleType.allCases) { type in
                    Button {
                        selection.type = type
                    } label: {
                        Text(type.chineseTitle)
                            .font(.callout.weight(.semibold))
                            .frame(minWidth: 58, minHeight: 34)
                    }
                    .buttonStyle(FlatGlassTextButtonStyle(isActive: selection.type == type, height: 34, cornerRadius: 8))
                }
            }
        }
    }
}

struct CycleHeader: View {
    @Binding var selection: CycleSelection

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("周期")
                        .font(.system(size: 24, weight: .bold))
                    Text(rangeTitle)
                        .font(.callout)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                Spacer()
                HStack(spacing: 6) {
                    Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    Button("今天") { selection.referenceDate = Date().startOfDay }
                    Button { shift(1) } label: { Image(systemName: "chevron.right") }
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            }
            CycleSelector(selection: $selection)
        }
    }

    private var rangeTitle: String {
        let range = selection.range
        let start = range.lowerBound.formatted(.dateTime.year().month().day())
        let end = range.upperBound.formatted(.dateTime.year().month().day())
        return "\(selection.type.title) · \(start) – \(end)"
    }

    private func shift(_ direction: Int) {
        selection.referenceDate = CycleCalculator.shiftedReferenceDate(
            for: selection.type,
            referenceDate: selection.referenceDate,
            direction: direction
        )
    }
}

struct CycleSummary: View {
    let tasks: [PlannerTask]

    private var completedCount: Int { tasks.filter { $0.status == .done }.count }
    private var pendingCount: Int { tasks.count - completedCount }

    var body: some View {
        HStack(spacing: 10) {
            CycleMetric(title: "当前周期任务", value: tasks.count)
            CycleMetric(title: "已完成", value: completedCount)
            CycleMetric(title: "未完成", value: pendingCount)
        }
    }
}

struct CycleOverview: View {
    let tasks: [PlannerTask]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("周期推进")
                    .font(.headline)
                Spacer()
                Text("当前周期")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            HStack(alignment: .top, spacing: 18) {
                CycleSummary(tasks: tasks)

                Divider()

                CycleProgress(tasks: tasks)
                    .frame(maxWidth: 250)
            }
        }
        .padding(16)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(SeqraTheme.divider))
    }
}

struct CycleTaskList: View {
    let tasks: [PlannerTask]
    let onSelect: (PlannerTask) -> Void

    private var groups: [(title: String, tasks: [PlannerTask])] {
        [
            ("进行中", tasks.filter { $0.status == .active }),
            ("待开始", tasks.filter { $0.status == .todo || $0.status == .planning }),
            ("已完成", tasks.filter { $0.status == .done })
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("任务分布")
                    .font(.headline)
                Spacer()
                Text("\(tasks.count) 个任务")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            if tasks.isEmpty {
                Text("当前周期还没有任务")
                    .font(.callout)
                    .foregroundStyle(SeqraTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 16)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(groups, id: \.title) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(group.title)
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Text("\(group.tasks.count)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SeqraTheme.secondaryText)
                            }

                            if group.tasks.isEmpty {
                                Text("暂无任务")
                                    .font(.caption)
                                    .foregroundStyle(SeqraTheme.secondaryText)
                                    .padding(.vertical, 4)
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(group.tasks) { task in
                                        CycleTaskRow(task: task, onSelect: onSelect)
                                        if task.id != group.tasks.last?.id {
                                            Divider().opacity(0.55)
                                        }
                                    }
                                }
                            }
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

struct CycleProgress: View {
    let tasks: [PlannerTask]

    private var completedCount: Int { tasks.filter { $0.status == .done }.count }
    private var totalCount: Int { tasks.count }
    private var progress: Double {
        guard totalCount > 0 else { return 0 }
        return Double(completedCount) / Double(totalCount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("完成率")
                    .font(.subheadline.weight(.semibold))
                Text("\(completedCount) / \(totalCount)")
                    .font(.callout.weight(.bold).monospacedDigit())
                    .foregroundStyle(SeqraTheme.accent)
            }
            ProgressView(value: progress)
                .tint(SeqraTheme.accent)
            Text("完成任务数 / 周期任务总数")
                .font(.caption)
                .foregroundStyle(SeqraTheme.secondaryText)
        }
    }
}

struct CycleModuleDistribution: View {
    let tasks: [PlannerTask]

    private var moduleGroups: [(module: String, tasks: [PlannerTask])] {
        Dictionary(grouping: tasks, by: \.module)
            .map { (module: $0.key, tasks: $0.value) }
            .sorted { lhs, rhs in
                lhs.tasks.count == rhs.tasks.count ? lhs.module < rhs.module : lhs.tasks.count > rhs.tasks.count
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("模块任务分布")
                    .font(.headline)
                Spacer()
                Text("辅助观察")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            if moduleGroups.isEmpty {
                Text("当前周期还没有模块分布")
                    .font(.callout)
                    .foregroundStyle(SeqraTheme.secondaryText)
            } else {
                VStack(spacing: 9) {
                    ForEach(moduleGroups, id: \.module) { group in
                        HStack(spacing: 10) {
                            Text(group.module)
                                .font(.subheadline)
                                .lineLimit(1)
                            ProgressView(value: Double(group.tasks.count), total: Double(max(tasks.count, 1)))
                                .tint(SeqraTheme.accent)
                            Text("\(group.tasks.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(SeqraTheme.secondaryText)
                                .frame(width: 24, alignment: .trailing)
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

private struct CycleTaskRow: View {
    let task: PlannerTask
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
                    Text("\(task.module) · \(task.status.rawValue)")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                Spacer(minLength: 8)
                Text(task.start.formatted(.dateTime.month().day()))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(SeqraTheme.secondaryText)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct CycleMetric: View {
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
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .padding(.horizontal, 2)
    }
}
