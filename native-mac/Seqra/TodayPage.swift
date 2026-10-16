import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Seqra 2.0 Today — personal daily workspace（spec §2.3 + v2 第 3/5/11 条）。
///
/// 区块顺序：主标题行（今日重点 🔥 20 bold + 日期/农历副文本）→ 按天日期导航行 →
/// 今日重点卡片 → 今日任务。
/// v2-11：问候头已删除；日期导航按天（appState.todayDate），今日重点按天隔离；
/// v2-5：今日时间线区块已删除；v2-3：今日重点任务不再重复出现在今日任务等其他区块。
struct TodayPage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    /// 已完成折叠区默认折叠。
    @State private var showsCompleted = false
    @State private var datePickerOpen = false
    /// 待确认移入回收站的任务（右键菜单触发）。
    @State private var taskPendingTrash: PlannerTask?
    @StateObject private var focusDrag = FocusDragSession()
    @State private var settledFocusTaskID: UUID?
    @State private var focusInheritanceNotice: FocusInheritanceNotice?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                titleRow
                dailyContent
            }
            .frame(maxWidth: .infinity)
            // 与共享顶栏使用同一 20pt 右边距，使“继承重点”和“新建任务”共用右侧对齐线。
            .padding(.horizontal, 32)
            .padding(.vertical, SeqraTheme.spacing12)
        }
        .seqraPlainScroll()
        .background(GlassWorkspaceBackground())
        .overlay(alignment: .bottom) {
            if let notice = focusInheritanceNotice {
                focusInheritanceToast(notice)
            }
        }
        .animation(SeqraMotion.selection, value: focusInheritanceNotice)
        .onAppear { store.loadTodayFocus(date: appState.todayDate) }
        .onDisappear { focusDrag.end() }
        .onChange(of: appState.todayDate) { _, _ in
            focusDrag.end()
            settledFocusTaskID = nil
            focusInheritanceNotice = nil
        }
        .onChange(of: store.todayFocusTaskIDs) { _, ids in
            if let id = focusDrag.taskID, !ids.contains(id) { focusDrag.end() }
        }
        .alert(
            "移到回收站？",
            isPresented: Binding(
                get: { taskPendingTrash != nil },
                set: { if !$0 { taskPendingTrash = nil } }
            ),
            presenting: taskPendingTrash
        ) { task in
            Button("移到回收站", role: .destructive) {
                withAnimation(SeqraMotion.listChange) {
                    store.moveToTrash(task)
                }
            }
            Button("取消", role: .cancel) {}
        } message: { task in
            Text("「\(task.title)」将移入回收站，15 天后自动彻底删除。")
        }
    }

    // MARK: - 1. 主标题行（今日重点 🔥 + 日期副文本）

    /// 页面顶部主标题行只保留今日重点状态；日期信息由下方统一周期导航独占承载。
    private var titleRow: some View {
        HStack(spacing: 16) {
            Text("今日重点").font(.system(size: 14, weight: .medium))
                .foregroundStyle(SeqraTheme.textPrimary)
            Text("\(focusTasks.count) 项").font(.system(size: 12)).foregroundStyle(SeqraTheme.textTertiary)
            Spacer(minLength: 8)
            dayNavigationRow
            Spacer(minLength: 8)
            Button(action: inheritPreviousDayFocus) {
                LucideLabel("继承重点", symbol: "calendar-sync", iconSize: 14)
            }.buttonStyle(QuietActionButtonStyle())
                .help("将前一天未完成的重点任务追加到当前日期")
        }.frame(height: 40)
    }

    /// 日期、重点卡片和今日任务继续使用居中的 860pt 内容网格；仅标题行操作延伸到页面右缘。
    private var dailyContent: some View {
        VStack(alignment: .leading, spacing: 36) {
            focusSection
            todayTasksSection
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 2. 按天日期导航行

    /// 前/后一天按钮固定在日期两侧；中央日期始终居中，点击即可回到今天。
    private var dayNavigationRow: some View {
        HStack(spacing: 12) {
            CycleNavigationButton(systemName: "chevron.left", accessibilityTitle: "前一天", action: appState.goToPreviousDay)
            HStack(spacing: 4) {
                Button { datePickerOpen = true } label: {
                    LucideIcon(symbol: "calendar", size: 14).frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .help("选择日期")
                .accessibilityLabel("选择日期")
                .popover(isPresented: $datePickerOpen) {
                    SeqraCalendarPopover(selection: $appState.todayDate, onDone: { datePickerOpen = false })
                }
                Button(action: appState.goToToday) {
                    Text(dayNavigationText)
                    .font(.system(size: 13, weight: .medium))
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("回到今天")
                .accessibilityLabel("回到今天，当前查看" + dayNavigationText)
            }
            .foregroundStyle(isViewingToday ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .frame(minWidth: 264)
            CycleNavigationButton(systemName: "chevron.right", accessibilityTitle: "后一天", action: appState.goToNextDay)
        }.fixedSize()
    }

    private var isViewingToday: Bool {
        appState.todayDate == appState.realTodayDate
    }

    /// 统一周期导航中的日期信息；当前日用强调色表达，不再重复出现“今天”字样。
    private var dayNavigationText: String {
        let date = appState.todayDate
        return "\(monthDay(date)) · \(weekdayText(date)) · 农历\(lunarText(date))"
    }

    // MARK: - 3. 今日重点（按 appState.todayDate 隔离）

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            if focusTasks.isEmpty {
                EmptyStateView(
                    icon: "flame",
                    text: "这一天还没有重点任务",
                    detail: "可继承前一天，或在任务上右键设为今日重点"
                )
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right")
                    Text(focusDrag.taskID == nil ? "拖动卡片调整顺序" : "移到卡片左侧或右侧，松手放置 · Esc 取消")
                }
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
                // 保持提示行高度不变，拖动时不挤动网格。
                .frame(height: 18)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], spacing: 24) {
                    ForEach(focusTasks) { task in focusCard(task) }
                }
            }
        }
        .animation(SeqraMotion.listChange, value: store.todayFocusTaskIDs)
    }

    private func inheritPreviousDayFocus() {
        let notice: FocusInheritanceNotice
        switch store.inheritPreviousDayFocus(to: appState.todayDate) {
        case let .inherited(count):
            notice = FocusInheritanceNotice(
                message: "已继承前一天的 \(count) 项重点任务",
                kind: .success
            )
        case .nothingToInherit:
            notice = FocusInheritanceNotice(
                message: "前一天没有未完成的重点任务",
                kind: .info
            )
        case .alreadyInherited:
            notice = FocusInheritanceNotice(
                message: "前一天的重点任务已全部继承",
                kind: .info
            )
        case let .failed(message):
            notice = FocusInheritanceNotice(message: message, kind: .error)
        }
        presentFocusInheritanceNotice(notice)
    }

    private func presentFocusInheritanceNotice(_ notice: FocusInheritanceNotice) {
        withAnimation(SeqraMotion.selection) {
            focusInheritanceNotice = notice
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard focusInheritanceNotice?.id == notice.id else { return }
            withAnimation(SeqraMotion.selection) {
                focusInheritanceNotice = nil
                settledFocusTaskID = nil
            }
        }
    }

    private func focusInheritanceToast(_ notice: FocusInheritanceNotice) -> some View {
        HStack(spacing: 6) {
            LucideIcon(symbol: notice.icon, size: 13)
            Text(notice.message)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(notice.backgroundColor, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .padding(.bottom, SeqraTheme.spacing24)
        .accessibilityElement(children: .combine)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// 今日重点：按 todayFocusTaskIDs 顺序引用原任务（不复制，已随 todayDate 自动刷新）。
    private var focusTasks: [PlannerTask] {
        let alive = store.executionTasks().filter { !$0.isDeleted }
        return store.todayFocusTaskIDs.compactMap { id in alive.first { $0.id == id } }
    }

    /// 两列网格按从左到右、从上到下排序；命中区域使用卡片实际宽度。
    private func focusCard(_ task: PlannerTask) -> some View {
        GeometryReader { geometry in
            let isSource = focusDrag.taskID == task.id
            let target = focusDrag.target.flatMap { $0.taskID == task.id ? $0 : nil }
            GlassFocusCard(task: task, onSelect: { appState.selectTask(task) }, onToggle: { toggleCompletion(task) })
                .taskPresentationSource(task.id)
                .opacity(isSource ? 0.35 : 1)
                .overlay {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(
                            SeqraTheme.accent.opacity(isSource || target != nil || settledFocusTaskID == task.id ? 1 : 0),
                            style: StrokeStyle(lineWidth: 2, dash: isSource ? [6, 5] : [])
                        )
                        .allowsHitTesting(false)
                }
                .overlay {
                    if isSource {
                        focusDragLabel("正在移动", symbol: "arrow.up.and.down.and.arrow.left.and.right")
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if let target, let position = focusDropPosition(target) {
                        FocusDropIndicator(placement: target.placement, position: position)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 24))
                .onDrag {
                    settledFocusTaskID = nil
                    focusInheritanceNotice = nil
                    return focusDrag.itemProvider(for: task.id)
                } preview: {
                    // 紧凑拖影保留任务身份，让目标卡的落点文字持续可见。
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                            .foregroundStyle(SeqraTheme.accentDeep)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text("移动重点任务").font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .padding(16)
                    .frame(width: min(300, geometry.size.width), height: 76)
                    .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(SeqraTheme.accent, lineWidth: 2))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .onDrop(of: [.text], delegate: FocusReorderDropDelegate(
                    targetTaskID: task.id,
                    cardWidth: geometry.size.width,
                    session: focusDrag,
                    onReorder: reorderFocus
                ))
                .onTapGesture {
                    withAnimation(SeqraMotion.detail) { appState.selectTask(task) }
                }
                .contextMenu { focusContextMenu(task) }
        }
        .frame(height: GlassFocusCard.height)
    }

    private func focusDropPosition(_ target: FocusDropTarget) -> Int? {
        guard let id = focusDrag.taskID else { return nil }
        return target.destinationIndex(in: focusTasks.map(\.id), dragging: id).map { $0 + 1 }
    }

    private func reorderFocus(_ draggedID: UUID, _ target: FocusDropTarget) {
        guard let position = target.destinationIndex(in: focusTasks.map(\.id), dragging: draggedID) else { return }
        if focusTasks.firstIndex(where: { $0.id == draggedID }) == position { return }
        let previous = store.todayFocusTaskIDs
        withAnimation(SeqraMotion.listChange) {
            store.reorderTodayFocus(date: appState.todayDate, dragging: draggedID,
                                    target: target.taskID, placingAfterTarget: target.placement == .after)
        }
        if store.todayFocusTaskIDs != previous {
            settledFocusTaskID = draggedID
            presentFocusInheritanceNotice(FocusInheritanceNotice(message: "已移到第 \(position + 1) 位", kind: .success))
        } else {
            presentFocusInheritanceNotice(FocusInheritanceNotice(message: "排序未保存，请重试", kind: .error))
        }
    }

    /// 右栏元信息竖排：状态 chip（statusColor 14% 底胶囊）→ 优先级（色点+文字）→ 起止日期
    /// → 子任务 "n/m" + 80×4 短进度条 → 逾期红字；元素按有无数据动态增减，全部右对齐、行距 6。
    private func focusMetaColumn(_ task: PlannerTask, steps: [PlannerTask]) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            TagChip(
                task.status.rawValue,
                background: SeqraTheme.statusColor(task.status).opacity(0.14),
                textColor: SeqraTheme.statusColor(task.status)
            )

            HStack(spacing: 5) {
                Circle()
                    .fill(SeqraTheme.priorityColor(task.priority))
                    .frame(width: 7, height: 7)
                Text(task.priority.rawValue)
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.priorityColor(task.priority))
            }

            Text(focusDateText(task))
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)

            if !steps.isEmpty {
                let done = steps.filter { $0.status == .done }.count
                HStack(spacing: 6) {
                    Text("\(done)/\(steps.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .monospacedDigit()
                    ProgressBar(value: Double(done) / Double(steps.count), height: 4)
                        .frame(width: 80)
                }
            }

            if let overdueText = focusOverdueText(task) {
                Text(overdueText)
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.danger)
            }
        }
    }

    /// 起止日期 "M月d日–M月d日"；单日任务只显示一个日期。
    private func focusDateText(_ task: PlannerTask) -> String {
        if task.start.startOfDay == task.end.startOfDay {
            return monthDay(task.start)
        }
        return "\(monthDay(task.start))–\(monthDay(task.end))"
    }

    /// 以当前查看日期计算逾期，避免历史日期标题与实时今天混用。
    /// 逾期红字：仅在确有逾期时返回 "已逾期 n 天"（诚实 UI，不编造工时）。
    private func focusOverdueText(_ task: PlannerTask) -> String? {
        guard task.status != .done else { return nil }
        let today = appState.todayDate
        let endDay = task.end.startOfDay
        guard endDay < today else { return nil }
        let days = Calendar.planner.dateComponents([.day], from: endDay, to: today).day ?? 0
        return "已逾期 \(max(1, days)) 天"
    }

    @ViewBuilder
    private func focusContextMenu(_ task: PlannerTask) -> some View {
        Button("取消今日重点") {
            withAnimation(SeqraMotion.completion) {
                appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
            }
        }
        Button("编辑") {
            // 编辑由 Context Panel 承担：选中即可。
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 4. 今日任务（与查看日重叠，排除今日重点）

    private var todayTasksSection: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
            HStack(spacing: 6) {
                Text("接下来")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Text("\(activeTodayTasks.count + completedTodayTasks.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                Spacer()
                Button { appState.navigate(to: .task) } label: {
                    LucideLabel("查看全部", symbol: "chevron.right", iconSize: 12)
                }.buttonStyle(QuietActionButtonStyle())
            }

            if activeTodayTasks.isEmpty && completedTodayTasks.isEmpty {
                Text("这一天没有安排任务。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            } else {
                ForEach(activeTodayTasks) { task in
                    todayTaskRow(task)
                        .transition(.opacity.combined(with: .offset(x: 0, y: 4)))
                }

                if !completedTodayTasks.isEmpty {
                    Button {
                        withAnimation(SeqraMotion.listChange) { showsCompleted.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text("已完成 \(completedTodayTasks.count)")
                                .font(.system(size: 12))
                                .foregroundStyle(SeqraTheme.textSecondary)
                            LucideIcon(symbol: showsCompleted ? "chevron.up" : "chevron.down", size: 10)
                                .foregroundStyle(SeqraTheme.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    if showsCompleted {
                        ForEach(completedTodayTasks) { task in
                            todayTaskRow(task)
                                .transition(.opacity.combined(with: .offset(x: 0, y: 4)))
                        }
                    }
                }
            }
        }
        .animation(SeqraMotion.listChange, value: activeTodayTasks.map(\.id))
        .animation(SeqraMotion.listChange, value: completedTodayTasks.map(\.id))
    }

    /// 今日任务 = 起止日期覆盖查看日（appState.todayDate）的执行任务（未删除），
    /// 按优先级 高→中→低；v2-3 去重：排除已是今日重点的任务。
    private var todayTasks: [PlannerTask] {
        let day = appState.todayDate
        let focusIDs = Set(store.todayFocusTaskIDs)
        return store.executionTasks()
            .filter {
                !$0.isDeleted
                    && !focusIDs.contains($0.id)
                    && $0.start.startOfDay <= day
                    && $0.end.startOfDay >= day
            }
            .sorted { priorityRank($0.priority) < priorityRank($1.priority) }
    }

    private var activeTodayTasks: [PlannerTask] {
        todayTasks.filter { $0.status != .done }
    }

    private var completedTodayTasks: [PlannerTask] {
        todayTasks.filter { $0.status == .done }
    }

    private func todayTaskRow(_ task: PlannerTask) -> some View {
        TaskRow(
            task: task,
            chipText: spaceName(for: task),
            chipKey: spaceName(for: task) ?? "default",
            isSelected: appState.selectedTask?.id == task.id,
            onToggle: { toggleCompletion(task) },
            onSelect: {
                withAnimation(SeqraMotion.detail) {
                    appState.selectTask(task)
                }
            },
            contextMenu: { todayTaskContextMenu(task) }
        )
    }

    @ViewBuilder
    private func todayTaskContextMenu(_ task: PlannerTask) -> some View {
        // 今日任务列表已排除重点任务（v2-3），此处只会是"设为今日重点"。
        Button("设为今日重点") {
            appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
        }
        Button("编辑") {
            appState.selectTask(task)
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            taskPendingTrash = task
        }
    }

    // MARK: - 共享辅助

    private func spaceName(for task: PlannerTask) -> String? {
        guard let spaceID = task.spaceID else { return nil }
        return store.spaces.first { $0.id == spaceID }?.name
    }

    /// 勾选完成态：沿用 ContextPanel 同款 updateTask 路径（done ⇄ todo）。
    private func toggleCompletion(_ task: PlannerTask) {
        var updated = task
        updated.status = task.status == .done ? .todo : .done
        withAnimation(SeqraMotion.completion) {
            store.updateTask(updated)
        }
    }

    private func focusDragLabel(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(SeqraTheme.textPrimary)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(SeqraTheme.cardBackground, in: Capsule())
    }

    private func priorityRank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }

    private func monthDay(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    private func weekdayText(_ date: Date) -> String {
        let weekday = Calendar.planner.component(.weekday, from: date)
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[max(0, min(6, weekday - 1))]
    }

    // MARK: - 农历

    private static let lunarMonthNames = [
        "正月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "冬月", "腊月"
    ]

    private static let lunarDayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    /// 农历 "{X月X日}"：用 Chinese calendar 计算，闰月加"闰"前缀；异常时返回空串。
    private func lunarText(_ date: Date) -> String {
        let calendar = Calendar(identifier: .chinese)
        let components = calendar.dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day,
              (1...12).contains(month), (1...30).contains(day) else { return "" }
        let leap = components.isLeapMonth == true ? "闰" : ""
        return "\(leap)\(Self.lunarMonthNames[month - 1])\(Self.lunarDayNames[day - 1])"
    }
}

struct FocusDropTarget: Equatable {
    enum Placement: Equatable { case before, after }

    let taskID: UUID
    let placement: Placement

    static func placement(at location: CGPoint, cardWidth: CGFloat) -> Placement {
        location.x < cardWidth / 2 ? .before : .after
    }

    /// 去掉源卡后再计算落点，与持久化层的插入语义一致。
    func destinationIndex(in ids: [UUID], dragging id: UUID) -> Int? {
        guard id != taskID, ids.contains(id) else { return nil }
        let remaining = ids.filter { $0 != id }
        guard let index = remaining.firstIndex(of: taskID) else { return nil }
        return index + (placement == .after ? 1 : 0)
    }
}

struct FocusDropIndicator: View {
    let placement: FocusDropTarget.Placement
    let position: Int

    var body: some View {
        ZStack(alignment: placement == .before ? .leading : .trailing) {
            // 落点线保持在可接收拖放的卡片内，避免诱导用户松手到卡间空隙。
            Capsule().fill(SeqraTheme.accent)
                .frame(width: 4)
                .padding(.vertical, 16)
                .overlay(alignment: .top) {
                    Circle().fill(SeqraTheme.accent).frame(width: 8, height: 8).offset(y: 12)
                }
                .padding(placement == .before ? .leading : .trailing, 8)
            Label("松手移到第 \(position) 位", systemImage: placement == .before ? "arrow.left" : "arrow.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(SeqraTheme.cardBackground, in: Capsule())
                .overlay(Capsule().strokeBorder(SeqraTheme.accent, lineWidth: 1.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 14)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 原生拖动释放 provider 时统一结束会话，避免轮询鼠标状态抢在 performDrop
/// 之前清空来源。会话 token 阻止上一轮的释放回调影响新一轮拖动。
@MainActor
final class FocusDragSession: ObservableObject {
    @Published private(set) var taskID: UUID?
    @Published var target: FocusDropTarget?
    private var token = UUID()
    private var escapeMonitor: Any?

    func itemProvider(for taskID: UUID) -> NSItemProvider {
        begin(taskID: taskID)
        let currentToken = token
        let provider = FocusDragItemProvider(object: taskID.uuidString as NSString)
        provider.onEnd = { [weak self] in
            guard let self, self.token == currentToken else { return }
            self.end()
        }
        return provider
    }

    func begin(taskID: UUID) {
        end()
        token = UUID()
        self.taskID = taskID
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.end() }
            return event
        }
    }

    func end() {
        token = UUID()
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        taskID = nil
        target = nil
    }
}

private final class FocusDragItemProvider: NSItemProvider, @unchecked Sendable {
    var onEnd: (@MainActor () -> Void)?

    deinit {
        let onEnd = onEnd
        DispatchQueue.main.async { onEnd?() }
    }
}

struct FocusReorderDropDelegate: DropDelegate {
    let targetTaskID: UUID
    let cardWidth: CGFloat
    let session: FocusDragSession
    let onReorder: (UUID, FocusDropTarget) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        // 排序仅接受本页发起的拖动，不把任意外部文本当作重点任务。
        session.taskID != nil
    }

    func dropEntered(info: DropInfo) {
        updateTarget(info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let id = session.taskID, id != targetTaskID else {
            if session.target?.taskID == targetTaskID { session.target = nil }
            return DropProposal(operation: .forbidden)
        }
        updateTarget(info)
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer { session.end() }
        guard let id = session.taskID, id != targetTaskID else { return false }
        onReorder(id, FocusDropTarget(taskID: targetTaskID,
            placement: FocusDropTarget.placement(at: info.location, cardWidth: cardWidth)))
        return true
    }

    func dropExited(info: DropInfo) {
        if session.target?.taskID == targetTaskID { session.target = nil }
    }

    private func updateTarget(_ info: DropInfo) {
        guard let id = session.taskID, id != targetTaskID else { return }
        let target = FocusDropTarget(taskID: targetTaskID,
            placement: FocusDropTarget.placement(at: info.location, cardWidth: cardWidth))
        if session.target != target { session.target = target }
    }
}

@MainActor
private struct FocusInheritanceNotice: Identifiable, Equatable {
    enum Kind: Equatable {
        case success
        case info
        case error
    }

    let id = UUID()
    let message: String
    let kind: Kind

    var icon: String {
        switch kind {
        case .success: return "circle-check"
        case .info: return "calendar"
        case .error: return "circle-x"
        }
    }

    var backgroundColor: Color {
        kind == .error ? SeqraTheme.danger : SeqraTheme.accent
    }
}
