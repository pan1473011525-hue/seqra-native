import SwiftUI

// MARK: - Add to Daily Board Sheet

struct AddToDailyBoardSheet: View {
    let date: String
    let tasks: [TaskItem]
    let todayPlacements: [DailyTaskPlacement]
    let onAdd: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var errorMessage: String?
    @State private var isAdding = false

    private var alreadyAddedTaskIds: Set<String> {
        DailyPlacementStore.shared.activeTaskIds(for: date)
    }

    private var availableTasks: [TaskItem] {
        tasks.filter { task in
            task.deletedAt == nil
                && task.status != .done
                && !alreadyAddedTaskIds.contains(task.id.uuidString)
        }
    }

    private var filteredTasks: [TaskItem] {
        guard !searchText.isEmpty else { return availableTasks }
        let q = searchText.localizedLowercase
        return availableTasks.filter {
            $0.title.localizedLowercase.contains(q)
                || $0.module.localizedLowercase.contains(q)
                || $0.owner.localizedLowercase.contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Rectangle()
                    .fill(SeqraIOSPalette.appBackground)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    if let error = errorMessage {
                        Text(error)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SeqraIOSPalette.red)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SeqraIOSPalette.red.opacity(0.08))
                    }

                    if filteredTasks.isEmpty {
                        VStack(spacing: 12) {
                            Spacer()
                            Image(systemName: "tray")
                                .font(.system(size: 40, weight: .light))
                                .foregroundStyle(SeqraIOSPalette.tertiaryText)
                            Text(searchText.isEmpty ? "暂无可添加任务" : "未找到匹配任务")
                                .font(.headline)
                                .foregroundStyle(SeqraIOSPalette.text)
                            Text(searchText.isEmpty ? "所有未完成任务已在今日列表中" : "请尝试其他关键词")
                                .font(.subheadline)
                                .foregroundStyle(SeqraIOSPalette.secondaryText)
                            Spacer()
                        }
                    } else {
                        List {
                            ForEach(filteredTasks) { task in
                                Button {
                                    addTask(task)
                                } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(StatusPillColor.forStatus(task.status))
                                            .frame(width: 4)
                                            .frame(maxHeight: .infinity)

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(task.title)
                                                .font(.body.weight(.semibold))
                                                .foregroundStyle(SeqraIOSPalette.text)
                                                .lineLimit(2)
                                            HStack(spacing: 6) {
                                                Text(task.module)
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(SeqraIOSPalette.secondaryText)
                                                if !task.owner.isEmpty {
                                                    Text("·").foregroundStyle(SeqraIOSPalette.tertiaryText)
                                                    Text(task.owner)
                                                        .font(.caption)
                                                        .foregroundStyle(SeqraIOSPalette.tertiaryText)
                                                }
                                            }
                                        }
                                        Spacer()
                                        if isAdding {
                                            ProgressView()
                                        } else {
                                            Image(systemName: "plus.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(SeqraIOSPalette.blue)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                                .disabled(isAdding)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索任务")
                    }
                }
            }
            .navigationTitle("添加到今日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(SeqraIOSPalette.blue)
                }
            }
        }
    }

    private func addTask(_ task: TaskItem) {
        guard !isAdding else { return }
        errorMessage = nil
        isAdding = true

        Task {
            do {
                try await onAdd(task.id.uuidString)
                await MainActor.run {
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    isAdding = false
                    errorMessage = "已先保存到本机，连接 Mac 后会同步"
                }
            }
        }
    }
}

private enum StatusPillColor {
    static func forStatus(_ status: TaskStatus) -> Color {
        switch status {
        case .done: return SeqraIOSPalette.green
        case .active: return SeqraIOSPalette.blue
        case .todo: return SeqraIOSPalette.secondaryText
        case .planning: return SeqraIOSPalette.orange
        }
    }
}
