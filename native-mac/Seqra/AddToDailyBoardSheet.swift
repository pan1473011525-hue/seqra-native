import SwiftUI

struct AddToDailyBoardSheet: View {
    @EnvironmentObject private var store: PlannerStore
    let date: Date
    let alreadyAddedTaskIds: Set<String>
    let onAdd: (String) -> Void
    let onDismiss: () -> Void

    @State private var searchQuery = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if availableTasks.isEmpty {
                emptyBody
            } else {
                taskList
            }
        }
        .frame(width: 520, height: 540)
        .background(SeqraTheme.sidebarBackground)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("添加任务到今日")
                        .font(.headline.weight(.bold))
                    Text(DateFormatter.plannerShortDay.string(from: date))
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 34, height: 30)
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            }

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SeqraTheme.secondaryText)
                TextField("搜索任务...", text: $searchQuery)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
        }
        .padding(16)
    }

    // MARK: - Task List

    private var taskList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(availableTasks) { task in
                    let isAlreadyAdded = alreadyAddedTaskIds.contains(task.id.uuidString)
                    AddToDailyBoardRow(
                        task: task,
                        isAlreadyAdded: isAlreadyAdded,
                        onAdd: { onAdd(task.id.uuidString) }
                    )
                    Divider().padding(.leading, 12)
                }
            }
        }
    }

    private var emptyBody: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "tray")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(SeqraTheme.secondaryText)
            Text(searchQuery.isEmpty ? "没有可用任务" : "没有匹配的任务")
                .font(.callout.weight(.medium))
                .foregroundStyle(SeqraTheme.text)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Data

    private var availableTasks: [PlannerTask] {
        let tasks = store.tasks.filter { $0.deletedAt == nil && $0.status != .done }
        guard !searchQuery.isEmpty else { return tasks }
        let q = searchQuery.lowercased()
        return tasks.filter {
            $0.title.lowercased().contains(q)
                || $0.module.lowercased().contains(q)
                || $0.owner.lowercased().contains(q)
        }
    }
}

// MARK: - Row

private struct AddToDailyBoardRow: View {
    let task: PlannerTask
    let isAlreadyAdded: Bool
    let onAdd: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            priorityStrip

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(isAlreadyAdded ? SeqraTheme.secondaryText : SeqraTheme.text)

                HStack(spacing: 8) {
                    statusChip
                    moduleChip
                    ownerChip
                }
            }

            Spacer()

            if isAlreadyAdded {
                Text("已添加")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 4))
            } else {
                Button("添加") {
                    onAdd()
                }
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(PlannerGlass.accentMaterial, in: RoundedRectangle(cornerRadius: 6))
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var priorityStrip: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(task.priority.stripColor)
            .frame(width: 4)
            .padding(.vertical, 4)
    }

    private var statusChip: some View {
        Text(task.status.rawValue)
            .font(.caption2.weight(.bold))
            .foregroundStyle(statusTextColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(statusBgColor, in: RoundedRectangle(cornerRadius: 4))
    }

    private var statusBgColor: Color {
        switch task.status {
        case .done: return Color.green.opacity(0.15)
        case .active: return SeqraTheme.accent.opacity(0.15)
        case .planning: return Color.orange.opacity(0.15)
        case .todo: return SeqraTheme.controlFill
        }
    }

    private var statusTextColor: Color {
        switch task.status {
        case .done: return .green
        case .active: return SeqraTheme.accent
        case .planning: return .orange
        case .todo: return SeqraTheme.secondaryText
        }
    }

    private var moduleChip: some View {
        Text(task.module)
            .font(.caption2.weight(.medium))
            .foregroundStyle(SeqraTheme.secondaryText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 4))
    }

    private var ownerChip: some View {
        Text(task.owner)
            .font(.caption2.weight(.medium))
            .foregroundStyle(SeqraTheme.secondaryText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 4))
    }
}
