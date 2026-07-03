import SwiftUI

// MARK: - Today Screen (Phase 3C)

struct TodayScreen: View {
    let tasks: [TaskItem]
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void

    @State private var selectedDate = Date()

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
                VStack(spacing: 2) {
                    Text(formattedDate)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.text)
                    if isToday {
                        Text("今天")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(SeqraIOSPalette.blue)
                    }
                }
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
                    TodayTaskCard(item: item, onOpen: onOpen, onEdit: onEdit)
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

// MARK: - Today Task Card

private struct TodayTaskCard: View {
    let item: DailyTaskItem
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void

    var body: some View {
        Button {
            onOpen(item.task)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.task.title)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(SeqraIOSPalette.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 6) {
                            Text(item.task.module)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(SeqraIOSPalette.secondaryText)
                            if !item.task.owner.isEmpty {
                                Text("·")
                                    .foregroundStyle(SeqraIOSPalette.tertiaryText)
                                Text(item.task.owner)
                                    .font(.caption)
                                    .foregroundStyle(SeqraIOSPalette.tertiaryText)
                            }
                            Spacer(minLength: 4)
                            statusBadge
                        }
                    }
                }

                if !item.task.note.isEmpty {
                    Text(item.task.note)
                        .font(.caption)
                        .foregroundStyle(SeqraIOSPalette.text.opacity(0.68))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(SeqraIOSPalette.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(TodayCardButtonStyle())
    }

    private var statusBadge: some View {
        Text(item.task.status.rawValue)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(statusColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(statusColor.opacity(0.12))
            .clipShape(Capsule())
    }

    private var statusColor: Color {
        switch item.task.status {
        case .done:   return SeqraIOSPalette.green
        case .active: return SeqraIOSPalette.blue
        case .todo:   return SeqraIOSPalette.secondaryText
        case .planning: return SeqraIOSPalette.orange
        }
    }
}

private struct TodayCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}
