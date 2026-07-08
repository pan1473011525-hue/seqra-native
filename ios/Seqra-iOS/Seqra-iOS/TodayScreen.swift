import SwiftUI

// MARK: - Today Screen (Phase 3C)

struct TodayScreen: View {
    let tasks: [TaskItem]
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void
    let onDetailVisibilityChange: (Bool) -> Void

    @State private var selectedDate = Date()
    @State private var showSummary = false
    @State private var showAddSheet = false
    @State private var removeError: String?
    @State private var todayItems: [DailyTaskItem] = []
    @State private var refreshID = UUID()
    @State private var openSwipeId: String?

    private var dateString: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: selectedDate)
    }

    private func loadItems() -> [DailyTaskItem] {
        let placements = DailyPlacementStore.shared.effectivePlacements(for: dateString)
        var items: [DailyTaskItem] = []
        for placement in placements {
            if let task = tasks.first(where: { $0.id.uuidString == placement.taskId }) {
                items.append(DailyTaskItem(placement: placement, task: task))
            }
        }
        return items
    }

    private func refreshItems() {
        todayItems = loadItems()
    }

    private var isToday: Bool { Calendar.current.isDateInToday(selectedDate) }

    var body: some View {
        let _ = refreshID
        ZStack {
            Rectangle()
                .fill(appBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                dateBar

                if let err = removeError {
                    Text(err)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SeqraIOSPalette.red)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SeqraIOSPalette.red.opacity(0.08))
                        .padding(.horizontal, 20)
                }

                if todayItems.isEmpty {
                    emptyState
                } else {
                    taskList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { todayItems = loadItems() }
        .onChange(of: dateString) { _ in todayItems = loadItems() }
        .onChange(of: tasks.count) { _ in todayItems = loadItems() }
        .onChange(of: showAddSheet) { _ in if !showAddSheet { todayItems = loadItems() } }
        .navigationDestination(isPresented: $showSummary) {
            SummaryScreen(tasks: tasks, onOpen: onOpen, onEdit: onEdit)
        }
        .onChange(of: showSummary) { _, newValue in
            onDetailVisibilityChange(newValue)
        }
        .sheet(isPresented: $showAddSheet) {
            AddToDailyBoardSheet(
                date: dateString,
                tasks: tasks,
                todayPlacements: DailyPlacementStore.shared.placements(for: dateString),
                onAdd: { taskId in
                    let mutation = PendingDailyPlacementMutation(
                        id: UUID().uuidString,
                        type: .add,
                        date: dateString,
                        taskId: taskId,
                        placementId: "local-\(UUID().uuidString)",
                        createdAt: Date()
                    )
                    DailyPlacementMutationStore.shared.append(mutation)
                }
            )
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("今日任务")
                .font(.title2.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.text)
            if todayItems.count > 0 {
                Text("\(todayItems.count) 项")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.blue)
            }
            Spacer()
            Button {
                showSummary = true
            } label: {
                Text("任务总结")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.pullText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(SeqraIOSPalette.pullBackground, in: Capsule())
                    .overlay(Capsule().stroke(SeqraIOSPalette.blue.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                showAddSheet = true
            } label: {
                Text("添加")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.pullText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(SeqraIOSPalette.pullBackground, in: Capsule())
                    .overlay(Capsule().stroke(SeqraIOSPalette.blue.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Date Bar

    private var dateBar: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    selectedDate = dayBefore(selectedDate)
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SeqraIOSPalette.blue)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    selectedDate = Date()
                }
            } label: {
                Text(formattedDate)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(isToday ? SeqraIOSPalette.blue : SeqraIOSPalette.text)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    selectedDate = dayAfter(selectedDate)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SeqraIOSPalette.blue)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(SeqraIOSPalette.controlSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
                )
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    // MARK: - Task List

    private var taskList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(todayItems) { item in
                    SwipeActionRow(
                        id: item.placement.id,
                        actionTitle: "移除",
                        actionSystemImage: "trash",
                        openSwipeId: $openSwipeId,
                        onAction: { removeItem(item) },
                        onTapContent: { onOpen(item.task) }
                    ) {
                        TaskCard(task: item.task, density: .todo)
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.bottom, 18)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 8).onChanged { _ in openSwipeId = nil }
        )
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(SeqraIOSPalette.tertiaryText)
            Text(isToday ? "今天还没有任务" : "当天没有任务")
                .font(.headline)
                .foregroundStyle(SeqraIOSPalette.text)
            Text("稍后可以从任务看板加入今日任务")
                .font(.subheadline)
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func removeItem(_ item: DailyTaskItem) {
        if item.placement.id.hasPrefix("local-") {
            // Local add that was never synced — just delete the pending add mutation
            let pending = DailyPlacementMutationStore.shared.loadAll()
            if let addMutation = pending.first(where: { $0.type == .add && $0.placementId == item.placement.id }) {
                DailyPlacementMutationStore.shared.remove(id: addMutation.id)
            }
        } else {
            // Server placement — write pending remove
            let mutation = PendingDailyPlacementMutation(
                id: UUID().uuidString,
                type: .remove,
                date: dateString,
                taskId: item.task.id.uuidString,
                placementId: item.placement.id,
                createdAt: Date()
            )
            DailyPlacementMutationStore.shared.append(mutation)
        }
        refreshItems()
    }

    // MARK: - Helpers

    private var appBackground: LinearGradient {
        SeqraIOSPalette.appBackground
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: selectedDate)
    }

    private func dayBefore(_ date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
    }

    private func dayAfter(_ date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date
    }
}
