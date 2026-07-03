import SwiftUI

/// Placeholder view for the Today tab — will be replaced with full daily board in Phase 3+.
struct TodayPlaceholderView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "calendar.circle.fill")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(SeqraIOSPalette.blue)
            Text("今日任务")
                .font(.title2.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
            Text("即将上线")
                .font(.subheadline)
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
