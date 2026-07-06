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

    private var dateString: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: selectedDate)
    }

    private var todayItems: [DailyTaskItem] {
        let placements = DailyPlacementStore.shared.placements(for: dateString)
        var items: [DailyTaskItem] = []
        for placement in placements {
            if let task = tasks.first(where: { $0.id.uuidString == placement.taskId }) {
                items.append(DailyTaskItem(placement: placement, task: task))
            }
        }
        return items
    }

    private var isToday: Bool { Calendar.current.isDateInToday(selectedDate) }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(appBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                dateBar

                if todayItems.isEmpty {
                    emptyState
                } else {
                    taskList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
                    try await SyncService().addDailyTaskPlacement(date: dateString, taskId: taskId)
                    let _ = try await SyncService().fetchTasks()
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
                    Button { onOpen(item.task) } label: { TaskCard(task: item.task, density: .todo) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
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
