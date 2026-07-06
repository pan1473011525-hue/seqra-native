import SwiftUI

// MARK: - Summary Screen (Phase 1: Shell)

struct SummaryScreen: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(SeqraIOSPalette.appBackground)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(SeqraIOSPalette.blue)
                Text("任务总结")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Text("后续将支持周 / 月 / 季度 / 年度统计与复制")
                    .font(.subheadline)
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("任务总结")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}
