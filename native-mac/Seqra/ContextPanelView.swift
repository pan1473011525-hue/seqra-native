import SwiftUI

/// Seqra 2.0 Context Panel 壳层。
/// 当前阶段只建立稳定的右侧面板边界，不新增任务字段，也不改变现有编辑 sheet 行为。
struct ContextPanelView: View {
    let selectedTask: PlannerTask?
    let onEdit: (PlannerTask) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Context")
                    .font(.headline.weight(.bold))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("关闭详情面板")
            }

            if let selectedTask {
                Text(selectedTask.title)
                    .font(.title3.weight(.bold))
                    .lineLimit(3)
                Text("\(selectedTask.module) · \(selectedTask.status.rawValue)")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                Text("\(selectedTask.start.formatted(.dateTime.year().month().day())) – \(selectedTask.end.formatted(.dateTime.year().month().day()))")
                    .font(.caption)
                    .foregroundStyle(SeqraTheme.secondaryText)
                Button("编辑任务") {
                    onEdit(selectedTask)
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "sidebar.right")
                        .font(.title2)
                        .foregroundStyle(SeqraTheme.secondaryText)
                    Text("选择任务查看上下文")
                        .font(.callout.weight(.semibold))
                    Text("Phase 1 先建立 Context Panel 的布局边界。")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer()
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SeqraTheme.panelBackground)
    }
}
