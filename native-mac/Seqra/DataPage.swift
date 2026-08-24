import AppKit
import SwiftUI

/// Seqra 2.0 Data 页（spec §2.7）。
///
/// 范围 segmented（本周/本月/本季度，绑定 AppState.cycleMode，与 Cycle 页同一派生源）
/// + 范围导航（上一期/下一期/回到本期）。
/// 4 统计卡（任务总数/已完成/完成率/逾期）、状态分布堆叠条 + 图例、
/// Space 进度列表、周期汇报生成（迁移 1.x SummaryView 总结能力，P1-7）。
/// 全部统计过滤子任务（由 store.cycleStats / spaceStats 保证）。
struct DataPage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @State private var reportText: String?
    @State private var showCopiedToast = false
    @State private var selectedMetric: TaskMetricFilter?

    private var derived: DerivedCycle { appState.currentDerivedCycle }
    private var today: Date { Date().startOfDay }

    /// 当前范围内的执行任务（未删除、非子任务）。
    private var rangeTasks: [PlannerTask] {
        store.tasks(in: derived.interval)
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
                    controlArea
                    statCards
                    statusDistribution
                    spaceProgress
                    reportSection
                }
                // Bind the reading column to the workspace viewport, not to the
                // NSScrollView's transient content proposal. When a generated
                // report makes vertical scrolling necessary, the indicator may
                // appear without narrowing or recentering the page.
                .frame(width: stableContentWidth(in: viewport.size.width), alignment: .leading)
                .padding(.horizontal, SeqraTheme.spacing24)
                .padding(.vertical, SeqraTheme.spacing20)
                .frame(width: viewport.size.width, alignment: .top)
            }
            .seqraPlainScroll()
        }
        .background(SeqraTheme.appBackground)
        .overlay(alignment: .bottom) {
            if showCopiedToast {
                Text("已复制到剪贴板")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(SeqraTheme.accent, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(SeqraMotion.selection, value: showCopiedToast)
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("--seqra-report-generated"), reportText == nil {
                generateReport()
            }
        }
        #endif
    }

    private func stableContentWidth(in viewportWidth: CGFloat) -> CGFloat {
        min(860, max(0, viewportWidth - SeqraTheme.spacing24 * 2))
    }

    // MARK: - 顶部控制区（segmented + 范围导航）

    private var controlArea: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            modeSwitcher
            rangeNavigation
        }
    }

    /// §2.7 范围 segmented：本周 / 本月 / 本季度（与 Cycle 页同一 cycleMode 源）。
    private var modeSwitcher: some View {
        HStack {
            HStack(spacing: 2) {
                ForEach(CycleMode.allCases) { mode in
                    let selected = appState.cycleMode == mode
                    Button {
                        appState.cycleMode = mode
                    } label: {
                        Text(scopeTitle(for: mode))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(selected ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                selected ? SeqraTheme.accentSoft : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))

            Spacer()
        }
    }

    private func scopeTitle(for mode: CycleMode) -> String {
        switch mode {
        case .week: return "本周"
        case .month: return "本月"
        case .quarter: return "本季度"
        }
    }

    /// 范围导航行：前/后按钮固定在居中范围文本两侧，点击范围文本回到本期。
    private var rangeNavigation: some View {
        PeriodNavigationControl(
            title: derived.displayText,
            isCurrent: isCurrentPeriod,
            previous: appState.goToPreviousCycle,
            next: appState.goToNextCycle,
            returnToCurrent: appState.goToCurrentCycle,
            returnHelp: "回到\(appState.cycleMode.currentPeriodTitle)"
        )
    }

    private var isCurrentPeriod: Bool {
        today >= derived.interval.start && today <= derived.interval.end
    }

    // MARK: - §2.7 4 统计卡

    private var currentStats: (total: Int, done: Int, overdue: Int) {
        store.cycleStats(mode: appState.cycleMode, anchor: appState.cycleAnchorDate).current
    }

    private var statCards: some View {
        let stats = currentStats
        let rate = stats.total > 0 ? Int((Double(stats.done) / Double(stats.total) * 100).rounded()) : 0

        return HStack(spacing: SeqraTheme.spacing12) {
            metricCard(.total) { StatCard(
                label: "任务总数",
                value: "\(stats.total)",
                unit: "个",
                trend: StatCard.Trend("本\(appState.cycleMode.currentPeriodTitle)范围", color: SeqraTheme.textTertiary)
            ) }
            metricCard(.done) { StatCard(
                label: "已完成",
                value: "\(stats.done)",
                unit: "个",
                trend: StatCard.Trend("剩余 \(max(stats.total - stats.done, 0)) 个", color: SeqraTheme.textTertiary)
            ) }
            metricCard(.progress) { StatCard(
                label: "完成率",
                value: "\(rate)",
                unit: "%",
                trend: StatCard.Trend(rate >= 60 ? "进展良好" : "继续加油", color: rate >= 60 ? SeqraTheme.success : SeqraTheme.warning)
            ) }
            metricCard(.overdue) { StatCard(
                label: "逾期",
                value: "\(stats.overdue)",
                unit: "个",
                trend: StatCard.Trend(stats.overdue > 0 ? "需要关注" : "无逾期", color: stats.overdue > 0 ? SeqraTheme.danger : SeqraTheme.textTertiary)
            ) }
        }
    }

    private func metricCard<Content: View>(_ metric: TaskMetricFilter, @ViewBuilder content: () -> Content) -> some View {
        Button { selectedMetric = metric } label: { content() }
            .buttonStyle(.plain)
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
            .help("查看\(metric.title)对应任务")
            .popover(isPresented: metricPopoverBinding(metric), arrowEdge: .bottom) {
                TaskMetricPopover(
                    title: metric.title,
                    color: metric.color,
                    tasks: metric.tasks(in: rangeTasks, today: today),
                    spaces: store.spaces
                )
            }
    }

    private func metricPopoverBinding(_ metric: TaskMetricFilter) -> Binding<Bool> {
        Binding(get: { selectedMetric == metric }, set: { if !$0 { selectedMetric = nil } })
    }

    // MARK: - §2.7 状态分布（横向堆叠条 + 图例行）

    /// 状态桶：完成（success）/ 进行（info）/ 规划+未开始（灰）/ 逾期（danger）。
    private struct StatusBucket: Identifiable {
        let id: String
        let label: String
        let count: Int
        let color: Color
    }

    private var statusBuckets: [StatusBucket] {
        let tasks = rangeTasks
        let done = tasks.filter { $0.status == .done }.count
        let overdue = tasks.filter { $0.displayStatus == .overdue }.count
        let active = tasks.filter { $0.displayStatus == .active }.count
        let planning = tasks.filter {
            $0.displayStatus == .planning || $0.displayStatus == .todo
        }.count
        return [
            StatusBucket(id: "done", label: "已完成", count: done, color: SeqraTheme.success),
            StatusBucket(id: "active", label: "进行中", count: active, color: SeqraTheme.info),
            StatusBucket(id: "planning", label: "规划中", count: planning, color: SeqraTheme.textTertiary),
            StatusBucket(id: "overdue", label: "逾期", count: overdue, color: SeqraTheme.danger)
        ]
    }

    private var statusDistribution: some View {
        let buckets = statusBuckets
        let total = buckets.map(\.count).reduce(0, +)

        return VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            Text("状态分布")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
                // 横向堆叠条
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        if total == 0 {
                            Capsule()
                                .fill(SeqraTheme.progressTrack)
                        } else {
                            ForEach(buckets) { bucket in
                                if bucket.count > 0 {
                                    RoundedRectangle(cornerRadius: 2.5)
                                        .fill(bucket.color)
                                        .frame(width: max(6, geo.size.width * Double(bucket.count) / Double(total)))
                                }
                            }
                        }
                    }
                }
                .frame(height: 10)
                .clipShape(Capsule())

                // 图例行：色点 + 标签 + 计数
                HStack(spacing: SeqraTheme.spacing16) {
                    ForEach(buckets) { bucket in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(bucket.color)
                                .frame(width: 8, height: 8)
                            Text(bucket.label)
                                .font(.system(size: 11))
                                .foregroundStyle(SeqraTheme.textSecondary)
                            Text("\(bucket.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(SeqraTheme.textPrimary)
                                .monospacedDigit()
                        }
                    }
                    Spacer()
                }
            }
            .padding(14)
            .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                    .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
            )
        }
    }

    // MARK: - §2.7 Space 进度

    private var activeSpaces: [ProjectRecord] {
        store.spaces.filter { $0.deletedAt == nil }
    }

    private var spaceProgress: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            Text("Space 进度")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            if activeSpaces.isEmpty {
                Text("暂无 Space")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            } else {
                VStack(spacing: SeqraTheme.spacing8) {
                    ForEach(Array(activeSpaces.enumerated()), id: \.element.id) { index, space in
                        spaceProgressRow(space, index: index)
                    }
                }
            }
        }
    }

    private func spaceProgressRow(_ space: ProjectRecord, index: Int) -> some View {
        let stats = store.spaceStats(for: space)
        let ratio = stats.total > 0 ? Double(stats.done) / Double(stats.total) : 0

        return HStack(spacing: SeqraTheme.spacing12) {
            Circle()
                .fill(spaceColor(space, index: index))
                .frame(width: 8, height: 8)

            Text(space.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SeqraTheme.textPrimary)
                .lineLimit(1)
                .frame(width: 160, alignment: .leading)

            ProgressBar(value: ratio, tint: stats.done == stats.total && stats.total > 0 ? SeqraTheme.success : SeqraTheme.accent)

            Text("\(stats.done)/\(stats.total)")
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
        )
    }

    /// Space 颜色：ProjectRecord.color（hex）优先，否则分支循环色（与 Space 页一致）。
    private func spaceColor(_ space: ProjectRecord, index: Int) -> Color {
        if let hex = space.color, let color = Color(hexString: hex) {
            return color
        }
        return SeqraTheme.branchHeaderColor(at: index)
    }

    // MARK: - §2.7 汇报生成（P1-7，迁移 1.x SummaryView 总结能力）

    private var reportSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            HStack {
                Text("周期汇报")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                if reportText != nil {
                    Button {
                        copyReport()
                    } label: {
                        LucideLabel("复制", symbol: "doc.on.doc")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                Button {
                    generateReport()
                } label: {
                    LucideLabel("生成\(appState.cycleMode.currentPeriodTitle)汇报", symbol: "doc.plaintext")
                }
                .buttonStyle(PrimaryButtonStyle())
            }

            if let reportText {
                // 汇报框保留初始阅读高度；长文本直接撑开，由页面唯一的外层滚动负责浏览。
                // 这避免容器内外同时出现滚动条，选择和复制文本也更顺畅。
                Text(reportText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading)
                .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusCard))
                .overlay(
                    RoundedRectangle(cornerRadius: SeqraTheme.radiusCard)
                        .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
                )
            } else {
                Text("点击「生成\(appState.cycleMode.currentPeriodTitle)汇报」生成当前范围的纯文本工作总结。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
        }
    }

    private func generateReport() {
        reportText = buildReportText()
    }

    private func copyReport() {
        guard let reportText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(reportText, forType: .string)
        showCopiedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            showCopiedToast = false
        }
    }

    /// 生成面向工作回顾的中文汇报：只纳入本周期确实有更新的已启动任务，
    /// 以子任务步骤说明完成与持续推进，而非用任务数量、完成率等统计替代内容。
    private func buildReportText() -> String {
        var lines: [String] = []
        lines.append("\(reportTitle)（\(derived.displayText)）")

        let progressedTasks = rangeTasks.filter(hasSubstantiveActivity)
        let completedTasks = progressedTasks.filter { $0.status == .done && updatedInCurrentCycle($0) }
        let continuingTasks = progressedTasks.filter { $0.status != .done }

        if progressedTasks.isEmpty {
            lines.append("")
            lines.append("本周期未记录到已启动任务的实质更新或子任务步骤更新。")
            lines.append("仅创建、领取或维持原状态的任务未计入本次工作回顾。")
            return lines.joined(separator: "\n")
        }

        if !completedTasks.isEmpty {
            lines.append("")
            lines.append("已完成")
            for task in completedTasks.sorted(by: { $0.updatedAt > $1.updatedAt }) {
                let finishedSteps = completedStepsUpdatedThisCycle(for: task)
                let detail = finishedSteps.isEmpty
                    ? "本周期完成该任务"
                    : "完成步骤：\(finishedSteps.map(stepReportText).joined(separator: "、"))"
                lines.append("- \(task.title)：\(detail)")
            }
        }

        if !continuingTasks.isEmpty {
            lines.append("")
            lines.append("持续推进")
            for task in continuingTasks.sorted(by: { $0.updatedAt > $1.updatedAt }) {
                lines.append("- \(task.title)：\(progressNarrative(for: task))")
            }
        }

        let inactiveTasks = rangeTasks
            .filter { !$0.isDeleted && $0.status != .done && !hasSubstantiveActivity($0) }
            .sorted { $0.end < $1.end }
        if !inactiveTasks.isEmpty {
            lines.append("")
            lines.append("未计入进度")
            lines.append("以下任务在本周期没有记录到状态或步骤更新，仅作为待办保留：\(inactiveTasks.prefix(6).map(\.title).joined(separator: "、"))\(inactiveTasks.count > 6 ? "等 \(inactiveTasks.count) 项" : "")")
        }

        return lines.joined(separator: "\n")
    }

    /// 是否落在当前自然周期的闭区间内（周期派生以日期起止日为边界）。
    private func isInCurrentCycle(_ date: Date) -> Bool {
        date >= derived.interval.start && date <= derived.interval.end.addingTimeInterval(86_399)
    }

    private func updatedInCurrentCycle(_ task: PlannerTask) -> Bool {
        isInCurrentCycle(task.updatedAt)
    }

    private func createdInCurrentCycle(_ task: PlannerTask) -> Bool {
        isInCurrentCycle(task.createdAt)
    }

    /// 正文准入：父任务本周期有更新且不是“只领取未启动”，或至少有一个子任务在本期变更。
    private func hasSubstantiveActivity(_ task: PlannerTask) -> Bool {
        let steps = store.steps(for: task)
        let hasStepActivity = steps.contains { step in
            updatedInCurrentCycle(step) || createdInCurrentCycle(step)
                || (step.startedAt.map(isInCurrentCycle) ?? false)
                || (step.completedAt.map(isInCurrentCycle) ?? false)
        }
        let parentUpdatedAfterCreation = updatedInCurrentCycle(task) && task.updatedAt > task.createdAt
        let startedThisCycle = updatedInCurrentCycle(task) && task.status != .todo
        return hasStepActivity || parentUpdatedAfterCreation || startedThisCycle
    }

    private func completedStepsUpdatedThisCycle(for task: PlannerTask) -> [PlannerTask] {
        store.steps(for: task).filter { step in
            guard step.status == .done else { return false }
            return isInCurrentCycle(step.completedAt ?? step.updatedAt)
        }
    }

    private func stepReportText(_ step: PlannerTask) -> String {
        var details: [String] = []
        if let startedAt = step.startedAt {
            details.append("开始 \(DateFormatter.plannerShortDateTime.string(from: startedAt))")
        }
        if let completedAt = step.completedAt {
            details.append("完成 \(DateFormatter.plannerShortDateTime.string(from: completedAt))")
        }
        if let minutes = step.actualDurationMinutes {
            details.append("耗时 \(reportDurationText(minutes))")
        }
        return details.isEmpty ? step.title : "\(step.title)（\(details.joined(separator: "，"))）"
    }

    private func reportDurationText(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) 分钟" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours) 小时" : "\(hours) 小时 \(remainder) 分钟"
    }

    private func progressNarrative(for task: PlannerTask) -> String {
        let steps = store.steps(for: task)
        let completedSteps = completedStepsUpdatedThisCycle(for: task)
        let changedOpenSteps = steps.filter { $0.status != .done && (updatedInCurrentCycle($0) || createdInCurrentCycle($0)) }
        var fragments: [String] = []

        if createdInCurrentCycle(task) && task.status != .todo {
            fragments.append("本周期启动")
        }
        if !completedSteps.isEmpty {
            fragments.append("完成步骤：\(completedSteps.map(stepReportText).joined(separator: "、"))")
        }
        if !changedOpenSteps.isEmpty {
            fragments.append("正在推进：\(changedOpenSteps.map(stepReportText).joined(separator: "、"))")
        }
        if fragments.isEmpty {
            fragments.append("已更新，当前状态为\(task.status.rawValue)")
        }
        if !steps.isEmpty {
            let doneCount = steps.filter { $0.status == .done }.count
            fragments.append("整体步骤 \(doneCount)/\(steps.count)")
        }
        return fragments.joined(separator: "；")
    }

    private var reportTitle: String {
        switch appState.cycleMode {
        case .week: return "本周工作汇报"
        case .month: return "本月工作汇报"
        case .quarter: return "本季度工作汇报"
        }
    }

    private func monthDay(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }
}

/// 周期与数据页共享的统计明细筛选。卡片只负责聚合，点击后用此筛选还原对应任务。
@MainActor
enum TaskMetricFilter: Hashable {
    case total, done, progress, overdue

    var title: String {
        switch self {
        case .total: return "任务总数"
        case .done: return "已完成任务"
        case .progress: return "完成率明细"
        case .overdue: return "逾期任务"
        }
    }

    var color: Color {
        switch self {
        case .total: return SeqraTheme.info
        case .done: return SeqraTheme.success
        case .progress: return SeqraTheme.accent
        case .overdue: return SeqraTheme.danger
        }
    }

    func tasks(in tasks: [PlannerTask], today: Date) -> [PlannerTask] {
        tasks.filter { task in
            switch self {
            case .total, .progress: return true
            case .done: return task.status == .done
            case .overdue: return task.displayStatus == .overdue
            }
        }
        .sorted { $0.end < $1.end }
    }
}

/// 统计卡的轻量明细层：只解释数字来源，不改变页面路由或当前筛选。
@MainActor
struct TaskMetricPopover: View {
    @EnvironmentObject private var appState: AppState

    let title: String
    let color: Color
    let tasks: [PlannerTask]
    let spaces: [ProjectRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                Text("\(tasks.count) 项")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            if tasks.isEmpty {
                Text("当前范围内没有对应任务")
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: 84)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(tasks) { task in
                            taskRow(task)
                            if task.id != tasks.last?.id {
                                Rectangle().fill(SeqraTheme.divider).frame(height: 1)
                            }
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .frame(width: 300)
        .background(SeqraTheme.panelBackground)
    }

    private func taskRow(_ task: PlannerTask) -> some View {
        Button {
            appState.selectTask(task)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(task.displayStatus == .overdue ? SeqraTheme.danger : SeqraTheme.statusColor(task.status))
                    .frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(SeqraTheme.textPrimary)
                        .lineLimit(1)
                    Text("\(spaceName(for: task)) · 截止 \(dateText(task.end)) · \(task.displayStatus.rawValue)")
                        .font(.system(size: 10))
                        .foregroundStyle(task.displayStatus == .overdue ? SeqraTheme.danger : SeqraTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .taskCardColorSurface(task, cornerRadius: 0)
        }
        .buttonStyle(.plain)
        .onTapGesture(count: 2) {
            appState.openTaskPage(focusing: task.displayStatus, selecting: task)
        }
        .contextMenu {
            Button("打开任务页") {
                appState.openTaskPage(focusing: task.displayStatus, selecting: task)
            }
            Button("编辑任务") {
                appState.requestEditTask(task)
            }
        }
    }

    private func spaceName(for task: PlannerTask) -> String {
        guard let id = task.spaceID else { return "暂不分类" }
        return spaces.first(where: { $0.id == id })?.name ?? "暂不分类"
    }

    private func dateText(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }
}
