import SwiftUI

/// Seqra 2.0 回收站（spec §2.9）。
///
/// 标题由 WorkspaceHeaderView 提供；本页含说明行、顶部"清空回收站"、
/// 已删任务行（标题 / 删除时间 / 所属 Space + 恢复 / 彻底删除）与空态。
/// 任务将在 15 天后自动彻底删除（PlannerStore.trashRetentionDays）。
struct TrashPage: View {
    @EnvironmentObject private var store: PlannerStore

    @State private var showClearAllConfirm = false
    @State private var pendingPermanentDelete: PlannerTask?
    @FocusState private var focusedTaskID: UUID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                headerRow

                if trashedTasks.isEmpty {
                    EmptyStateView(
                        icon: "trash",
                        text: "回收站是空的",
                        detail: "删除的任务至少保留 15 天，可在清理前恢复。"
                    )
                    .padding(.top, 40)
                } else {
                    VStack(spacing: SeqraTheme.spacing8) {
                        ForEach(trashedTasks) { task in
                            trashRow(task)
                        }
                    }
                }
            }
            .padding(24)
        }
        .seqraPlainScroll()
        .seqraPlainScroll()
        .background(GlassWorkspaceBackground())
        .alert("清空回收站", isPresented: $showClearAllConfirm) {
            Button("全部彻底删除", role: .destructive) {
                permanentlyDeleteAll()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("回收站中的 \(trashedTasks.count) 项任务将被永久删除，无法恢复。")
        }
        .alert("彻底删除任务", isPresented: permanentDeleteBinding, presenting: pendingPermanentDelete) { task in
            Button("彻底删除", role: .destructive) {
                store.permanentlyDelete(task)
                pendingPermanentDelete = nil
            }
            Button("取消", role: .cancel) {
                pendingPermanentDelete = nil
            }
        } message: { task in
            Text("「\(task.title)」将被永久删除，无法恢复。")
        }
    }

    // MARK: - Header

    /// 说明行 + 顶部"清空回收站"。
    private var headerRow: some View {
        HStack(alignment: .center) {
            Text("至少保留 15 天；启动时清理到期任务")
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)

            Spacer()

            if !trashedTasks.isEmpty {
                Button {
                    showClearAllConfirm = true
                } label: {
                    Text("清空回收站")
                        .foregroundStyle(SeqraTheme.danger)
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
            }
        }
    }

    // MARK: - Rows

    /// 行 = 标题 + 删除时间 + 所属 Space；操作 = "恢复" 次按钮 + "彻底删除" 红字。
    private func trashRow(_ task: PlannerTask) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text("删除于 \(deletedDateLabel(task))")
                    if let spaceName = spaceName(for: task) {
                        Text("·")
                        Text(spaceName)
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textTertiary)
            }

            Spacer(minLength: 8)

            Button("恢复") {
                store.restore(task)
            }
            .buttonStyle(SecondaryButtonStyle(height: 26))

            Button("彻底删除") {
                pendingPermanentDelete = task
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(SeqraTheme.danger)
        }
        .focusable()
        .focused($focusedTaskID, equals: task.id)
        .onKeyPress(.delete) {
            pendingPermanentDelete = task
            return .handled
        }
        .accessibilityAction(named: Text("彻底删除")) { pendingPermanentDelete = task }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
        )
    }

    // MARK: - Data

    private var trashedTasks: [PlannerTask] {
        store.tasks
            .filter { $0.isDeleted }
            .sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    private func spaceName(for task: PlannerTask) -> String? {
        guard let sid = task.spaceID else { return nil }
        return store.spaces.first(where: { $0.id == sid })?.name
    }

    private func deletedDateLabel(_ task: PlannerTask) -> String {
        guard let deletedAt = task.deletedAt else { return "未知时间" }
        let calendar = Calendar.planner
        let month = calendar.component(.month, from: deletedAt)
        let day = calendar.component(.day, from: deletedAt)
        return "\(month)月\(day)日"
    }

    private var permanentDeleteBinding: Binding<Bool> {
        Binding(
            get: { pendingPermanentDelete != nil },
            set: { if !$0 { pendingPermanentDelete = nil } }
        )
    }

    private func permanentlyDeleteAll() {
        for task in trashedTasks {
            store.permanentlyDelete(task)
        }
    }
}
