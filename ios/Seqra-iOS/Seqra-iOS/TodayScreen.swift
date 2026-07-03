import SwiftUI

// MARK: - Today Screen (Phase 3A)

struct TodayScreen: View {
    @State private var selectedDate = Date()

    var body: some View {
        ZStack {
            Rectangle()
                .fill(appBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                dateBar
                emptyState
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("今日任务")
                .font(.title2.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.text)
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
                    if Calendar.current.isDateInToday(selectedDate) {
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

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(SeqraIOSPalette.tertiaryText)
            Text("今天还没有任务")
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
