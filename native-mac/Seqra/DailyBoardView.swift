import SwiftUI

struct DailyBoardView: View {
    @EnvironmentObject private var store: PlannerStore
    let repository: DailyBoardRepository
    let onEditTask: (PlannerTask) -> Void
    let onClose: () -> Void

    @State private var selectedDate = Date().startOfDay
    @State private var dailyItems: [DailyTaskItem] = []
    @State private var isLoading = false
    @State private var showAddSheet = false
    @State private var duplicateMessage: String?
    @State private var itemToRemove: DailyTaskItem?
    @State private var draggingItemId: String?

    private let headerControlHeight: CGFloat = 52

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider().padding(.horizontal, -20)
            taskList
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .background(SeqraTheme.appBackground)
        .onAppear { loadDailyItems() }
        .onChange(of: selectedDate) { _, _ in
            draggingItemId = nil
            loadDailyItems()
        }
        .sheet(isPresented: $showAddSheet) {
            AddToDailyBoardSheet(
                date: selectedDate,
                alreadyAddedTaskIds: Set(dailyItems.map { $0.placement.taskId }),
                onAdd: { taskId in addTask(taskId) },
                onDismiss: { showAddSheet = false }
            )
            .environmentObject(store)
        }
        .overlay(alignment: .bottom) {
            if let msg = duplicateMessage {
                duplicateToast(msg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(SeqraMotion.selection, value: duplicateMessage)
        .alert("从今日移除", isPresented: isConfirmingRemove) {
            Button("取消", role: .cancel) {
                itemToRemove = nil
            }
            Button("从今日移除", role: .destructive) {
                if let item = itemToRemove {
                    removeTask(item)
                }
            }
        } message: {
            Text("仅从今日任务中移除，不会删除原任务。\n之后仍可从「添加任务」重新加入。")
        }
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

            Text("今日任务")
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)

            addTaskButton

            Spacer(minLength: 12)

            dateNavigation

            DateSelectorButton(title: "选择日期", date: $selectedDate)
                .frame(width: 218)
        }
    }

    private var addTaskButton: some View {
        Button {
            duplicateMessage = nil
            showAddSheet = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                Text("添加任务")
                    .font(.callout.weight(.bold))
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
    }

    private var dateNavigation: some View {
        HStack(spacing: 6) {
            Button {
                selectedDate = Calendar.planner.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("前一天")

            Button("今天") {
                selectedDate = Date().startOfDay
            }
            .font(.callout.weight(.bold))
            .frame(height: 34)
            .padding(.horizontal, 10)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(SeqraTheme.controlStroke, lineWidth: 1))
            .buttonStyle(.plain)
            .help("回到今天")

            Button {
                selectedDate = Calendar.planner.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .help("后一天")
        }
    }

    // MARK: - Task List

    @ViewBuilder
    private var taskList: some View {
        if isLoading {
            VStack {
                Spacer()
                ProgressView().controlSize(.small)
                Spacer()
            }
        } else if dailyItems.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(dailyItems) { item in
                        DailyTaskCard(
                            item: item,
                            onTap: { onEditTask(item.task) },
                            onRemove: { itemToRemove = item }
                        )
                        .onDrag {
                            draggingItemId = item.id
                            return NSItemProvider(object: item.id as NSString)
                        }
                        .onDrop(
                            of: [.text],
                            delegate: DailyDropDelegate(
                                item: item,
                                items: dailyItems,
                                draggingItemId: $draggingItemId,
                                onReorder: { reorderDailyItems($0) },
                                onCommit: { persistOrder() }
                            )
                        )
                    }
                }
                .padding(.bottom, 20)
                .animation(SeqraMotion.grid, value: dailyItems.map(\.id))
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "tray")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(SeqraTheme.secondaryText)
            Text(isToday ? "今天还没有任务" : "这一天没有任务")
                .font(.title3.weight(.semibold))
                .foregroundStyle(SeqraTheme.text)
            Text(isToday ? "点击「添加任务」从现有任务中选择" : "可以切换到其他日期查看")
                .font(.callout)
                .foregroundStyle(SeqraTheme.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 80)
    }

    // MARK: - Drag Reorder

    private func reorderDailyItems(_ reordered: [DailyTaskItem]) {
        dailyItems = reordered
    }

    // MARK: - Helpers

    private var isToday: Bool {
        Calendar.planner.isDateInToday(selectedDate)
    }

    private var isConfirmingRemove: Binding<Bool> {
        Binding(get: { itemToRemove != nil }, set: { if !$0 { itemToRemove = nil } })
    }

    private func loadDailyItems() {
        draggingItemId = nil
        isLoading = true
        let repo = repository
        let date = selectedDate
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let items = try repo.fetchDailyTaskItems(date: date)
                DispatchQueue.main.async {
                    dailyItems = items
                    isLoading = false
                }
            } catch {
                DispatchQueue.main.async {
                    dailyItems = []
                    isLoading = false
                }
            }
        }
    }

    private func addTask(_ taskId: String) {
        let repo = repository
        let date = selectedDate
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try repo.addTaskToDailyBoard(taskId: taskId, date: date)
                DispatchQueue.main.async {
                    showAddSheet = false
                    loadDailyItems()
                }
            } catch {
                DispatchQueue.main.async {
                    if error is SQLiteDailyBoardRepository.RepositoryError {
                        showToast("该任务已在今日任务中")
                    } else {
                        showToast("添加失败，请稍后重试")
                        NSLog("[DailyBoard] addTask error: \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    private func removeTask(_ item: DailyTaskItem) {
        let repo = repository
        let date = selectedDate
        let taskId = item.placement.taskId
        itemToRemove = nil
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try repo.removeTaskFromDailyBoard(taskId: taskId, date: date)
                DispatchQueue.main.async {
                    loadDailyItems()
                }
            } catch {
                NSLog("[DailyBoard] removeTask error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    showToast("移除失败，请稍后重试")
                    loadDailyItems()
                }
            }
        }
    }

    private func persistOrder() {
        let repo = repository
        let date = selectedDate
        let orderedIds = dailyItems.map { $0.placement.taskId }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try repo.updateDailyOrder(date: date, orderedTaskIds: orderedIds)
            } catch {
                NSLog("[DailyBoard] persistOrder error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    showToast("排序保存失败")
                    loadDailyItems()
                }
            }
        }
    }

    private func showToast(_ message: String) {
        duplicateMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(SeqraMotion.selection) {
                duplicateMessage = nil
            }
        }
    }

    private func duplicateToast(_ message: String) -> some View {
        Text(message)
            .font(.callout.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(SeqraTheme.accent, in: RoundedRectangle(cornerRadius: 8))
            .padding(.bottom, 24)
    }
}

// MARK: - Daily Drop Delegate

private struct DailyDropDelegate: DropDelegate {
    let item: DailyTaskItem
    let items: [DailyTaskItem]
    @Binding var draggingItemId: String?
    let onReorder: ([DailyTaskItem]) -> Void
    let onCommit: () -> Void

    func dropEntered(info: DropInfo) {
        guard let draggingId = draggingItemId, draggingId != item.id else { return }

        guard let fromIndex = items.firstIndex(where: { $0.id == draggingId }),
              let toIndex = items.firstIndex(where: { $0.id == item.id }) else { return }

        var reordered = items
        let moved = reordered.remove(at: fromIndex)
        reordered.insert(moved, at: toIndex)
        onReorder(reordered)
    }

    func dropExited(info: DropInfo) {
        // Drag left this card — no-op, dropEntered handles reorder
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingItemId = nil
        onCommit()
        return true
    }
}

// MARK: - Daily Task Card

private let dailyCardCornerRadius: CGFloat = 10

struct DailyTaskCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let item: DailyTaskItem
    let onTap: () -> Void
    let onRemove: () -> Void

    @State private var isHovering = false

    private var isDarkCard: Bool { colorScheme == .dark }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                HStack(alignment: .center, spacing: 0) {
                    // Left priority strip
                    RoundedRectangle(cornerRadius: 4)
                        .fill(item.task.priority.stripColor)
                        .frame(width: 4, height: 50)
                        .padding(.trailing, 14)

                    // Left info area
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.task.title)
                            .font(.system(size: 15.5, weight: .semibold))
                            .lineLimit(1)
                            .foregroundStyle(SeqraTheme.text)

                        HStack(spacing: 4) {
                            statusBadge
                                .scaleEffect(0.92)
                            Text("\(item.task.module) · \(item.task.owner)")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(SeqraTheme.secondaryText)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 260, alignment: .leading)

                    // Vertical divider
                    Rectangle()
                        .fill(SeqraTheme.divider)
                        .frame(width: 1, height: 50)
                        .padding(.horizontal, 18)

                    // Right note area
                    let note = item.task.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    Text(note.isEmpty ? "暂无便签" : note)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(note.isEmpty ? SeqraTheme.secondaryText.opacity(0.4) : SeqraTheme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .contentShape(RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous))
            }
            .buttonStyle(.plain)

            if isHovering {
                removeButton
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .background(cardBackground)
        .overlay(cardBorder)
        .clipShape(RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous))
        .onHover { hovering in
            withAnimation(SeqraMotion.reveal) {
                isHovering = hovering
            }
        }
    }

    private var cardBackground: some View {
        ZStack {
            RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous)
                .fill(isDarkCard ? SeqraTheme.darkTaskCardGlassBase : SeqraTheme.lightTaskCardGlassBase)
            RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous)
                .fill(item.task.noteColor.signal.opacity(isDarkCard ? SeqraTheme.darkTaskCardTintOpacity : SeqraTheme.lightTaskCardTintOpacity))
            RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous)
                .fill(item.task.noteColor.background.opacity(isDarkCard ? SeqraTheme.darkTaskCardWashOpacity : SeqraTheme.lightTaskCardWashOpacity))
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: dailyCardCornerRadius, style: .continuous)
            .strokeBorder(
                isHovering ? SeqraTheme.accent.opacity(0.28) : SeqraTheme.controlStroke,
                lineWidth: 1
            )
    }

    private var removeButton: some View {
        Button {
            onRemove()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(SeqraTheme.secondaryText.opacity(0.55))
        }
        .buttonStyle(.plain)
        .padding(.top, -2)
        .padding(.trailing, -2)
        .help("从今日移除")
    }

    private var statusBadge: some View {
        Text(item.task.status.rawValue)
            .font(.caption2.weight(.bold))
            .foregroundStyle(statusTextColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(statusBgColor, in: RoundedRectangle(cornerRadius: 4))
    }

    private var statusBgColor: Color {
        switch item.task.status {
        case .done: return Color.green.opacity(0.15)
        case .active: return SeqraTheme.accent.opacity(0.15)
        case .planning: return Color.orange.opacity(0.15)
        case .todo: return SeqraTheme.controlFill
        }
    }

    private var statusTextColor: Color {
        switch item.task.status {
        case .done: return .green
        case .active: return SeqraTheme.accent
        case .planning: return .orange
        case .todo: return SeqraTheme.secondaryText
        }
    }
}
