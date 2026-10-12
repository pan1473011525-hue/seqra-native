import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct ContextPanelContentBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Seqra 2.0 Context Panel（spec §2.8）— 常驻右侧 320px。
///
/// 三态：
/// - 周期页未选中：任务详情引导（避免与数据页重复展示统计）。
/// - 选中任务：任务详情（重点开关 / 进度环 / 标签 / 备注 / 编辑 / 子任务 / 回收站）。
/// - 选中 Space（空间页且无选中任务）：空间详情（donut 概览 / 标签分布 / 进度）。
struct ContextPanelView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    let selectedTask: PlannerTask?
    let compactCard: Bool

    init(selectedTask: PlannerTask?, compactCard: Bool = false, summaryHistory: SummaryHistory = .shared) {
        self.selectedTask = selectedTask
        self.compactCard = compactCard
        _summaryHistory = ObservedObject(wrappedValue: summaryHistory)
    }

    @ObservedObject private var summaryHistory: SummaryHistory
    @State private var showSummaryHistory = false
    @State private var editingStep: PlannerTask?
    @State private var newStepTitle = ""
    @State private var showTrashConfirm = false
    @State private var taskPendingCompletion: PlannerTask?
    @State private var stepPendingDelete: PlannerTask?
    @GestureState private var stepDrag: StepVerticalDrag?
    @State private var stepFrames: [UUID: CGRect] = [:]
    @State private var isCreatingSpace = false
    @State private var hoveredActionTaskID: UUID?
    @State private var taskContentBottom: CGFloat = 0
    @State private var isFloatingActionsHovered = false

    var body: some View {
        Group {
            if compactCard, let selectedTask {
                glassTaskDetail(selectedTask)
            } else {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ScrollView(.vertical) {
                    Group {
                        if let selectedTask {
                            taskDetail(selectedTask)
                                .background {
                                    GeometryReader { contentProxy in
                                        Color.clear.preference(
                                            key: ContextPanelContentBottomKey.self,
                                            value: contentProxy.frame(in: .named("contextPanelViewport")).maxY
                                        )
                                    }
                                }
                                // 操作条悬浮在 ScrollView 外；额外的尾部安全区保证长内容
                                // 可以完整滚到操作条上方，而不是永久被覆盖。
                                .padding(.bottom, 48)
                        } else if let space = selectedSpace {
                            spaceDetail(space)
                        } else {
                            routeOverview(height: max(0, proxy.size.height - 76))
                        }
                    }
                    // 按右侧面板的完整宽度排版，不接受 NSScrollView 在首次布局时
                    // 扣除滚动条槽位后的宽度提案。细滚动条只覆盖在最右侧 padding 上。
                    .frame(width: proxy.size.width)
                    .id(contextStateID)
                }
                .seqraPlainScroll()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if usesActionLayout {
                        overviewFooter
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .frame(maxWidth: .infinity)
                            .background(theme.glassPalette.panelBackground)
                            .overlay(alignment: .top) { Rectangle().fill(SeqraTheme.divider).frame(height: 0.75) }
                    }
                }

                if let selectedTask {
                    floatingTaskActions(
                        selectedTask,
                        // taskDetail 的测量边界包含 16pt 底部 padding。扣除后只在
                        // 实际内容越过按钮顶边时降透明度；内容只是较长、但仍停在
                        // 按钮上方时保持 100%。滚到底后该值会随滚动回到顶边之上。
                        dimsOverContent: taskContentBottom - 16 > max(0, proxy.size.height - 48)
                    )
                    // HStack 内两个 label 都使用 maxWidth: .infinity；仅在外层加 padding
                    // 仍可能保留 320pt 理想宽度并把右缘推入 clip 区。直接锁定为
                    // 面板宽度减去双侧安全边距，保证左右始终各留 16pt。
                    .frame(width: max(0, proxy.size.width - 32))
                    // 不再依赖 ScrollView 出现滚动条后的 alignment guide；直接以
                    // 右栏几何中心定位，长短内容只改变透明度，不改变位置与尺寸。
                    .position(
                        x: proxy.size.width / 2,
                        y: proxy.size.height - 32
                    )
                    .zIndex(1)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .coordinateSpace(name: "contextPanelViewport")
            .onPreferenceChange(ContextPanelContentBottomKey.self) { bottom in
                taskContentBottom = bottom
            }
        }
        .background(theme.glassPalette.panelBackground)
            }
        }
        .foregroundStyle(SeqraTheme.textPrimary)
        .environment(\.colorScheme, theme.glassPalette.isDark ? .dark : .light)
        .sheet(item: $editingStep) { step in
            TaskStepEditSheet(step: step)
                .environmentObject(store)
                .environmentObject(appState)
        }
        .sheet(isPresented: $isCreatingSpace) {
            SpaceCreateSheet(isPresented: $isCreatingSpace) { spaceID in
                appState.selectSpace(spaceID)
            }
            .environmentObject(store)
        }
        .modifier(CompletionPrompt(pending: $taskPendingCompletion, store: store))
        .alert("移到回收站", isPresented: $showTrashConfirm, presenting: selectedTask) { task in
            Button("移到回收站", role: .destructive) {
                store.moveToTrash(task)
                appState.clearTaskSelection()
            }
            Button("取消", role: .cancel) {}
        } message: { task in
            Text("「\(task.title)」将移入回收站，15 天后自动彻底删除。")
        }
        .alert("删除子任务", isPresented: stepDeleteBinding, presenting: stepPendingDelete) { step in
            Button("删除", role: .destructive) {
                store.moveToTrash(step)
                stepPendingDelete = nil
            }
            Button("取消", role: .cancel) {
                stepPendingDelete = nil
            }
        } message: { step in
            Text("「\(step.title)」将移入回收站。")
        }
    }


    /// Fixed header/footer around two independently scrollable reading columns.
    private func glassTaskDetail(_ task: PlannerTask) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Text(task.title).font(.system(size: 18, weight: .semibold))
                    .lineLimit(1).help(task.title).frame(width: 236, alignment: .leading)
                GlassStatusPill(status: task.status)
                Spacer(minLength: 0)
                Button(task.status == .done ? "重新打开" : "标记完成") {
                    if task.status == .done { store.setTaskStatus(taskID: task.id, status: .todo) }
                    else { requestCompletion(task) }
                }.buttonStyle(QuietActionButtonStyle())
            }.padding(.bottom, 16)
            HStack(spacing: 24) {
                LucideLabel([spaceName(for: task), moduleName(for: task)].compactMap { $0 }.joined(separator: " / "), symbol: "folder", iconSize: 14)
                LucideLabel(monthDayText(task.end) + "截止", symbol: "calendar", iconSize: 14)
                Divider().frame(height: 14)
                LucideLabel(task.priority.rawValue + "优先级", symbol: "flag", iconSize: 14)
                    .foregroundStyle(SeqraTheme.priorityColor(task.priority))
                Spacer(minLength: 0)
            }
            .font(.system(size: 12)).foregroundStyle(SeqraTheme.textSecondary)
            .padding(.bottom, 20)
            Rectangle().fill(SeqraTheme.divider).frame(height: 0.5)
            HStack(alignment: .top, spacing: 24) {
                ScrollView {
                    stepSection(task)
                        .frame(maxWidth: .infinity, alignment: .topLeading).padding(.trailing, 5)
                }.seqraPlainScroll().frame(maxWidth: .infinity)
                Rectangle().fill(SeqraTheme.divider).frame(width: 0.5)
                GeometryReader { noteColumn in
                    ScrollView {
                        InlineTaskNote(taskID: task.id).id(task.id)
                            .frame(width: max(0, noteColumn.size.width - 5), alignment: .topLeading)
                            .padding(.trailing, 5)
                    }.seqraPlainScroll()
                }.frame(maxWidth: .infinity)
            }.padding(.vertical, 18)
            Rectangle().fill(SeqraTheme.divider).frame(height: 0.5)
            HStack(spacing: 12) {
                Button {
                    guard commitNoteDraft(task.id) else { return }
                    appState.requestEditTask(store.tasks.first { $0.id == task.id } ?? task)
                } label: {
                    LucideLabel("编辑任务", symbol: "pencil-line", iconSize: 14)
                }.buttonStyle(QuietActionButtonStyle())
                TaskFolderButton(taskID: task.id)
                Menu {
                    Toggle("跟随子任务进度", isOn: Binding(get: { store.followsProgress(task.id) }, set: { store.setFollowsProgress($0, taskID: task.id) }))
                    ForEach(TaskStatus.allCases) { status in
                        Button(status.rawValue) {
                            if status == .done { requestCompletion(task) }
                            else { store.setTaskStatus(taskID: task.id, status: status) }
                        }
                    }
                    Divider()
                    Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
                        appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
                    }
                    Button("移到回收站", role: .destructive) { showTrashConfirm = true }
                } label: { Image(systemName: "ellipsis").frame(width: 24, height: 28) }
                .menuStyle(.borderlessButton).fixedSize().help("任务更多操作")
                .accessibilityLabel("任务更多操作")
                Spacer()
                Button("完成编辑") {
                    guard commitNoteDraft(task.id) else { return }
                    appState.clearTaskSelection()
                }.buttonStyle(PrimaryButtonStyle())
                .help("保存备注并收起任务详情")
                .keyboardShortcut(store.noteDrafts[task.id] == nil ? KeyboardShortcut(.escape, modifiers: []) : nil)
            }.padding(.top, 18)
        }
        .padding(.horizontal, 28).padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func commitNoteDraft(_ taskID: UUID) -> Bool {
        guard let draft = store.noteDrafts[taskID] else { return true }
        guard store.updateNote(taskID: taskID, note: draft) else { return false }
        store.noteDrafts.removeValue(forKey: taskID)
        return true
    }

    /// 空间页选中 Space（无选中任务）时进入空间详情态。
    private var selectedSpace: ProjectRecord? {
        guard appState.route == .space, let sid = appState.selectedSpaceID else { return nil }
        return store.spaces.first(where: { $0.id == sid && $0.deletedAt == nil })
    }

    private var contextStateID: String {
        if let selectedTask { return "task-\(selectedTask.id.uuidString)" }
        if let space = selectedSpace { return "space-\(space.id.uuidString)" }
        return "overview-\(appState.route.rawValue)"
    }

    // MARK: - 未选中任务：行动面板


    @ViewBuilder private func routeOverview(height: CGFloat) -> some View {
        switch appState.route {
        case .today: todayActions(height: height)
        case .cycle: cycleActions(height: height)
        case .task: taskActions(height: height)
        case .data: summaryActions(height: height)
        default: actionOverview
        }
    }

    private var usesActionLayout: Bool {
        selectedTask == nil && selectedSpace == nil && [.today, .cycle, .task, .data].contains(appState.route)
    }

    private func sectionHeight(_ height: CGFloat) -> CGFloat {
        min(220, max(140, (height - 100) * 0.36))
    }

    private func overviewHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeading(title)
            quietText(subtitle)
        }.padding(.bottom, 12).panelCard()
    }

    @ViewBuilder private var overviewFooter: some View {
        switch appState.route {
        case .today:
            Button { appState.openTaskPage(focusing: .active) } label: {
                Text("查看全部任务").frame(maxWidth: .infinity)
            }.buttonStyle(SecondaryButtonStyle())
        case .cycle:
            Button { appState.cycleReviewFilter = .all } label: {
                Text("显示全部日期").frame(maxWidth: .infinity)
            }.buttonStyle(SecondaryButtonStyle()).disabled(appState.cycleReviewFilter == .all)
        case .task:
            Button { appState.taskReviewFilter = .all } label: {
                Text("显示全部任务").frame(maxWidth: .infinity)
            }.buttonStyle(SecondaryButtonStyle()).disabled(appState.taskReviewFilter == .all)
        case .data:
            HStack(spacing: 10) {
                Button {
                    let interval = appState.currentCycleInterval
                    let end = Calendar.planner.date(byAdding: .day, value: 1, to: interval.end) ?? interval.end
                    if let entry = summaryHistory.versions(start: interval.start, end: end).max(by: { $0.updatedAt < $1.updatedAt }) {
                        appState.openSummary(entry)
                    } else { appState.summaryScrollRequest = UUID() }
                } label: {
                    Text("打开工作总结").frame(maxWidth: .infinity)
                }.buttonStyle(PrimaryButtonStyle())
                Button { showSummaryHistory = true } label: {
                    Text("历史总结").frame(maxWidth: .infinity)
                }.buttonStyle(SecondaryButtonStyle())
            }
        default: EmptyView()
        }
    }

    private var liveTasks: [PlannerTask] { store.executionTasks().filter { !$0.isDeleted } }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(SeqraTheme.textPrimary)
    }

    private func quietText(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func actionList(_ title: String, tasks: [PlannerTask], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeading(title)
            if tasks.isEmpty { quietText(empty) }
            else {
                ForEach(tasks, id: \.id) { task in
                    actionTaskRow(task, showsUpdate: false)
                        .contextMenu {
                            Button("编辑任务") { appState.requestEditTask(task) }
                            Button(store.todayFocusTaskIDs.contains(task.id) ? "取消今日重点" : "设为今日重点") { appState.toggleFocusOnViewedDate(taskID: task.id, store: store) }
                            if task.status != .done {
                                Button("确认完成任务") { requestCompletion(task) }
                            }
                        }
                }
            }
        }
    }

    private func todayActions(height: CGFloat) -> some View {
        let date = appState.todayDate.startOfDay
        let open = liveTasks.filter { $0.status != .done }
        let due = open.filter { $0.end.startOfDay <= date }.sorted { $0.end < $1.end }
        let ready = open.filter { TaskReviewFilter.ready.includes($0, store: store, today: date) }
        return VStack(alignment: .leading, spacing: 0) {
            overviewHeader("今日收尾", subtitle: date.formatted(date: .abbreviated, time: .omitted))
            actionList("到期与逾期", tasks: Array(due.prefix(6)), empty: "这一天没有到期或逾期任务。")
                .frame(minHeight: sectionHeight(height), alignment: .topLeading).panelCard()
            actionList("等待确认完成", tasks: Array(ready.prefix(4)), empty: "没有需要确认完成的任务。")
                .padding(.top, 12).panelCard()
            Spacer(minLength: 20)
        }.padding(.horizontal, 16).padding(.top, 8)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .modifier(CompletionPrompt(pending: $taskPendingCompletion, store: store))
    }

    private func cycleActions(height: CGFloat) -> some View {
        let interval = appState.currentCycleInterval
        let tasks = appState.cycleTasks(store: store, applyReview: false)
        let groups = Dictionary(grouping: tasks.filter { $0.end.startOfDay >= interval.start && $0.end.startOfDay <= interval.end }, by: { $0.end.startOfDay })
        let dates = groups.keys.sorted()
        let carryover = tasks.filter { $0.status != .done && $0.start.startOfDay < interval.start }.sorted { $0.end < $1.end }
        return VStack(alignment: .leading, spacing: 0) {
            overviewHeader("周期安排", subtitle: appState.currentDerivedCycle.displayText + " · " + appState.cycleStatusFilter.title)
            VStack(alignment: .leading, spacing: 8) {
                sectionHeading("截止安排")
                if dates.isEmpty { quietText("当前范围内没有截止任务。") }
                ForEach(dates, id: \.self) { date in
                    Button {
                        appState.cycleReviewFilter = .deadline(date)
                    } label: {
                        HStack {
                            Text(date.formatted(.dateTime.month().day().weekday(.abbreviated)))
                            Spacer()
                            Text("\(groups[date]?.count ?? 0) 项")
                            Image(systemName: "chevron.right").font(.system(size: 9))
                        }.font(.system(size: 11)).padding(.vertical, 7)
                            .foregroundStyle(appState.cycleReviewFilter == .deadline(date) ? SeqraTheme.accent : SeqraTheme.textPrimary)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.frame(minHeight: sectionHeight(height), alignment: .topLeading).panelCard()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    sectionHeading("跨期未完成")
                    Spacer()
                    if !carryover.isEmpty {
                        Button("查看 \(carryover.count) 项") { appState.cycleReviewFilter = .carryover }
                            .font(.system(size: 11)).buttonStyle(.plain).foregroundStyle(SeqraTheme.accent)
                    }
                }
                if carryover.isEmpty { quietText("没有从前期延续至此的未完成任务。") }
                ForEach(Array(carryover.prefix(4))) { task in actionTaskRow(task, showsUpdate: false) }
            }.padding(.top, 12).panelCard()
            Spacer(minLength: 20)
        }.padding(.horizontal, 16).padding(.top, 8)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
    }

    private func taskActions(height: CGFloat) -> some View {
        let selected = appState.taskReviewFilter
        let matches = liveTasks.filter { selected.includes($0, store: store, today: Date()) }.sorted { $0.end < $1.end }
        return VStack(alignment: .leading, spacing: 0) {
            overviewHeader("整理任务", subtitle: "按当前事项集中处理")
            VStack(alignment: .leading, spacing: 8) {
                sectionHeading("任务分类")
                ForEach(TaskReviewFilter.allCases) { filter in
                    let count = liveTasks.filter { filter.includes($0, store: store, today: Date()) }.count
                    Button { appState.taskReviewFilter = filter } label: {
                        HStack {
                            Text(filter.rawValue); Spacer(); Text("\(count)")
                            if filter == selected { Image(systemName: "checkmark").font(.system(size: 10)) }
                        }.font(.system(size: 12)).padding(.vertical, 6).contentShape(Rectangle())
                            .foregroundStyle(filter == selected ? SeqraTheme.accent : SeqraTheme.textPrimary)
                    }.buttonStyle(.plain)
                }
            }.frame(minHeight: sectionHeight(height), alignment: .topLeading).panelCard()
            if selected != .all {
                actionList(selected.rawValue, tasks: Array(matches.prefix(5)), empty: "当前没有需要处理的任务。")
                    .padding(.top, 12).panelCard()
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeading("处理提示")
                    quietText("选择上方分类，在主界面集中处理任务。长期未更新指主任务和子任务均超过 14 天没有更新。")
                }.padding(.top, 12).panelCard()
            }
            Spacer(minLength: 20)
        }.padding(.horizontal, 16).padding(.top, 8)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .modifier(CompletionPrompt(pending: $taskPendingCompletion, store: store))
    }

    private func summaryActions(height: CGFloat) -> some View {
        let start = appState.currentCycleInterval.start
        let end = Calendar.planner.date(byAdding: .day, value: 1, to: appState.currentCycleInterval.end) ?? appState.currentCycleInterval.end
        let versions = summaryHistory.versions(start: start, end: end).sorted { $0.updatedAt > $1.updatedAt }
        return VStack(alignment: .leading, spacing: 0) {
            overviewHeader("总结记录", subtitle: appState.currentDerivedCycle.displayText)
            if let latest = versions.first {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionHeading("最近保存")
                        Spacer()
                        Button("复制") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(latest.period + "\n\n" + latest.saved.text, forType: .string)
                        }.buttonStyle(.plain).foregroundStyle(SeqraTheme.accent).font(.system(size: 11))
                    }
                    quietText(latest.source + " · " + latest.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    Text(latest.saved.text).font(.system(size: 12)).foregroundStyle(SeqraTheme.textPrimary).lineLimit(5)
                }.frame(minHeight: sectionHeight(height), alignment: .topLeading).panelCard()
                if versions.count > 1 {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeading("此前版本")
                        ForEach(Array(versions.dropFirst().prefix(4))) { entry in
                            Button { appState.openSummary(entry) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.source + " · " + entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    Text(entry.saved.text).lineLimit(2)
                                }.font(.system(size: 11)).frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                        }
                    }.padding(.top, 12).panelCard()
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        sectionHeading("此前版本")
                        quietText("本期暂无其他版本。")
                    }.padding(.top, 12).panelCard()
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeading("本期总结")
                    quietText("本期还没有保存的总结。可以在主界面生成本地摘要或智能总结。")
                }.frame(minHeight: sectionHeight(height), alignment: .topLeading).panelCard()
            }
            Spacer(minLength: 20)
        }.padding(.horizontal, 16).padding(.top, 8)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .sheet(isPresented: $showSummaryHistory) {
            SummaryHistoryView(history: summaryHistory) { entry in
                showSummaryHistory = false
                appState.openSummary(entry)
            }
        }
    }

    /// 右栏不重复数据页的统计，而是给出下一步行动、近期变化与极简空间节奏。
    private var actionOverview: AnyView {
        let activeSpaces = store.spaces.filter { $0.deletedAt == nil }
        guard !activeSpaces.isEmpty else { return AnyView(firstRunGuide) }
        let derived = appState.currentDerivedCycle
        let allTasks = store.executionTasks().filter { !$0.isDeleted }
        let pending = allTasks
            .filter { $0.status != .done }
            .sorted { lhs, rhs in
                let lhsOverdue = lhs.end.startOfDay < Date().startOfDay
                let rhsOverdue = rhs.end.startOfDay < Date().startOfDay
                if lhsOverdue != rhsOverdue { return lhsOverdue }
                return lhs.end < rhs.end
            }
            .prefix(3)
        let recent = allTasks
            .filter { $0.updatedAt >= derived.interval.start && $0.updatedAt <= derived.interval.end.addingTimeInterval(86_399) }
            .sorted { $0.updatedAt > $1.updatedAt }
            .prefix(3)

        return AnyView(VStack(alignment: .leading, spacing: 14) {
            Text("待处理")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            if pending.isEmpty {
                Text("当前没有需要立即处理的任务")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .panelCard()
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(pending), id: \.id) { task in
                        actionTaskRow(task, showsUpdate: false)
                    }
                }
                .panelCard()
            }

            Text("本期动态")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            if recent.isEmpty {
                Text("\(derived.displayText)内还没有记录到任务更新")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .panelCard()
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(recent), id: \.id) { task in
                        actionTaskRow(task, showsUpdate: true)
                    }
                }
                .panelCard()
            }

            Text("Space 概览")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            VStack(spacing: 9) {
                ForEach(Array(activeSpaces.prefix(3).enumerated()), id: \.element.id) { index, space in
                    let stats = store.spaceStats(for: space)
                    HStack(spacing: 7) {
                        LucideIcon(symbol: space.icon, size: 11)
                            .foregroundStyle(space.color.flatMap { Color(hexString: $0) } ?? SeqraTheme.branchHeaderColor(at: index))
                            .frame(width: 16)
                        Text(space.name)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Text("\(stats.done)/\(stats.total)")
                            .font(.system(size: 10))
                            .foregroundStyle(SeqraTheme.textTertiary)
                            .monospacedDigit()
                    }
                }
            }
            .panelCard()

            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading))
    }

    private var firstRunGuide: some View {
        VStack(alignment: .leading, spacing: 14) {
            LucideIcon(symbol: "sparkles", size: 20)
                .foregroundStyle(SeqraTheme.accent)
            Text("开始安排你的第一件事")
                .font(.system(size: 15, weight: .semibold))
            Text("先建立一个空间，再创建带周期的任务；需要拆解执行过程时，为任务添加子任务。")
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                LucideLabel("建立空间，按项目或主题归类", symbol: "1.circle", iconSize: 11)
                LucideLabel("创建任务，设定周期与负责人", symbol: "2.circle", iconSize: 11)
                LucideLabel("添加子任务，记录实际推进", symbol: "3.circle", iconSize: 11)
            }
            .font(.system(size: 11))
            .foregroundStyle(SeqraTheme.textSecondary)
            Button("新建空间") { isCreatingSpace = true }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionTaskRow(_ task: PlannerTask, showsUpdate: Bool) -> some View {
        let isHovered = hoveredActionTaskID == task.id
        return Button {
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Circle().fill(task.noteColor.accent).frame(width: 6, height: 6)
                    Text(task.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                }
                Text(showsUpdate ? "本期已更新 · \(task.status.rawValue)" : "截止 \(monthDay(task.end)) · \(task.status.rawValue)")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .hoverableRow(
                isHovered: isHovered,
                cornerRadius: SeqraTheme.radiusChip,
                hoverOpacity: 0.06,
                hoverOffset: 0.5
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusChip))
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.995, pressedOpacity: 0.96))
        .onHover { hovering in
            hoveredActionTaskID = hovering ? task.id : nil
        }
    }

    private func monthDay(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
    }

    // MARK: - Task Detail（选中任务，v2-12 分区卡片流）

    private func taskDetail(_ task: PlannerTask) -> some View {
        let liveTask = store.tasks.first(where: { $0.id == task.id }) ?? task
        let isFocus = store.isFocus(liveTask.id)

        // v2-12：顶行 + 标题区 / 元信息卡 / 备注卡 / 子任务卡，区间距 14。
        return VStack(alignment: .leading, spacing: 14) {
            // 顶行：任务详情 + ⚡今日重点 + ✕清除选中
            // 保持关闭按钮与右侧卡片右缘对齐；将其左侧两个按钮向左展开，
            // 让三者使用 12pt 的一致呼吸距离。
            HStack(spacing: 12) {
                Text("任务详情")
                    .font(SeqraTheme.editorialFont(size: 15, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                TaskFolderButton(taskID: liveTask.id)
                Button {
                    withAnimation(SeqraMotion.completion) {
                        appState.toggleFocusOnViewedDate(taskID: liveTask.id, store: store)
                    }
                } label: {
                    LucideIcon(symbol: isFocus ? "bolt.fill" : "bolt", size: 13)
                        .foregroundStyle(isFocus ? SeqraTheme.accent : SeqraTheme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(
                            isFocus ? SeqraTheme.accent.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                }
                .buttonStyle(PressableButtonStyle(pressedScale: 0.94, pressedOpacity: 0.86))
                .help(isFocus ? "取消今日重点" : "设为今日重点")
                .accessibilityLabel(isFocus ? "取消今日重点" : "设为今日重点")

                Button {
                    withAnimation(SeqraMotion.detail) {
                        appState.clearTaskSelection()
                    }
                } label: {
                    LucideIcon(symbol: "xmark", size: 12)
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .frame(width: 26, height: 26)
                        .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                }
                .buttonStyle(PressableButtonStyle(pressedScale: 0.94, pressedOpacity: 0.86))
                .help("关闭任务详情")
                .accessibilityLabel("关闭任务详情")
                .keyboardShortcut(store.noteDrafts[liveTask.id] == nil ? KeyboardShortcut(.escape, modifiers: []) : nil)
            }

            // 标题区（v4 重排，全部左对齐）：Space chip 行 → 标题(13 bold，与左栏主项同字号，最多 2 行) → 进度行；
            // 已删除标题旁的大 ProgressRing。进度行与标题间距 8，与下方元信息卡间距 14（外层 VStack）。
            VStack(alignment: .leading, spacing: 8) {
                if let spaceName = spaceName(for: liveTask) {
                    TagChip(spaceName, key: spaceName)
                }
                Text(liveTask.title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if store.stepProgress(for: liveTask).total > 0 { detailProgressRow(liveTask) }
            }
            .panelCard()

            statusControls(liveTask)
            if let notice = store.progressNotice {
                HStack {
                    Text(notice).font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
                    Button("撤销") { store.undoLastOperation(); store.progressNotice = nil }
                    Button { store.progressNotice = nil } label: { Image(systemName: "xmark") }
                        .help("关闭提示")
                        .accessibilityLabel("关闭提示")
                }
            }
            metaCard(liveTask)

            InlineTaskNote(taskID: liveTask.id)
                .id(liveTask.id)

            // 子任务卡
            stepSection(liveTask)
                .panelCard()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 固定在右栏可见区域底部的任务操作条，不再属于 NSScrollView 的文档视图，
    /// 因此滚动条出现、消失或改变 clip 宽度都不会挤压、裁切按钮。
    private func floatingTaskActions(_ task: PlannerTask, dimsOverContent: Bool) -> some View {
        let liveTask = store.tasks.first(where: { $0.id == task.id }) ?? task

        return HStack(spacing: 10) {
            Button {
                appState.requestEditTask(liveTask)
            } label: {
                HStack(spacing: 5) {
                    LucideIcon(symbol: "pencil-line", size: 13)
                    Text("编辑任务")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(height: 32))

            Button {
                showTrashConfirm = true
            } label: {
                HStack(spacing: 5) {
                    LucideIcon(symbol: "trash", size: 13)
                    Text("移到回收站")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(DangerButtonStyle(height: 32))
        }
        .contentShape(Rectangle())
        .opacity(dimsOverContent && !isFloatingActionsHovered ? 0.78 : 1)
        .animation(SeqraMotion.detail, value: dimsOverContent)
        .animation(SeqraMotion.detail, value: isFloatingActionsHovered)
        .onHover { hovering in
            isFloatingActionsHovered = hovering
        }
    }

    /// 元信息卡：label-value 行（11 secondary label 宽 56，值 12）。
    /// label 为 SF Symbol 图标 + 中文文字（与侧栏导航同一套线性图标风格），无值行不显示；
    /// 空间 / 分支全无归属时以一行"暂不分类"代替。
    @ViewBuilder
    private func metaCard(_ task: PlannerTask) -> some View {
        let spaceName = spaceName(for: task)
        let moduleName = moduleName(for: task)

        VStack(alignment: .leading, spacing: 8) {
            metaRow(icon: "calendar", label: "日期", value: dateLine(task), valueColor: task.isOverdue ? SeqraTheme.danger : SeqraTheme.textPrimary, emphasized: task.isOverdue)
            if !task.owner.isEmpty {
                metaRow(icon: "person", label: "负责人", value: task.owner, valueColor: SeqraTheme.textPrimary, emphasized: true)
            }
            metaRow(icon: "flag", label: "优先级", value: task.priority.rawValue, valueColor: SeqraTheme.priorityColor(task.priority), emphasized: true)
            if let spaceName {
                metaRow(icon: "square.grid.2x2", label: "空间", value: spaceName, valueColor: SeqraTheme.textPrimary, emphasized: true)
            }
            if let moduleName {
                metaRow(icon: "arrow.triangle.branch", label: "分支", value: moduleName, valueColor: SeqraTheme.textPrimary, emphasized: true)
            }
            if spaceName == nil && moduleName == nil {
                metaRow(icon: "folder", label: "归属", value: "暂不分类", valueColor: SeqraTheme.textTertiary)
            }
        }
        .panelCard()
    }

    private func statusControls(_ task: PlannerTask) -> some View {
        let progress = store.stepProgress(for: task)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Menu {
                    ForEach(TaskStatus.allCases) { status in
                        Button(status.rawValue) {
                            if status == .done { requestCompletion(task) }
                            else { store.setTaskStatus(taskID: task.id, status: status) }
                        }
                    }
                    Divider()
                    Toggle("跟随进度", isOn: Binding(
                        get: { store.followsProgress(task.id) },
                        set: { store.setFollowsProgress($0, taskID: task.id) }
                    ))
                } label: {
                    Text(task.status.rawValue + (store.followsProgress(task.id) ? " · 自动" : " · 手动"))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer(minLength: 8)
                if task.status != .done {
                    Button("确认完成任务") { requestCompletion(task) }
                        .fixedSize()
                }
            }
            if progress.total == 0 && (task.status == .todo || task.status == .planning) {
                Button("开始推进") { store.setTaskStatus(taskID: task.id, status: .active) }
            }
            if progress.total > 0 && progress.completed == progress.total && task.status != .done {
                Text("子任务全部完成，可确认完成任务")
                    .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
            }

        }
        .font(.system(size: 12))
        .panelCard()
        .modifier(CompletionPrompt(pending: $taskPendingCompletion, store: store))
    }

    private func requestCompletion(_ task: PlannerTask) {
        guard task.status != .done else { return }
        if store.steps(for: task).contains(where: { $0.status != .done }) {
            taskPendingCompletion = task
        } else {
            store.setTaskStatus(taskID: task.id, status: .done)
        }
    }

    private func metaRow(icon: String, label: String, value: String, valueColor: Color, emphasized: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            HStack(spacing: 5) {
                LucideIcon(symbol: icon, size: 11)
                    .frame(width: 13, alignment: .leading)
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(SeqraTheme.textSecondary)
            .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: emphasized ? .semibold : .regular))
                .foregroundStyle(valueColor)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    /// 进度行（v4）：有子任务 = ProgressBar(高 4，flex 宽) + "n/m · x%"(11 secondary)；
    /// 无子任务 = 状态圆点 + 状态文字(statusColor)。
    @ViewBuilder
    private func detailProgressRow(_ task: PlannerTask) -> some View {
        let progress = store.stepProgress(for: task)
        if progress.total > 0 {
            let ratio = Double(progress.completed) / Double(progress.total)
            HStack(spacing: 8) {
                ProgressBar(value: ratio, height: 4)
                Text("\(progress.completed)/\(progress.total) · \(Int(ratio * 100))%")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .monospacedDigit()
                    .fixedSize()
            }
        } else {
            HStack(spacing: 6) {
                Circle()
                    .fill(task.displayStatus == .overdue ? SeqraTheme.danger : SeqraTheme.statusColor(task.status))
                    .frame(width: 6, height: 6)
                Text(task.displayStatus.rawValue)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(task.displayStatus == .overdue ? SeqraTheme.danger : SeqraTheme.statusColor(task.status))
            }
        }
    }

    // MARK: - Task Steps（子任务卡内容）

    private func stepSection(_ task: PlannerTask) -> some View {
        let steps = store.steps(for: task)
        let progress = store.stepProgress(for: task)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(progress.total > 0 ? "子任务 \(progress.completed)/\(progress.total)" : "子任务")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }

            if progress.total > 0 && !compactCard {
                ProgressBar(value: Double(progress.completed) / Double(progress.total))
            }

            ForEach(steps) { step in
                let isDragging = stepDrag?.id == step.id
                let stepDropTarget = stepDrag.flatMap { StepVerticalDrag.destination($0, frames: stepFrames) }
                let isDropBefore = stepDropTarget == .init(stepID: step.id, placement: .before)
                let isDropAfter = stepDropTarget == .init(stepID: step.id, placement: .after)

                HStack(spacing: 8) {
                    TaskCheckbox(isDone: step.status == .done, onToggle: { toggleStep(step) }, priority: step.priority)

                    HStack(spacing: 8) {
                        Text(step.title)
                            .font(.system(size: 12, weight: .medium))
                            .strikethrough(step.status == .done)
                            .foregroundStyle(step.status == .done ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                            .lineLimit(2)

                        Spacer(minLength: 4)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(step.status == .done ? "已完成" : TaskRow<EmptyView>.monthDay(step.end))
                                .font(.system(size: 10, weight: step.isOverdue ? .semibold : .regular))
                                .foregroundStyle(step.isOverdue ? SeqraTheme.danger : SeqraTheme.textTertiary)
                                .monospacedDigit()
                            if let minutes = step.actualDurationMinutes {
                                Text(durationText(minutes))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(SeqraTheme.textSecondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { editingStep = step }
                    .gesture(
                        DragGesture(minimumDistance: 6, coordinateSpace: .named("step-reorder"))
                            .updating($stepDrag) { value, state, _ in
                                state = StepVerticalDrag(id: step.id, translation: value.translation.height)
                            }
                            .onEnded { value in
                                let drag = StepVerticalDrag(id: step.id, translation: value.translation.height)
                                guard let target = StepVerticalDrag.destination(drag, frames: stepFrames) else { return }
                                store.reorderSteps(parentID: task.id, dragging: step.id,
                                    target: target.stepID, placingAfterTarget: target.placement == .after)
                            }
                    )
                }
                .padding(.vertical, 4)
                .frame(minHeight: 30)
                .background(
                    isDragging ? SeqraTheme.accentSoft : Color.clear,
                    in: RoundedRectangle(cornerRadius: SeqraTheme.radiusChip)
                )

                .opacity(isDragging ? 0.72 : 1)
                .shadow(color: isDragging ? SeqraTheme.accent.opacity(0.22) : .clear, radius: 5, y: 2)
                .overlay(alignment: .top) {
                    if isDropBefore { stepInsertionIndicator }
                }
                .overlay(alignment: .bottom) {
                    if isDropAfter { stepInsertionIndicator }
                }
                .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusChip))
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: StepRowFrames.self,
                        value: [step.id: proxy.frame(in: .named("step-reorder"))])
                })
                .offset(y: isDragging ? stepDrag?.translation ?? 0 : 0)
                .zIndex(isDragging ? 1 : 0)
                .contextMenu {
                    if step.status != .done && step.startedAt == nil {
                        Button("开始子任务") {
                            store.startStep(step)
                        }
                    }
                    if step.status != .done {
                        Button("标记为完成") {
                            store.completeStep(step)
                        }
                    } else {
                        Button("重新打开") {
                            store.reopenStep(step)
                        }
                    }
                    Button("编辑子任务") {
                        editingStep = step
                    }
                    Divider()
                    Button("删除子任务", role: .destructive) {
                        stepPendingDelete = step
                    }
                }
            }

            // + 添加子任务
            HStack(spacing: 8) {
                LucideIcon(symbol: "plus", size: 11)
                    .foregroundStyle(SeqraTheme.textTertiary)
                TextField("添加子任务", text: $newStepTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit {
                        addStep(to: task)
                    }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .strokeBorder(SeqraTheme.fieldStroke, lineWidth: 1)
            )
        }
        .coordinateSpace(name: "step-reorder")
        .onPreferenceChange(StepRowFrames.self) { if stepDrag == nil { stepFrames = $0 } }
    }

    private var stepInsertionIndicator: some View {
        Capsule()
            .fill(SeqraTheme.accent)
            .frame(height: 2)
            .padding(.horizontal, 2)
            .shadow(color: SeqraTheme.accent.opacity(0.35), radius: 2)
    }

    private func toggleStep(_ step: PlannerTask) {
        var updated = step
        updated.status = step.status == .done ? .todo : .done
        store.updateTask(updated, actionName: step.status == .done ? "标记子任务为未完成" : "完成子任务")
    }

    private func addStep(to parent: PlannerTask) {
        let trimmed = newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let maxOrder = store.steps(for: parent).map(\.stepOrder).max() ?? 0
        let step = PlannerTask(
            id: UUID(),
            title: trimmed,
            owner: parent.owner,
            start: parent.start,
            end: parent.end,
            order: 0,
            priority: parent.priority,
            status: .todo,
            noteColor: parent.noteColor,
            note: "",
            deletedAt: nil,
            spaceID: parent.spaceID,
            spaceModuleID: parent.spaceModuleID,
            cycleID: nil,
            parentTaskID: parent.id,
            stepOrder: maxOrder + 10
        )
        if store.addTask(step) { newStepTitle = "" }
    }

    // MARK: - Space Detail（选中 Space）

    private func spaceDetail(_ space: ProjectRecord) -> some View {
        // spaceStats 已过滤子任务（spec §0-5）。
        let stats = store.spaceStats(for: space)
        let pending = max(0, stats.total - stats.active - stats.done)
        let progress = stats.total > 0 ? Double(stats.done) / Double(stats.total) : 0
        let spaceColor = space.color.flatMap { Color(hexString: $0) } ?? SeqraTheme.accent

        return VStack(alignment: .leading, spacing: 14) {
            // icon + 名 + "项目空间" chip
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .fill(spaceColor)
                    .frame(width: 36, height: 36)
                    .overlay {
                        LucideIcon(symbol: "square.grid.2x2.fill", size: 16)
                            .foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text(space.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                        .lineLimit(2)
                    TagChip("项目空间", background: SeqraTheme.accentSoft, textColor: SeqraTheme.accentDeep)
                }
                Spacer(minLength: 0)
            }

            // 描述
            Text(space.description?.isEmpty == false ? space.description! : "暂无描述")
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // 创建 / 更新时间
            VStack(alignment: .leading, spacing: 6) {
                LucideLabel("创建于 \(fullDateLabel(space.createdAt))", symbol: "calendar.badge.plus", iconSize: 11)
                LucideLabel("更新于 \(fullDateLabel(space.updatedAt))", symbol: "clock", iconSize: 11)
            }
            .font(.system(size: 11))
            .foregroundStyle(SeqraTheme.textSecondary)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // 任务概览 donut：已完成绿 / 进行中蓝 / 待处理黄，中心总任务数
            HStack(spacing: 16) {
                DonutChart(
                    segments: [
                        DonutSegment(Double(stats.done), color: SeqraTheme.success),
                        DonutSegment(Double(stats.active), color: SeqraTheme.info),
                        DonutSegment(Double(pending), color: SeqraTheme.warning)
                    ],
                    size: 88,
                    lineWidth: 10
                ) {
                    VStack(spacing: 1) {
                        Text("\(stats.total)")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(SeqraTheme.textPrimary)
                            .monospacedDigit()
                        Text("总任务")
                            .font(.system(size: 9))
                            .foregroundStyle(SeqraTheme.textTertiary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    donutLegend(color: SeqraTheme.success, label: "已完成", count: stats.done)
                    donutLegend(color: SeqraTheme.info, label: "进行中", count: stats.active)
                    donutLegend(color: SeqraTheme.warning, label: "待处理", count: pending)
                }
                Spacer()
            }

            // 标签分布 chips（按分支聚合计数）
            let distribution = tagDistribution(for: space)
            if !distribution.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("标签分布")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    FlowLayout(spacing: 6, rowSpacing: 6) {
                        ForEach(distribution, id: \.name) { item in
                            TagChip("\(item.name) \(item.count)", key: item.name)
                        }
                    }
                }
            }

            // 整体进度
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("整体进度")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .monospacedDigit()
                }
                ProgressBar(value: progress, tint: SeqraTheme.success)
            }

            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func donutLegend(color: Color, label: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
                .monospacedDigit()
        }
    }

    /// 标签分布：Space 内执行任务按分支聚合（含"未分配分支"）。
    private func tagDistribution(for space: ProjectRecord) -> [(name: String, count: Int)] {
        let tasks = store.tasks(in: space).filter { store.isExecutionTask($0) }
        var counts: [String: Int] = [:]
        for task in tasks {
            counts[moduleName(for: task) ?? "未分配分支", default: 0] += 1
        }
        return counts
            .map { (name: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }

    // MARK: - Shared Helpers

    private func spaceName(for task: PlannerTask) -> String? {
        guard let sid = task.spaceID else { return nil }
        return store.spaces.first(where: { $0.id == sid })?.name
    }

    private func moduleName(for task: PlannerTask) -> String? {
        guard let mid = task.spaceModuleID else { return nil }
        return store.spaceModules.first(where: { $0.id == mid })?.name
    }

    /// 日期行：📅 M月d日 周X HH:mm–HH:mm；无时间则只日期；跨天显示范围。
    private func dateLine(_ task: PlannerTask) -> String {
        let startDay = task.start.startOfDay
        let endDay = task.end.startOfDay
        let hasTime = task.start != startDay || task.end != endDay

        if startDay == endDay {
            var line = "\(monthDayText(startDay)) \(weekdayText(startDay))"
            if hasTime {
                line += " \(timeText(task.start))–\(timeText(task.end))"
            }
            return line
        }
        return "\(monthDayText(startDay)) \(weekdayText(startDay)) – \(monthDayText(endDay)) \(weekdayText(endDay))"
    }

    private func monthDayText(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    private func weekdayText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = .planner
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private func fullDateLabel(_ date: Date) -> String {
        let calendar = Calendar.planner
        let year = calendar.component(.year, from: date)
        return "\(year)年\(monthDayText(date))"
    }

    private var stepDeleteBinding: Binding<Bool> {
        Binding(
            get: { stepPendingDelete != nil },
            set: { if !$0 { stepPendingDelete = nil } }
        )
    }

    private func durationText(_ minutes: Int) -> String {
        plannerDurationText(minutes)
    }
}

/// 子任务的轻量编辑器：只编辑执行所需的标题、截止时间和备注，
/// 开始/完成时间由状态动作自动记录，不让用户手填造成数据失真。
private struct TaskStepEditSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    let step: PlannerTask
    @State private var title: String
    @State private var note: String
    @State private var dueDate: Date

    init(step: PlannerTask) {
        self.step = step
        _title = State(initialValue: step.title)
        _note = State(initialValue: step.note)
        _dueDate = State(initialValue: step.end.startOfDay)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("编辑子任务")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                    SeqraSheetField("标题") {
                        TextField("输入子任务标题", text: $title)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .seqraInputChrome()
                    }

                    SeqraSheetField("备注") {
                        TextEditor(text: $note)
                            .font(.system(size: 12))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(minHeight: 82)
                            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                            .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke, lineWidth: 1))
                    }

                    SeqraSheetField("截止时间") {
                        SeqraDateField(date: $dueDate, onClear: { dueDate = Date().startOfDay })
                    }

                    timingSection
                    actionSection
                }
                .padding(20)
            }
            .seqraPlainScroll()

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            HStack(spacing: 8) {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                Button("保存修改") { saveChanges() }
                    .buttonStyle(PrimaryButtonStyle(height: 34))
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(minWidth: 440, idealWidth: 460, maxWidth: 520, minHeight: 500, idealHeight: 560, maxHeight: 680)
        .background(SeqraTheme.panelBackground)
    }

    private var timingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("时间记录")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textSecondary)

            VStack(alignment: .leading, spacing: 6) {
                if let startedAt = step.startedAt {
                    LucideLabel("开始 \(DateFormatter.plannerShortDateTime.string(from: startedAt))", symbol: "play.circle", iconSize: 11)
                } else {
                    LucideLabel("尚未开始", symbol: "play.circle", iconSize: 11)
                }
                if let completedAt = step.completedAt {
                    LucideLabel("完成 \(DateFormatter.plannerShortDateTime.string(from: completedAt))", symbol: "checkmark.circle", iconSize: 11)
                }
                if let minutes = step.actualDurationMinutes {
                    LucideLabel("实际耗时 \(plannerDurationText(minutes))", symbol: "clock", iconSize: 11)
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(SeqraTheme.textSecondary)
        }
    }

    @ViewBuilder
    private var actionSection: some View {
        HStack(spacing: 8) {
            if step.status != .done {
                Button(step.startedAt == nil ? "开始子任务" : "继续推进") {
                    store.startStep(step)
                    dismiss()
                }
                .buttonStyle(SecondaryButtonStyle(height: 30))

                Button("标记完成") {
                    store.completeStep(step)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle(height: 30))
            } else {
                Button("重新打开") {
                    store.reopenStep(step)
                    dismiss()
                }
                .buttonStyle(SecondaryButtonStyle(height: 30))
            }
            Spacer()
        }
    }

    private func saveChanges() {
        guard let current = store.tasks.first(where: { $0.id == step.id }) else {
            dismiss()
            return
        }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        var updated = current
        updated.title = trimmedTitle
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.start = min(updated.start.startOfDay, dueDate.startOfDay)
        updated.end = dueDate.startOfDay
        if store.updateTask(updated, actionName: "编辑子任务") { dismiss() }
    }
}

private func plannerDurationText(_ minutes: Int) -> String {
    if minutes < 60 { return "\(minutes) 分钟" }
    let hours = minutes / 60
    let remainder = minutes % 60
    return remainder == 0 ? "\(hours) 小时" : "\(hours) 小时 \(remainder) 分钟"
}

struct StepDropTarget: Equatable {
    enum Placement: Equatable { case before, after }

    let stepID: UUID
    let placement: Placement
}

/// Only vertical displacement participates in ordering. GestureState resets on
/// mouse-up and cancellation, so no selection can survive the drag session.
struct StepVerticalDrag {
    let id: UUID
    let translation: CGFloat

    static func destination(_ drag: Self, frames: [UUID: CGRect]) -> StepDropTarget? {
        guard let source = frames[drag.id], abs(drag.translation) > 6 else { return nil }
        let y = source.midY + drag.translation
        let others = frames.filter { $0.key != drag.id }.sorted { $0.value.midY < $1.value.midY }
        if drag.translation > 0,
           let target = others.last(where: { $0.value.midY > source.midY && $0.value.midY <= y }) {
            return StepDropTarget(stepID: target.key, placement: .after)
        }
        if drag.translation < 0,
           let target = others.first(where: { $0.value.midY < source.midY && $0.value.midY >= y }) {
            return StepDropTarget(stepID: target.key, placement: .before)
        }
        return nil
    }
}

private struct StepRowFrames: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

/// The link is deliberately resolved from the device-local SQLite table each
/// time a task becomes active; it is never added to PlannerTask or sync data.
private struct TaskFolderButton: View {
    @EnvironmentObject private var store: PlannerStore

    let taskID: UUID
    @State private var folderURL: URL?
    @State private var alertMessage: String?

    var body: some View {
        Button {
            if let folderURL {
                openFolder(folderURL)
            } else {
                chooseFolder()
            }
        } label: {
            LucideIcon(symbol: folderURL == nil ? "folder.badge.plus" : "folder", size: 13)
                .foregroundStyle(folderURL == nil ? SeqraTheme.textSecondary : SeqraTheme.accent)
                .frame(width: 26, height: 26)
                .background(
                    folderURL == nil ? Color.clear : SeqraTheme.accent.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                )
                .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        }
        .buttonStyle(.plain)
        .help(folderURL.map { "打开工作文件夹：\($0.lastPathComponent)" } ?? "关联工作文件夹")
        .accessibilityLabel(folderURL == nil ? "关联工作文件夹" : "打开已关联的工作文件夹")
        .contextMenu {
            if folderURL != nil {
                Button {
                    chooseFolder()
                } label: {
                    LucideLabel("重新链接文件夹", symbol: "arrow.triangle.2.circlepath")
                }
                Divider()
                Button(role: .destructive) {
                    removeFolder()
                } label: {
                    LucideLabel("移除链接", symbol: "link.badge.minus")
                }
            }
        }
        .task(id: taskID) {
            folderURL = store.taskFolderURL(for: taskID)
        }
        .alert("无法使用工作文件夹", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("好", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择任务工作文件夹"
        panel.message = "此文件夹只关联到当前 Mac，不会同步到其他设备。"
        panel.prompt = "选择文件夹"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = folderURL

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.linkTaskFolder(url, to: taskID)
            folderURL = url.standardizedFileURL
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func openFolder(_ url: URL) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            alertMessage = "关联的文件夹不可访问，请右键按钮后重新链接。"
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func removeFolder() {
        do {
            try store.removeTaskFolder(from: taskID)
            folderURL = nil
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

// MARK: - Danger Button Style

/// 白底红字红描边危险按钮（v2-12 底部操作行"移到回收站"用，不再单独危险区）。
struct DangerButtonStyle: ButtonStyle {
    var height: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(SeqraTheme.danger)
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(
                SeqraTheme.cardBackground.opacity(configuration.isPressed ? 0.6 : 1),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .strokeBorder(SeqraTheme.danger.opacity(0.65), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

// MARK: - Panel Card Modifier

/// Context Panel 白卡：12 圆角 + 1px cardBorder（spec §1.3，无阴影）。
private struct PanelCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 2)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(SeqraTheme.divider.opacity(0.68))
                    .frame(height: 0.75)
            }
    }
}

private extension View {
    func panelCard() -> some View {
        modifier(PanelCardModifier())
    }
}

/// The same text view renders preview and editing, preserving line metrics.
struct InlineTaskNote: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var theme: ThemeManager
    let taskID: UUID
    @State private var editing = false
    @State private var error: String?
    @State private var hovered = false
    @State private var mouseMonitor: Any?

    private var currentNote: String { store.tasks.first { $0.id == taskID }?.note ?? "" }
    private var draft: Binding<String> {
        Binding(get: { store.noteDrafts[taskID] ?? currentNote }, set: { store.noteDrafts[taskID] = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("备注").font(.system(size: 14, weight: .medium)).foregroundStyle(SeqraTheme.textPrimary)
            NoteTextSurface(text: draft, editing: editing, color: NSColor(SeqraTheme.textSecondary),
                            begin: beginEditing, save: save, cancel: cancel)
                .frame(minHeight: 28)
                .transaction { $0.animation = nil }
                .overlay(alignment: .topLeading) {
                    if !editing && currentNote.isEmpty {
                        Text("双击添加备注").font(.system(size: 11.5))
                            .foregroundStyle(SeqraTheme.textTertiary).allowsHitTesting(false)
                    }
                }
                .background(editing ? (theme.glassPalette.isDark ? Color.black : Color.white).opacity(0.18) : Color.clear)
                .help("双击修改备注")
            if let error { Text(error).font(.system(size: 11)).foregroundStyle(SeqraTheme.danger) }
        }
        .onHover { hovered = $0 }
        .onAppear { if store.noteDrafts[taskID] != nil { beginEditing() } }
        .onDisappear { if editing { save() }; removeMonitor() }
    }

    private func beginEditing() {
        if store.noteDrafts[taskID] == nil { store.noteDrafts[taskID] = currentNote }
        editing = true
        error = nil
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                if !hovered && editing { save() }
                return event
            }
        }
    }
    private func removeMonitor() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
    }
    private func cancel() {
        editing = false
        store.noteDrafts.removeValue(forKey: taskID)
        error = nil
        removeMonitor()
    }
    private func save() {
        guard editing else { return }
        if store.updateNote(taskID: taskID, note: draft.wrappedValue) { cancel() }
        else { error = "保存失败，草稿已保留。请重试。" }
    }
}

final class InlineNoteTextView: NSTextView {
    static let noteFont = NSFont.systemFont(ofSize: 11.5)
    static var noteParagraph: NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 0
        paragraph.paragraphSpacing = 0
        paragraph.paragraphSpacingBefore = 0
        return paragraph
    }
    static var noteAttributes: [NSAttributedString.Key: Any] {
        [.font: noteFont, .paragraphStyle: noteParagraph, .kern: 0]
    }
    var beginEditing: (() -> Void)?
    var saveEditing: (() -> Void)?
    var cancelEditing: (() -> Void)?
    private let noteUndoManager = UndoManager()
    override var undoManager: UndoManager? { noteUndoManager }

    // Focusing the note must not scroll its outer reading column to an old caret.
    // Subsequent typing still uses AppKit's normal caret visibility behavior.
    private var acquiringFocus = false
    override func becomeFirstResponder() -> Bool {
        acquiringFocus = true
        defer { acquiringFocus = false }
        return super.becomeFirstResponder()
    }
    override func scrollRangeToVisible(_ range: NSRange) {
        if !acquiringFocus { super.scrollRangeToVisible(range) }
    }

    override func mouseDown(with event: NSEvent) {
        if !isEditable {
            if event.clickCount == 2 { beginEditing?() }
            return
        }
        super.mouseDown(with: event)
    }
    override func cancelOperation(_ sender: Any?) { cancelEditing?() }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isEditable && event.modifierFlags.contains(.command) {
            if event.keyCode == 36 { saveEditing?(); return true }
            if event.charactersIgnoringModifiers?.lowercased() == "z" {
                if event.modifierFlags.contains(.shift) { undoManager?.redo() }
                else { undoManager?.undo() }
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct NoteTextSurface: NSViewRepresentable {
    @Binding var text: String
    let editing: Bool
    let color: NSColor
    let begin: () -> Void
    let save: () -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> InlineNoteTextView {
        let view = InlineNoteTextView(frame: .zero)
        view.isEditable = false
        view.isRichText = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = true
        view.allowsUndo = true
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.font = InlineNoteTextView.noteFont
        view.defaultParagraphStyle = InlineNoteTextView.noteParagraph
        view.typingAttributes = InlineNoteTextView.noteAttributes
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.delegate = context.coordinator
        view.setAccessibilityLabel("备注")
        return view
    }
    func updateNSView(_ view: InlineNoteTextView, context: Context) {
        context.coordinator.parent = self
        let wasEditing = view.isEditable
        if view.string != text {
            view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: InlineNoteTextView.noteAttributes))
        }
        view.textColor = color
        view.insertionPointColor = color
        view.isEditable = editing
        view.isSelectable = editing
        view.typingAttributes = InlineNoteTextView.noteAttributes.merging([.foregroundColor: color]) { _, new in new }
        view.beginEditing = begin
        view.saveEditing = save
        view.cancelEditing = cancel
        if editing && !wasEditing {
            view.undoManager?.removeAllActions()
            DispatchQueue.main.async {
                guard view.isEditable else { return }
                let clip = view.enclosingScrollView?.contentView
                let origin = clip?.bounds.origin
                view.window?.makeFirstResponder(view)
                if let clip, let origin { clip.scroll(to: origin) }
            }
        } else if !editing && wasEditing {
            view.undoManager?.removeAllActions()
            if view.window?.firstResponder === view { view.window?.makeFirstResponder(nil) }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: InlineNoteTextView, context: Context) -> CGSize? {
        let width = max(1, proposal.width ?? 280)
        guard let layout = nsView.layoutManager, let container = nsView.textContainer else { return nil }
        // Measure the actual renderer, including its paragraph style and fallback
        // glyph metrics, rather than a second layout with different defaults.
        container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        let height = max(layout.usedRect(for: container).maxY, layout.extraLineFragmentRect.maxY)
        return CGSize(width: width, height: max(28, ceil(height)))
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteTextSurface
        init(_ parent: NoteTextSurface) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
    }
}


private struct CompletionPrompt: ViewModifier {
    @Binding var pending: PlannerTask?
    let store: PlannerStore
    func body(content: Content) -> some View {
        content.alert("仍有子任务未完成", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { task in
            Button("取消", role: .cancel) { pending = nil }
            Button("确认完成") { store.setTaskStatus(taskID: task.id, status: .done); pending = nil }
        } message: { task in
            Text("“\(task.title)”还有 \(store.steps(for: task).filter { $0.status != .done }.count) 个子任务未完成，仍要完成此任务吗？子任务将保留原状态。")
        }
    }
}
