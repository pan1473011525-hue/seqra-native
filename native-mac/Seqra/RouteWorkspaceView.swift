import SwiftUI
import AppKit
import UniformTypeIdentifiers

private enum TaskDensityMode: String, CaseIterable, Identifiable {
    case overview = "速览"
    case standard = "默认"

    var id: String { rawValue }
}

private let plannerSelectionAnimation = SeqraMotion.selection
private let flatGlassSelectionInset: CGFloat = 4

struct RouteWorkspaceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @AppStorage(AppSettings.Keys.appearanceMode) private var appearanceMode = SeqraAppearanceMode.system.rawValue
    @AppStorage(AppSettings.Keys.showCompletedInCurrent) private var showCompletedInCurrent = true
    @AppStorage(AppSettings.Keys.taskDensity) private var preferredTaskDensity = SeqraTaskDensitySetting.standard.rawValue
    @AppStorage(AppSettings.Keys.taskSortMode) private var taskSortModeRaw = TaskSortMode.manual.rawValue
    @AppStorage(AppSettings.Keys.taskSortDirection) private var taskSortDirectionRaw = TaskSortDirection.ascending.rawValue
    @Namespace private var moduleSelectionNamespace
    private let canvasRepository: TaskCanvasRepository
    private let dailyBoardRepository: DailyBoardRepository

    @State private var quickView: PlannerQuickView = .current
    @State private var activeModule = "全部"
    @State private var query = ""
    @State private var isAddingTask = false
    @State private var isAddingModule = false
    @State private var newModuleName = ""
    @State private var editingTask: PlannerTask?
    @State private var editingModuleName: String?
    @State private var moduleEditDraft = ""
    @State private var isEditingModule = false
    @State private var pendingRenameModule = ""
    @State private var pendingRenameTarget = ""
    @State private var isConfirmingModuleRename = false
    @State private var pendingDeleteModule = ""
    @State private var isConfirmingModuleDelete = false
    @State private var replacementModuleForDelete = ""
    @State private var isChoosingModuleReplacement = false
    @State private var isConfirmingModuleDeleteMigration = false
    @State private var isShowingModuleDeleteBlocked = false
    @State private var serverURL = ""
    @State private var serverStatusText = ""
    @State private var isCheckingServer = false
    @State private var draggingTaskID: UUID?
    @State private var taskDensity: TaskDensityMode = .standard
    @State private var canvasTask: PlannerTask?
    @State private var isShowingSortPopover = false
    @State private var themeTransitionTarget: SeqraAppearanceMode?
    @State private var themeTransitionOverlayOpacity: CGFloat = 0
    @State private var isThemeTransitioning = false
    private let sidebarControlHeight: CGFloat = 34
    private let headerControlHeight: CGFloat = 52

    init(canvasRepository: TaskCanvasRepository, dailyBoardRepository: DailyBoardRepository) {
        self.canvasRepository = canvasRepository
        self.dailyBoardRepository = dailyBoardRepository
        let startupFocus = AppSettings.startupFocus
        _quickView = State(initialValue: startupFocus == .incomplete ? .incomplete : .current)
        _taskDensity = State(initialValue: AppSettings.taskDensity == .overview ? .overview : .standard)
    }

    var body: some View {
        Group {
            if let canvasTask {
                TaskCanvasView(task: canvasTask, repository: canvasRepository) {
                    self.canvasTask = nil
                }
            } else {
                plannerShell
            }
        }
        .overlay {
            themeTransitionOverlay
        }
        .sheet(isPresented: $isAddingTask) {
            AddTaskView(anchorDate: anchorDate)
                .environmentObject(store)
        }
        .sheet(item: $editingTask) { task in
            EditTaskView(task: task)
                .environmentObject(store)
        }
        .sheet(isPresented: $isEditingModule) {
            ModuleNameSheet(name: $moduleEditDraft, original: editingModuleName ?? "") {
                requestModuleRename(from: editingModuleName ?? "")
            } onCancel: {
                editingModuleName = nil
                isEditingModule = false
            }
        }
        .sheet(isPresented: $isChoosingModuleReplacement) {
            ModuleReplacementSheet(
                deletedModule: pendingDeleteModule,
                replacement: $replacementModuleForDelete,
                options: replacementOptions,
                usageCount: moduleUsageCount(pendingDeleteModule)
            ) {
                pendingDeleteModule = ""
                replacementModuleForDelete = ""
                isChoosingModuleReplacement = false
            } onConfirm: {
                isChoosingModuleReplacement = false
                isConfirmingModuleDeleteMigration = true
            }
        }
        .alert("同步替换模块？", isPresented: $isConfirmingModuleRename) {
            Button("取消", role: .cancel) {}
            Button("同步替换") {
                applyModuleRename()
            }
        } message: {
            let count = moduleUsageCount(pendingRenameModule)
            Text("“\(pendingRenameModule)”已被 \(count) 个任务使用。确认后，这些任务便签的模块会同步替换为“\(pendingRenameTarget)”。")
        }
        .alert("删除模块预设？", isPresented: $isConfirmingModuleDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                deletePendingModule()
            }
        } message: {
            Text("确认删除“\(pendingDeleteModule)”模块预设？")
        }
        .alert("同步替换并删除模块？", isPresented: $isConfirmingModuleDeleteMigration) {
            Button("取消", role: .cancel) {}
            Button("同步替换并删除", role: .destructive) {
                deletePendingModuleWithReplacement()
            }
        } message: {
            let count = moduleUsageCount(pendingDeleteModule)
            Text("“\(pendingDeleteModule)”已被 \(count) 个任务使用。确认后，这些任务便签会同步改为“\(replacementModuleForDelete)”，然后删除原模块预设。")
        }
        .alert("无法删除模块", isPresented: $isShowingModuleDeleteBlocked) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("“\(pendingDeleteModule)”已被任务使用。请先新增另一个模块，再选择替换目标后删除。")
        }
        .onReceive(NotificationCenter.default.publisher(for: .openAddTaskSheet)) { _ in
            guard canvasTask == nil else { return }
            presentAddTask()
        }
        .onChange(of: preferredTaskDensity) { _, newValue in
            withAnimation(SeqraMotion.selection) {
                taskDensity = SeqraTaskDensitySetting(rawValue: newValue) == .overview ? .overview : .standard
            }
        }
    }

    private var plannerShell: some View {
        AppShell(
            sidebar: {
                SidebarView {
                    SidebarContentView {
                        sidebar
                    }
                }
            },
            workspace: {
            switch appState.route {
            case .settings:
                SettingsView()
            case .today:
                switch appState.todaySubpage {
                case .dashboard:
                    TodayWorkspaceView {
                        workspace
                    }
                case .dailyBoard:
                    DailyBoardView(
                        repository: dailyBoardRepository,
                        onEditTask: { editingTask = $0 },
                        onClose: { withAnimation(SeqraMotion.selection) { appState.todaySubpage = .dashboard } }
                    )
                case .summary:
                    SummaryView(
                        onEditTask: { editingTask = $0 },
                        onClose: { withAnimation(SeqraMotion.selection) { appState.todaySubpage = .dashboard } }
                    )
                }
            case .cycle:
                CycleView()
            case .task:
                TaskWorkspaceView(
                    onAddTask: presentAddTask,
                    onEditTask: presentEditTask,
                    onOpenCanvas: { canvasTask = $0 }
                )
            case .space:
                SpaceView()
            }
            },
            isContextPanelVisible: appState.isContextPanelVisible && appState.route != .settings,
            onShowContextPanel: { appState.isContextPanelVisible = true },
            contextPanel: {
                ContextPanelView(
                    selectedTask: selectedTaskForContext,
                    currentRoute: appState.route,
                    selectedCycle: appState.selectedCycle,
                    tasks: store.tasks,
                    onEdit: presentEditTask,
                    onClose: { appState.isContextPanelVisible = false }
                )
            }
        )
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            brand
            primaryNavigation
            LegacyTaskControls {
                periodControls
                quickViewControls
                workAssistSection
                searchField
                moduleSection
                dataTools
            }
        }
    }

    private var primaryNavigation: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("工作空间")
            ForEach(SeqraRoute.allCases) { route in
                Button {
                    navigate(to: route)
                } label: {
                    Label(route.title, systemImage: route.systemImage)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(SidebarButtonStyle(isActive: appState.route == route))
            }
        }
    }

    private var viewMode: PlannerViewMode {
        appState.currentCycleMode
    }

    private var anchorDate: Date {
        appState.currentCycleDate
    }

    private var viewModeBinding: Binding<PlannerViewMode> {
        Binding(
            get: { appState.currentCycleMode },
            set: { appState.currentCycleMode = $0 }
        )
    }

    private var anchorDateBinding: Binding<Date> {
        Binding(
            get: { appState.currentCycleDate },
            set: { appState.currentCycleDate = $0 }
        )
    }

    private var selectedTaskForContext: PlannerTask? {
        guard let selectedTask = appState.selectedTask else { return nil }
        return store.tasks.first(where: { $0.id == selectedTask.id }) ?? selectedTask
    }

    private var brand: some View {
        HStack(spacing: 12) {
            Image("SidebarIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))

            VStack(alignment: .leading, spacing: 3) {
                Text(AppBrand.nameCN)
                    .font(.headline)
                    .fontWeight(.bold)
            }
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private var periodControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("周期视图")
            SidebarSegmentedControl(selection: viewModeBinding, height: sidebarControlHeight)

            SectionLabel("国历周期")
            Text(rangeTitle)
                .font(.system(size: 17, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.86)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .center)

            HStack(spacing: 6) {
                Button {
                    moveRange(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SidebarUtilityButtonStyle())
                .disabled(viewMode == .all)

                Button("回到今天") {
                    withAnimation(SeqraMotion.selection) {
                        appState.currentCycleDate = Date().startOfDay
                        quickView = .current
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(SidebarUtilityButtonStyle())
                .disabled(viewMode == .all)

                Button {
                    moveRange(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SidebarUtilityButtonStyle())
                .disabled(viewMode == .all)
            }
            .frame(height: sidebarControlHeight)
        }
    }

    private var quickViewControls: some View {
        let items: [(view: PlannerQuickView, icon: String)] = [
            (.current, "calendar"),
            (.incomplete, "circle.dashed"),
            (.done, "checkmark.circle")
        ]
        let selectedIndex = items.firstIndex { $0.view == quickView } ?? 0

        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("快速查看")
            ZStack(alignment: .leading) {
                SlidingSelectionBackground(
                    count: items.count,
                    selectedIndex: selectedIndex,
                    cornerRadius: 7,
                    inset: flatGlassSelectionInset
                )

                SegmentDividers(count: items.count, color: .white.opacity(0.38), height: sidebarControlHeight * 0.46)

                HStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.view.id) { _, item in
                        Button {
                            withAnimation(plannerSelectionAnimation) {
                                leaveFocusedPage()
                                quickView = item.view
                            }
                        } label: {
                            Image(systemName: item.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: sidebarControlHeight, maxHeight: sidebarControlHeight)
                                .foregroundStyle(quickView == item.view ? .white : SeqraTheme.text)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(item.view.rawValue)
                    }
                }
            }
            .frame(height: sidebarControlHeight)
            .flatGlassCapsule(cornerRadius: 8)
        }
    }

    private var workAssistSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("工作辅助")
            Button {
                withAnimation(SeqraMotion.selection) {
                    appState.route = .today
                    appState.todaySubpage = .dailyBoard
                    appState.isContextPanelVisible = true
                }
            } label: {
                Label("今日任务", systemImage: "list.clipboard")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(SidebarButtonStyle(isActive: appState.route == .today && appState.todaySubpage == .dailyBoard))

            Button {
                withAnimation(SeqraMotion.selection) {
                    appState.route = .today
                    appState.todaySubpage = .summary
                    appState.isContextPanelVisible = true
                }
            } label: {
                Label("任务总结", systemImage: "doc.text")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(SidebarButtonStyle(isActive: appState.route == .today && appState.todaySubpage == .summary))
        }
    }

    private func quickIconButton(_ item: PlannerQuickView, icon: String) -> some View {
        Button {
            leaveFocusedPage()
            quickView = item
        } label: {
            Label(item.rawValue, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(maxWidth: .infinity, minHeight: sidebarControlHeight)
        }
        .buttonStyle(SidebarIconButtonStyle(isActive: quickView == item))
        .help(item.rawValue)
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("搜索")
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SeqraTheme.secondaryText)
                TextField("搜索工作、模块、便签", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
        }
    }

    private var moduleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("模块")
                Spacer()
                Button {
                    newModuleName = ""
                    isAddingModule = true
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 34, height: 26)
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
                .controlSize(.small)
                .popover(isPresented: $isAddingModule, arrowEdge: .bottom) {
                    AddModulePopover(name: $newModuleName, onCancel: {
                        newModuleName = ""
                        isAddingModule = false
                    }) {
                        addNamedModule()
                    }
                }
            }

            ScrollView {
                VStack(spacing: 5) {
                    moduleButton("全部", count: store.tasks.filter { !$0.isDeleted }.count)
                    ForEach(store.modules, id: \.self) { module in
                        moduleRow(module, count: store.tasks.filter { !$0.isDeleted && $0.module == module }.count)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func moduleButton(_ module: String, count: Int) -> some View {
        Button {
            withAnimation(plannerSelectionAnimation) {
                leaveFocusedPage()
                activeModule = module
            }
        } label: {
            sidebarModuleLabel(module, count: count)
        }
        .buttonStyle(.plain)
    }

    private func sidebarModuleLabel(_ module: String, count: Int) -> some View {
        let isActive = activeModule == module

        return ZStack {
            if isActive {
                RoundedRectangle(cornerRadius: 7)
                    .fill(PlannerGlass.accentMaterial)
                    .matchedGeometryEffect(id: "moduleSelection", in: moduleSelectionNamespace)
            }

            HStack {
                Text(module)
                    .lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isActive ? .white.opacity(0.78) : SeqraTheme.secondaryText)
            }
            .font(.subheadline.weight(.bold))
            .padding(.horizontal, 12)
            .foregroundStyle(isActive ? .white : SeqraTheme.text)
        }
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .background(isActive ? Color.clear : SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(isActive ? Color.clear : SeqraTheme.controlStroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(isActive ? 0.14 : 0.05), radius: isActive ? 6 : 4, y: isActive ? 3 : 2)
    }

    private func moduleRow(_ module: String, count: Int) -> some View {
        Button {
            withAnimation(plannerSelectionAnimation) {
                leaveFocusedPage()
                activeModule = module
            }
        } label: {
            sidebarModuleLabel(module, count: count)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("重命名") {
                editingModuleName = module
                moduleEditDraft = module
                isEditingModule = true
            }
            Button("删除", role: .destructive) {
                requestModuleDelete(module)
            }
        }
    }

    private func addNamedModule() {
        let trimmed = newModuleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isAddingModule = false
            return
        }
        store.ensureModule(trimmed)
        withAnimation(SeqraMotion.selection) {
            activeModule = trimmed
        }
        newModuleName = ""
        isAddingModule = false
    }

    private func requestModuleRename(from oldName: String) {
        let trimmed = moduleEditDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != oldName, !store.modules.contains(trimmed) else {
            editingModuleName = nil
            isEditingModule = false
            return
        }

        pendingRenameModule = oldName
        pendingRenameTarget = trimmed
        editingModuleName = nil
        isEditingModule = false

        if moduleUsageCount(oldName) > 0 {
            isConfirmingModuleRename = true
        } else {
            applyModuleRename()
        }
    }

    private func applyModuleRename() {
        guard !pendingRenameModule.isEmpty, !pendingRenameTarget.isEmpty else { return }
        let oldName = pendingRenameModule
        let newName = pendingRenameTarget
        store.renameModule(oldName, to: newName)
        withAnimation(SeqraMotion.selection) {
            if activeModule == oldName {
                activeModule = newName
            }
        }
        pendingRenameModule = ""
        pendingRenameTarget = ""
    }

    private func requestModuleDelete(_ module: String) {
        pendingDeleteModule = module
        let count = moduleUsageCount(module)
        guard count > 0 else {
            isConfirmingModuleDelete = true
            return
        }

        let options = replacementOptions
        guard let first = options.first else {
            isShowingModuleDeleteBlocked = true
            return
        }

        replacementModuleForDelete = first
        isChoosingModuleReplacement = true
    }

    private func deletePendingModule() {
        guard !pendingDeleteModule.isEmpty else { return }
        store.deleteModulePreset(pendingDeleteModule)
        withAnimation(SeqraMotion.selection) {
            if activeModule == pendingDeleteModule {
                activeModule = "全部"
            }
        }
        pendingDeleteModule = ""
    }

    private func deletePendingModuleWithReplacement() {
        guard !pendingDeleteModule.isEmpty, !replacementModuleForDelete.isEmpty else { return }
        let deletedModule = pendingDeleteModule
        let replacement = replacementModuleForDelete
        store.deleteModulePreset(deletedModule, replacingTasksWith: replacement)
        withAnimation(SeqraMotion.selection) {
            if activeModule == deletedModule {
                activeModule = replacement
            }
        }
        pendingDeleteModule = ""
        replacementModuleForDelete = ""
    }

    private func moduleUsageCount(_ module: String) -> Int {
        store.tasks.filter { !$0.isDeleted && $0.module == module }.count
    }

    private var replacementOptions: [String] {
        store.modules.filter { $0 != pendingDeleteModule }
    }

    private var dataTools: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("个人数据")
            HStack(spacing: 8) {
                dataIcon("trash", title: "回收站") {
                    withAnimation(SeqraMotion.selection) {
                        leaveFocusedPage()
                        quickView = .trash
                    }
                }
                dataIcon("square.and.arrow.up", title: "导出") { exportData() }
                dataIcon("square.and.arrow.down", title: "导入") { importData() }
            }
            .opacity(0.78)
        }
    }

    private func dataIcon(_ icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
        .help(title)
    }

    private var serverSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("局域网服务器")

            HStack(spacing: 6) {
                TextField("http://10.100.11.86:3100", text: $serverURL)
                    .textFieldStyle(.plain)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(SeqraTheme.fieldStroke))
                    .disabled(isCheckingServer)

                Button {
                    checkServer()
                } label: {
                    if isCheckingServer {
                        ProgressView()
                            .scaleEffect(0.6)
                            .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "arrow.trianglehead.2.clockwise")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 28, height: 28)
                            .contentShape(RoundedRectangle(cornerRadius: 7))
                    }
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
                .disabled(isCheckingServer || serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("测试连接")
            }

            if !serverStatusText.isEmpty {
                Text(serverStatusText)
                    .font(.caption2)
                    .foregroundStyle(serverStatusColor)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .opacity(0.78)
        .onAppear {
            if let saved = ServerConnectionService().getServerBaseURL() {
                serverURL = saved.absoluteString
            }
        }
    }

    private var serverStatusColor: Color {
        if serverStatusText.contains("成功") { return .green }
        if serverStatusText.contains("失败") || serverStatusText.contains("无法") || serverStatusText.contains("无效") || serverStatusText.contains("不兼容") { return .red }
        return SeqraTheme.secondaryText
    }

    private func checkServer() {
        let trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            serverStatusText = "请输入服务器地址"
            return
        }

        let service = ServerConnectionService()
        guard validatedURL(trimmed, service: service) != nil else { return }

        isCheckingServer = true
        serverStatusText = ""

        Task {
            let result = await service.checkHealth()
            await MainActor.run {
                isCheckingServer = false
                serverStatusText = result.message
            }
        }
    }

    private func validatedURL(_ raw: String, service: ServerConnectionService) -> String? {
        do {
            try service.setServerBaseURL(raw)
            return raw
        } catch {
            serverStatusText = "地址格式无效"
            return nil
        }
    }

    private var workspace: some View {
        let todayRange = anchorDate.startOfDay...anchorDate.startOfDay
        let weeklyRange = store.range(for: .week, anchor: anchorDate)
        let todayTasks = scopedTasks(in: todayRange)
        let weeklyTasks = scopedTasks(in: weeklyRange)
        let recentTasks = store.tasks
            .filter { !$0.isDeleted && (activeModule == "全部" || $0.module == activeModule) }
            .sorted { $0.updatedAt > $1.updatedAt }

        return ZStack(alignment: .bottomTrailing) {
            TodayView(
                header: { header },
                focus: { TodayFocusSection(tasks: todayTasks, onSelect: appState.selectTask) },
                tasks: { TodayTaskSection { taskGrid(todayTasks) } },
                timeline: { TodayTimelineSection(tasks: todayTasks, onSelect: appState.selectTask) },
                weekly: { WeeklyProgressSection(tasks: weeklyTasks) },
                recent: { RecentTasksSection(tasks: recentTasks, onSelect: appState.selectTask) }
            )

            Button {
                presentAddTask()
            } label: {
                AddTaskGlyph()
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(FlatGlassCircleButtonStyle())
            .contentShape(Circle())
            .padding(24)
        }
    }

    private func scopedTasks(in range: ClosedRange<Date>) -> [PlannerTask] {
        store.tasks
            .filter {
                !$0.isDeleted &&
                (activeModule == "全部" || $0.module == activeModule) &&
                store.taskOverlaps($0, range: range)
            }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.order < rhs.order : lhs.start < rhs.start
            }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 8) {
                Group {
                    if quickView != .current {
                        Button {
                            withAnimation(SeqraMotion.selection) {
                                quickView = .current
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: headerControlHeight, height: headerControlHeight)
                                .contentShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 8))
                        .help("返回")
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .leading)))

                Text(workspaceTitle)
                    .font(.system(size: 24, weight: .bold))
                    .lineLimit(1)
                    .frame(minWidth: 92, alignment: .leading)
            }

            if viewMode == .week && quickView == .current {
                weekStrip
            }

            Spacer(minLength: 12)
            HStack(spacing: 12) {
                sortControls
                densityToggle
                appearanceToggleButton
                DateSelectorButton(title: "指定日期", date: anchorDateBinding)
                    .frame(width: quickView == .trash ? 218 : 242)
            }
        }
    }

    private var sortControls: some View {
        HStack(spacing: 8) {
            Button {
                dismissTextInputFocus()
                isShowingSortPopover.toggle()
            } label: {
                Text(taskSortMode.title)
                    .font(.callout.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                    .frame(width: 92, height: headerControlHeight - flatGlassSelectionInset * 2)
                    .background(PlannerGlass.accentMaterial, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.24), lineWidth: 1))
                    .shadow(color: PlannerGlass.accent.opacity(0.16), radius: 5, x: 0, y: 3)
                    .padding(flatGlassSelectionInset)
                    .frame(width: 100, height: headerControlHeight)
                    .contentShape(RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .flatGlassCapsule(cornerRadius: 9)
            .popover(isPresented: $isShowingSortPopover, arrowEdge: .bottom) {
                SortModePopover(selectedMode: taskSortMode) { mode in
                    withAnimation(SeqraMotion.selection) {
                        taskSortModeRaw = mode.rawValue
                    }
                    isShowingSortPopover = false
                }
            }
            .help("选择当前任务列表排序方式")

            Button {
                withAnimation(SeqraMotion.selection) {
                    taskSortDirectionRaw = taskSortDirection == .ascending
                        ? TaskSortDirection.descending.rawValue
                        : TaskSortDirection.ascending.rawValue
                }
            } label: {
                Image(systemName: taskSortDirection.systemImage)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(taskSortMode == .manual ? SeqraTheme.secondaryText : .white)
                    .frame(
                        width: headerControlHeight - flatGlassSelectionInset * 2,
                        height: headerControlHeight - flatGlassSelectionInset * 2
                    )
                    .background(
                        taskSortMode == .manual ? SeqraTheme.controlFill : PlannerGlass.accentMaterial,
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(
                                taskSortMode == .manual ? SeqraTheme.controlStroke : .white.opacity(0.24),
                                lineWidth: 1
                            )
                    )
                    .shadow(
                        color: taskSortMode == .manual ? .black.opacity(0.035) : PlannerGlass.accent.opacity(0.16),
                        radius: taskSortMode == .manual ? 3 : 5,
                        x: 0,
                        y: taskSortMode == .manual ? 1 : 3
                    )
                    .padding(flatGlassSelectionInset)
                    .frame(width: headerControlHeight, height: headerControlHeight)
                    .contentShape(RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .flatGlassCapsule(cornerRadius: 9)
            .disabled(taskSortMode == .manual)
            .opacity(taskSortMode == .manual ? 0.62 : 1)
            .help(taskSortMode == .manual ? "默认排序使用手动顺序" : "切换\(taskSortDirection.title)")
        }
    }

    private var densityToggle: some View {
        let modes = TaskDensityMode.allCases
        let selectedIndex = modes.firstIndex(of: taskDensity) ?? 0

        return ZStack(alignment: .leading) {
            SlidingSelectionBackground(
                count: modes.count,
                selectedIndex: selectedIndex,
                cornerRadius: 8,
                inset: flatGlassSelectionInset
            )

            SegmentDividers(count: modes.count, color: .white.opacity(0.42), height: 22)

            HStack(spacing: 0) {
                ForEach(modes) { mode in
                    Button {
                        withAnimation(plannerSelectionAnimation) {
                            taskDensity = mode
                            preferredTaskDensity = mode == .overview
                                ? SeqraTaskDensitySetting.overview.rawValue
                                : SeqraTaskDensitySetting.standard.rawValue
                        }
                    } label: {
                        Text(mode.rawValue)
                            .font(.callout.weight(.bold))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .foregroundStyle(taskDensity == mode ? .white : SeqraTheme.text)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(width: 128, height: headerControlHeight)
        .flatGlassCapsule(cornerRadius: 9)
        .help("切换任务卡片显示密度")
    }

    private var appearanceToggleButton: some View {
        let isDark = colorScheme == .dark
        return Button {
            toggleAppearanceModeSoftly()
        } label: {
            Image(systemName: isDark ? "sun.max" : "moon")
                .font(.system(size: 17, weight: .bold))
        }
        .buttonStyle(HeaderAccentIconButtonStyle(size: headerControlHeight, inset: flatGlassSelectionInset))
        .help(isDark ? "切换到浅色模式" : "切换到深色模式")
    }

    private var themeTransitionOverlay: some View {
        Rectangle()
            .fill(themeTransitionOverlayColor.opacity(themeTransitionOverlayOpacity))
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }

    private var themeTransitionOverlayColor: Color {
        let target = themeTransitionTarget ?? (colorScheme == .dark ? .light : .dark)
        return target == .dark
            ? Color.black
            : Color(red: 0.953, green: 0.973, blue: 0.969)
    }

    private var themeTransitionPeakOpacity: CGFloat {
        let target = themeTransitionTarget ?? (colorScheme == .dark ? .light : .dark)
        return target == .dark ? 0.18 : 0.20
    }

    private var weekStrip: some View {
        let range = store.range(for: .week, anchor: anchorDate)
        let days = (0..<7).compactMap { Calendar.planner.date(byAdding: .day, value: $0, to: range.lowerBound) }
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        let selectedIndex = days.firstIndex { Calendar.planner.isDate($0, inSameDayAs: anchorDate) } ?? 0
        let cellWidth: CGFloat = 58
        let spacing: CGFloat = 6

        return ZStack(alignment: .leading) {
            HStack(spacing: spacing) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, _ in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(SeqraTheme.controlFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(SeqraTheme.controlStroke, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
                        .frame(width: cellWidth, height: headerControlHeight)
                }
            }

            RoundedRectangle(cornerRadius: 8)
                .fill(PlannerGlass.accentMaterial)
                .frame(width: cellWidth, height: headerControlHeight)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.24), lineWidth: 1))
                .shadow(color: PlannerGlass.accent.opacity(0.16), radius: 5, x: 0, y: 3)
                .offset(x: CGFloat(selectedIndex) * (cellWidth + spacing))
                .animation(plannerSelectionAnimation, value: selectedIndex)

            HStack(spacing: spacing) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, date in
                    let isActive = Calendar.planner.isDate(date, inSameDayAs: anchorDate)
                    Button {
                        withAnimation(plannerSelectionAnimation) {
                            appState.currentCycleDate = date
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Text("周\(names[index])")
                                .font(.caption.weight(.bold))
                            Text("\(Calendar.planner.component(.month, from: date))/\(Calendar.planner.component(.day, from: date))")
                                .font(.caption)
                        }
                        .frame(width: cellWidth, height: headerControlHeight)
                        .foregroundStyle(isActive ? .white : SeqraTheme.text)
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func summaryPanel(_ tasks: [PlannerTask]) -> some View {
        HStack(spacing: 10) {
            metric("周期工作", tasks.count)
            metric("推进中", tasks.filter { $0.status == .active }.count)
            metric("已完成", tasks.filter { $0.status == .done }.count)

            HStack(alignment: .center, spacing: 12) {
                SummaryBadge()
                Text(store.summary(for: tasks, quickView: quickView, mode: viewMode))
                    .font(.callout.weight(.semibold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.82)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .center)
            .background(SeqraTheme.summaryBackground, in: RoundedRectangle(cornerRadius: 8))
        }
        .padding(10)
        .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))
    }

    private func metric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraTheme.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(1)
            Text("\(value)")
                .font(.system(size: 24, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(width: 104, alignment: .center)
        .frame(minHeight: 82, alignment: .center)
        .padding(.horizontal, 10)
        .background(SeqraTheme.metricBackground, in: RoundedRectangle(cornerRadius: 8))
    }

    private func taskGrid(_ tasks: [PlannerTask]) -> some View {
        let isCompact = taskDensity == .overview
        let spacing: CGFloat = isCompact ? 10 : 14
        let minimumWidth: CGFloat = isCompact ? 220 : 300
        let canReorder = taskSortMode == .manual

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: spacing)], spacing: spacing) {
            ForEach(tasks) { task in
                Group {
                    if isCompact {
                        CompactTaskCardView(task: task) { selectedTask in
                            presentEditTask(selectedTask)
                        } onOpenCanvas: { selectedTask in
                            canvasTask = selectedTask
                        } onSelect: { selectedTask in
                            appState.selectTask(selectedTask)
                        }
                    } else {
                        TaskCardView(task: task) { selectedTask in
                            presentEditTask(selectedTask)
                        } onOpenCanvas: { selectedTask in
                            canvasTask = selectedTask
                        } onSelect: { selectedTask in
                            appState.selectTask(selectedTask)
                        }
                    }
                }
                .environmentObject(store)
                .motionHoverLift()
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
                .overlay(alignment: .top) {
                    if canReorder {
                        dragHandle(for: task)
                    }
                }
                .onDrop(
                    of: [.text],
                    delegate: TaskReorderDropDelegate(
                        targetTask: task,
                        visibleTasks: tasks,
                        draggingTaskID: $draggingTaskID,
                        store: store
                    )
                )
            }
        }
        .animation(SeqraMotion.grid, value: tasks.map(\.id))
        .animation(SeqraMotion.grid, value: taskDensity)
        .animation(SeqraMotion.grid, value: taskSortModeRaw)
        .animation(SeqraMotion.grid, value: taskSortDirectionRaw)
        .animation(SeqraMotion.grid, value: quickView)
        .animation(SeqraMotion.grid, value: viewMode)
        .overlay {
            if tasks.isEmpty {
                VStack(spacing: 8) {
                    Text("这个范围还没有任务")
                        .font(.headline)
                    Text("点击右下角添加任务，序格会保存到本地数据库。")
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
            }
        }
    }

    private func dragHandle(for task: PlannerTask) -> some View {
        TaskDragHandle(taskID: task.id, draggingTaskID: $draggingTaskID)
    }

    private var rangeTitle: String {
        if viewMode == .all {
            return "全部任务"
        }

        let range = store.range(for: viewMode, anchor: anchorDate)
        switch viewMode {
        case .week:
            return "\(store.shortDateLabel(range.lowerBound)) - \(store.shortDateLabel(range.upperBound))"
        case .month:
            return "\(Calendar.planner.component(.year, from: range.lowerBound) % 100) 年 \(Calendar.planner.component(.month, from: range.lowerBound)) 月"
        case .quarter:
            let quarter = (Calendar.planner.component(.month, from: range.lowerBound) - 1) / 3 + 1
            return "\(Calendar.planner.component(.year, from: range.lowerBound) % 100) 年 Q\(quarter)"
        case .all:
            return "全部任务"
        }
    }

    private var viewChip: String {
        if quickView != .current {
            return quickView.rawValue
        }
        if viewMode == .all {
            return "全览排期"
        }
        return "\(viewMode.rawValue)排期"
    }

    private func exportData() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Seqra-\(store.shortDateLabel(Date())).json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            store.exportData(to: url)
        }
    }

    private func importData() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            store.importData(from: url)
            withAnimation(SeqraMotion.selection) {
                activeModule = "全部"
                quickView = .current
            }
        }
    }

    private var workspaceTitle: String {
        if quickView != .current {
            return quickView.rawValue
        }
        switch viewMode {
        case .week: return "本周工作"
        case .month: return "\(Calendar.planner.component(.month, from: anchorDate)) 月工作"
        case .quarter:
            let quarter = (Calendar.planner.component(.month, from: anchorDate) - 1) / 3 + 1
            return "Q\(quarter) 工作"
        case .all:
            return "全览工作"
        }
    }

    private var taskSortMode: TaskSortMode {
        TaskSortMode(rawValue: taskSortModeRaw) ?? .manual
    }

    private var taskSortDirection: TaskSortDirection {
        TaskSortDirection(rawValue: taskSortDirectionRaw) ?? .ascending
    }

    private func moveRange(_ direction: Int) {
        withAnimation(SeqraMotion.selection) {
            leaveFocusedPage()
            quickView = .current
            let calendar = Calendar.planner
            switch viewMode {
            case .week:
                appState.currentCycleDate = calendar.date(byAdding: .day, value: direction * 7, to: anchorDate) ?? anchorDate
            case .month:
                appState.currentCycleDate = calendar.date(byAdding: .month, value: direction, to: anchorDate) ?? anchorDate
            case .quarter:
                appState.currentCycleDate = calendar.date(byAdding: .month, value: direction * 3, to: anchorDate) ?? anchorDate
            case .all:
                break
            }
        }
    }

    private func toggleAppearanceModeSoftly() {
        let nextMode: SeqraAppearanceMode = colorScheme == .dark ? .light : .dark

        guard !AppSettings.reduceMotion else {
            appearanceMode = nextMode.rawValue
            return
        }

        guard !isThemeTransitioning else { return }
        isThemeTransitioning = true
        themeTransitionTarget = nextMode

        withAnimation(.easeOut(duration: 0.055)) {
            themeTransitionOverlayOpacity = themeTransitionPeakOpacity
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.035) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                appearanceMode = nextMode.rawValue
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.035) {
                withAnimation(.easeOut(duration: 0.15)) {
                    themeTransitionOverlayOpacity = 0
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                    themeTransitionTarget = nil
                    isThemeTransitioning = false
                }
            }
        }
    }

    private func presentAddTask() {
        leaveFocusedPage()
        isAddingTask = true
    }

    private func presentEditTask(_ task: PlannerTask) {
        editingTask = task
    }

    private func navigate(to route: SeqraRoute) {
        withAnimation(SeqraMotion.selection) {
            appState.navigate(to: route)
            if route == .task {
                quickView = .incomplete
            }
        }
    }

    private func leaveFocusedPage() {
        appState.todaySubpage = .dashboard
    }
}

enum PlannerGlass {
    static let accent = SeqraTheme.accent
    static let text = SeqraTheme.text
    static let accentMaterial = accent.opacity(0.92)
}

private struct FlatGlassControlModifier: ViewModifier {
    var isActive = false
    var isPressed = false
    var cornerRadius: CGFloat = 8
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(stroke, lineWidth: 1)
            )
            .shadow(color: shadow, radius: isActive ? 5 : 3, x: 0, y: isActive ? 3 : 1)
            .offset(y: isPressed && isEnabled ? 1 : 0)
            .scaleEffect(isPressed && isEnabled ? 0.995 : 1)
            .animation(SeqraMotion.press, value: isPressed)
            .animation(SeqraMotion.reveal, value: isActive)
    }

    private var background: some ShapeStyle {
        if isActive {
            return AnyShapeStyle(PlannerGlass.accentMaterial)
        }
        return AnyShapeStyle(SeqraTheme.controlFill)
    }

    private var stroke: Color {
        isActive ? .white.opacity(0.30) : SeqraTheme.controlStroke
    }

    private var shadow: Color {
        isActive ? PlannerGlass.accent.opacity(0.16) : .black.opacity(0.055)
    }
}

private struct FlatGlassCapsuleModifier: ViewModifier {
    var cornerRadius: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .background(SeqraTheme.controlCapsuleFill, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(SeqraTheme.controlStroke, lineWidth: 1))
            .shadow(color: .black.opacity(0.035), radius: 3, x: 0, y: 1)
    }
}

struct FlatGlassIconButtonStyle: ButtonStyle {
    var isActive = false
    var cornerRadius: CGFloat = 8
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isActive ? .white : PlannerGlass.text)
            .flatGlassControl(isActive: isActive, isPressed: configuration.isPressed, cornerRadius: cornerRadius)
            .opacity(isEnabled ? 1 : 0.48)
    }
}

struct HeaderAccentIconButtonStyle: ButtonStyle {
    var size: CGFloat
    var inset: CGFloat
    var cornerRadius: CGFloat = 9
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: size - inset * 2, height: size - inset * 2)
            .background(PlannerGlass.accentMaterial, in: RoundedRectangle(cornerRadius: cornerRadius - 1))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius - 1)
                    .strokeBorder(.white.opacity(0.24), lineWidth: 1)
            )
            .shadow(color: PlannerGlass.accent.opacity(0.16), radius: 5, x: 0, y: 3)
            .padding(inset)
            .frame(width: size, height: size)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .flatGlassCapsule(cornerRadius: cornerRadius)
            .offset(y: configuration.isPressed && isEnabled ? 1 : 0)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.995 : 1)
            .opacity(isEnabled ? 1 : 0.48)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

struct HeaderAccentTextButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    var inset: CGFloat = flatGlassSelectionInset
    var cornerRadius: CGFloat = 9
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: height - inset * 2)
            .background(PlannerGlass.accentMaterial, in: RoundedRectangle(cornerRadius: cornerRadius - 1))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius - 1)
                    .strokeBorder(.white.opacity(0.24), lineWidth: 1)
            )
            .shadow(color: PlannerGlass.accent.opacity(0.16), radius: 5, x: 0, y: 3)
            .padding(inset)
            .frame(height: height)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .flatGlassCapsule(cornerRadius: cornerRadius)
            .offset(y: configuration.isPressed && isEnabled ? 1 : 0)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.995 : 1)
            .opacity(isEnabled ? 1 : 0.48)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

struct HeaderGlassTextButtonStyle: ButtonStyle {
    var isActive = false
    var height: CGFloat = 52
    var cornerRadius: CGFloat = 9
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.bold))
            .foregroundStyle(PlannerGlass.accent)
            .padding(.horizontal, 14)
            .frame(height: height)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .background(activeTint, in: RoundedRectangle(cornerRadius: cornerRadius))
            .flatGlassCapsule(cornerRadius: cornerRadius)
            .offset(y: configuration.isPressed && isEnabled ? 1 : 0)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.995 : 1)
            .opacity(isEnabled ? 1 : 0.48)
            .animation(SeqraMotion.press, value: configuration.isPressed)
            .animation(SeqraMotion.reveal, value: isActive)
    }

    private var activeTint: Color {
        isActive ? PlannerGlass.accent.opacity(0.10) : .clear
    }
}

struct FlatGlassTextButtonStyle: ButtonStyle {
    var isActive = false
    var height: CGFloat = 34
    var cornerRadius: CGFloat = 8
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(isActive ? .white : PlannerGlass.text)
            .padding(.horizontal, 13)
            .frame(minHeight: height)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .flatGlassControl(isActive: isActive, isPressed: configuration.isPressed, cornerRadius: cornerRadius)
            .opacity(isEnabled ? 1 : 0.48)
    }
}

struct FlatGlassCircleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    PlannerGlass.accent.opacity(0.94),
                                    PlannerGlass.accent.opacity(0.88),
                                    PlannerGlass.accent.opacity(0.96)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    .white.opacity(0.22),
                                    .white.opacity(0.05),
                                    .black.opacity(0.04)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .overlay(Circle().strokeBorder(.white.opacity(0.24), lineWidth: 0.8))
            .shadow(color: PlannerGlass.accent.opacity(0.24), radius: 13, x: 0, y: 8)
            .shadow(color: .white.opacity(0.22), radius: 2, x: -1, y: -1)
            .offset(y: configuration.isPressed && isEnabled ? 1 : 0)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.992 : 1)
            .opacity(isEnabled ? 1 : 0.48)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

struct AddTaskGlyph: View {
    var body: some View {
        ZStack {
            CurvedAddPlusShape()
                .fill(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.98),
                            .white.opacity(0.86),
                            .white.opacity(0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .white.opacity(0.24), radius: 2.5, x: 0, y: 0)
                .shadow(color: PlannerGlass.accent.opacity(0.12), radius: 1.2, x: 0, y: 1)

            CurvedAddPlusHighlightShape()
                .stroke(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.72),
                            .white.opacity(0.00)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round)
                )
                .opacity(0.72)
        }
        .frame(width: 28, height: 28)
        .accessibilityLabel("新增任务")
    }
}

private struct CurvedAddPlusShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 52
        let offsetX = rect.midX - 26 * scale
        let offsetY = rect.midY - 26 * scale

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: offsetX + x * scale, y: offsetY + y * scale)
        }

        var path = Path()
        path.move(to: p(26, 12.8))
        path.addCurve(to: p(28.95, 15.75), control1: p(27.65, 12.8), control2: p(28.95, 14.1))
        path.addLine(to: p(28.95, 22.95))
        path.addLine(to: p(36.25, 22.95))
        path.addCurve(to: p(39.2, 25.9), control1: p(37.9, 22.95), control2: p(39.2, 24.25))
        path.addCurve(to: p(36.25, 28.85), control1: p(39.2, 27.55), control2: p(37.9, 28.85))
        path.addLine(to: p(28.95, 28.85))
        path.addLine(to: p(28.95, 36.25))
        path.addCurve(to: p(26, 39.2), control1: p(28.95, 37.9), control2: p(27.65, 39.2))
        path.addCurve(to: p(23.05, 36.25), control1: p(24.35, 39.2), control2: p(23.05, 37.9))
        path.addLine(to: p(23.05, 28.85))
        path.addLine(to: p(15.75, 28.85))
        path.addCurve(to: p(12.8, 25.9), control1: p(14.1, 28.85), control2: p(12.8, 27.55))
        path.addCurve(to: p(15.75, 22.95), control1: p(12.8, 24.25), control2: p(14.1, 22.95))
        path.addLine(to: p(23.05, 22.95))
        path.addLine(to: p(23.05, 15.75))
        path.addCurve(to: p(26, 12.8), control1: p(23.05, 14.1), control2: p(24.35, 12.8))
        path.closeSubpath()
        return path
    }
}

private struct CurvedAddPlusHighlightShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 52
        let offsetX = rect.midX - 26 * scale
        let offsetY = rect.midY - 26 * scale

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: offsetX + x * scale, y: offsetY + y * scale)
        }

        var path = Path()
        path.move(to: p(25.9, 14.8))
        path.addCurve(to: p(27.35, 16.25), control1: p(26.7, 14.8), control2: p(27.35, 15.45))
        path.addLine(to: p(27.35, 23.95))
        path.addLine(to: p(35.2, 23.95))
        return path
    }
}

extension View {
    func flatGlassControl(isActive: Bool = false, isPressed: Bool = false, cornerRadius: CGFloat = 8) -> some View {
        modifier(FlatGlassControlModifier(isActive: isActive, isPressed: isPressed, cornerRadius: cornerRadius))
    }

    func flatGlassCapsule(cornerRadius: CGFloat = 8) -> some View {
        modifier(FlatGlassCapsuleModifier(cornerRadius: cornerRadius))
    }
}

struct TaskDragHandle: View {
    let taskID: UUID
    @Binding var draggingTaskID: UUID?
    @State private var isHovering = false

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.clear)
            .frame(width: 72, height: 16)
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.black.opacity(0.16))
                    .frame(width: 52, height: 4)
                    .padding(.top, 6)
                    .opacity(isHovering || draggingTaskID == taskID ? 1 : 0)
                    .animation(SeqraMotion.reveal, value: isHovering)
                    .animation(SeqraMotion.reveal, value: draggingTaskID)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onHover { hover in
                withAnimation(SeqraMotion.hover) {
                    isHovering = hover
                }
            }
            .onDrag {
                draggingTaskID = taskID
                return NSItemProvider(object: taskID.uuidString as NSString)
            }
            .help("拖动排序")
    }
}

struct SortModePopover: View {
    let selectedMode: TaskSortMode
    let onSelect: (TaskSortMode) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(TaskSortMode.allCases) { mode in
                Button {
                    onSelect(mode)
                } label: {
                    Text(mode.title)
                        .font(.body.weight(.bold))
                        .lineLimit(1)
                        .frame(width: 154, height: 42)
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: selectedMode == mode, height: 42, cornerRadius: 9))
                .help(mode.helpText)
            }
        }
        .padding(12)
        .background(SeqraTheme.sidebarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(SeqraTheme.controlStroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 8)
    }
}

struct SummaryBadge: View {
    var body: some View {
        VStack(spacing: 0) {
            Text("总")
            Text("结")
        }
        .font(.callout.weight(.bold))
        .foregroundStyle(.white)
        .frame(width: 36, height: 66)
        .background(PlannerGlass.accent, in: RoundedRectangle(cornerRadius: 6))
    }
}

struct SectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(SeqraTheme.secondaryText)
            .padding(.horizontal, 8)
    }
}

struct AddModulePopover: View {
    @Binding var name: String
    let onCancel: () -> Void
    let onAdd: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("新增模块名称", text: $name)
                .textFieldStyle(.plain)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(width: 204, height: 34)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
                .focused($isFocused)
                .onSubmit {
                    if canAdd {
                        onAdd()
                    }
                }

            Button {
                onAdd()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 30, height: 30)
                    .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: canAdd, cornerRadius: 7))
            .controlSize(.small)
            .disabled(!canAdd)
            .help("添加模块")
        }
        .padding(8)
        .background(SeqraTheme.sidebarBackground)
        .onExitCommand(perform: onCancel)
        .onAppear {
            isFocused = true
        }
    }

    private var canAdd: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct ModuleRenamePopover: View {
    @Binding var name: String
    let original: String
    let onSave: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("编辑模块")
                .font(.headline.weight(.bold))

            TextField("模块名称", text: $name)
                .textFieldStyle(.plain)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(width: 210, height: 36)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
                .focused($isFocused)
                .onSubmit(onSave)

            Text("已使用的任务会在确认后同步替换。")
                .font(.caption)
                .foregroundStyle(SeqraTheme.secondaryText)

            HStack {
                Spacer()
                Button("保存") {
                    onSave()
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true, height: 30))
                .controlSize(.small)
                .disabled(!canSave)
            }
        }
        .frame(width: 230)
        .padding(12)
        .background(SeqraTheme.sidebarBackground)
        .onAppear {
            isFocused = true
        }
    }

    private var canSave: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != original
    }
}

struct ModuleNameSheet: View {
    @Binding var name: String
    let original: String
    let onSave: () -> Void
    let onCancel: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("编辑模块")
                        .font(.headline.weight(.bold))
                    Text("已使用的任务会在确认后同步替换。")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                Spacer()
                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            }

            TextField("模块名称", text: $name)
                .textFieldStyle(.plain)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
                .focused($isFocused)
                .onSubmit(onSave)

            HStack {
                Spacer()
                Button("保存") {
                    onSave()
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true))
                .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(width: 320)
        .background(SeqraTheme.sidebarBackground)
        .onAppear {
            isFocused = true
        }
    }

    private var canSave: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != original
    }
}

struct ModuleReplacementSheet: View {
    let deletedModule: String
    @Binding var replacement: String
    let options: [String]
    let usageCount: Int
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("替换任务模块")
                        .font(.headline.weight(.bold))
                    Text("“\(deletedModule)”已被 \(usageCount) 个任务使用。")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)
                }
                Spacer()
                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            }

            SelectField(
                title: "同步改为",
                value: replacement,
                options: options.map { SelectOption(title: $0) }
            ) { option in
                replacement = option.title
            }

            HStack {
                Spacer()
                Button("继续") {
                    onConfirm()
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true))
                .disabled(replacement.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 320)
        .background(SeqraTheme.sidebarBackground)
    }
}

struct SidebarButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 7))
            .foregroundStyle(isActive ? .white : SeqraTheme.text)
            .flatGlassControl(isActive: isActive, isPressed: configuration.isPressed, cornerRadius: 7)
    }
}

struct SidebarSegmentedControl: View {
    @Binding var selection: PlannerViewMode
    let height: CGFloat

    var body: some View {
        let modes = PlannerViewMode.allCases
        let selectedIndex = modes.firstIndex(of: selection) ?? 0

        return ZStack(alignment: .leading) {
            SlidingSelectionBackground(
                count: modes.count,
                selectedIndex: selectedIndex,
                cornerRadius: 7,
                inset: flatGlassSelectionInset
            )

            SegmentDividers(count: modes.count, color: .white.opacity(0.42), height: height * 0.48)

            HStack(spacing: 0) {
            ForEach(Array(PlannerViewMode.allCases.enumerated()), id: \.element.id) { index, mode in
                Button {
                    withAnimation(plannerSelectionAnimation) {
                        selection = mode
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(selection == mode ? .white : SeqraTheme.text)
            }
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .flatGlassCapsule(cornerRadius: 8)
    }
}

struct SlidingSelectionBackground: View {
    let count: Int
    let selectedIndex: Int
    let cornerRadius: CGFloat
    let inset: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let segmentWidth = proxy.size.width / CGFloat(max(count, 1))

            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(PlannerGlass.accentMaterial)
                .frame(width: max(segmentWidth - inset * 2, 0), height: max(proxy.size.height - inset * 2, 0))
                .offset(x: CGFloat(selectedIndex) * segmentWidth + inset, y: inset)
                .animation(plannerSelectionAnimation, value: selectedIndex)
        }
    }
}

struct SegmentDividers: View {
    let count: Int
    let color: Color
    let height: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let segmentWidth = proxy.size.width / CGFloat(max(count, 1))

            ForEach(1..<max(count, 1), id: \.self) { index in
                Rectangle()
                    .fill(color)
                    .frame(width: 1, height: height)
                    .position(x: CGFloat(index) * segmentWidth, y: proxy.size.height / 2)
            }
        }
        .allowsHitTesting(false)
    }
}

struct SidebarIconButtonStyle: ButtonStyle {
    let isActive: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isActive ? .white : SeqraTheme.text)
            .contentShape(RoundedRectangle(cornerRadius: 7))
            .flatGlassControl(isActive: isActive, isPressed: configuration.isPressed, cornerRadius: 7)
            .opacity(isEnabled ? 1 : 0.48)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

struct SidebarUtilityButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(SeqraTheme.text)
            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
            .contentShape(RoundedRectangle(cornerRadius: 7))
            .flatGlassControl(isPressed: configuration.isPressed, cornerRadius: 7)
            .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1) : 0.46)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

struct DateSelectorButton: View {
    enum Presentation {
        case fieldPill
        case headerCompact
    }

    let title: String
    @Binding var date: Date
    var showsTitle = true
    var presentation: Presentation = .fieldPill
    @State private var isPresented = false
    @State private var visibleMonth = Date().startOfDay

    private let columns = Array(repeating: GridItem(.fixed(44), spacing: 8), count: 7)
    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        Button {
            dismissTextInputFocus()
            visibleMonth = monthStart(for: date)
            isPresented.toggle()
        } label: {
            buttonLabel
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            calendarPopover
        }
    }

    @ViewBuilder
    private var buttonLabel: some View {
        switch presentation {
        case .fieldPill:
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.system(size: showsTitle ? 24 : 16, weight: .semibold))
                if showsTitle {
                    VStack(alignment: .center, spacing: 2) {
                        Text(title)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SeqraTheme.secondaryText)
                        Text(DateFormatter.plannerShortDay.string(from: date))
                            .font(.title3.weight(.bold))
                    }
                    .multilineTextAlignment(.center)
                } else {
                    Text(DateFormatter.plannerShortDay.string(from: date))
                        .font(.callout.weight(.bold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .fieldPill(height: showsTitle ? 52 : .plannerFieldHeight)
        case .headerCompact:
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 15, weight: .semibold))
                Text(DateFormatter.plannerShortDay.string(from: date))
                    .font(.callout.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .foregroundStyle(PlannerGlass.accent)
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(height: 52)
            .contentShape(RoundedRectangle(cornerRadius: 9))
            .flatGlassCapsule(cornerRadius: 9)
        }
    }

    private var calendarPopover: some View {
        VStack(spacing: 14) {
            HStack {
                Button {
                    shiftMonth(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))

                Spacer()

                Text(monthTitle)
                    .font(.title3.weight(.bold))

                Spacer()

                Button {
                    shiftMonth(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(weekdays, id: \.self) { weekday in
                    Text(weekday)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SeqraTheme.secondaryText)
                        .frame(width: 44, height: 22)
                }

                ForEach(Array(calendarDays.enumerated()), id: \.offset) { _, item in
                    if let day = item {
                        Button {
                            date = day.startOfDay
                            isPresented = false
                        } label: {
                            Text("\(Calendar.planner.component(.day, from: day))")
                                .font(.callout.weight(.bold))
                                .foregroundStyle(dayTextColor(day))
                                .frame(width: 44, height: 40)
                                .background(dayBackgroundColor(day), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(dayStrokeColor(day)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear
                            .frame(width: 44, height: 40)
                    }
                }
            }

            HStack {
                Button("今天") {
                    let today = Date().startOfDay
                    date = today
                    visibleMonth = monthStart(for: today)
                    isPresented = false
                }
                .buttonStyle(FlatGlassTextButtonStyle())

                Spacer()

                Button("关闭") {
                    isPresented = false
                }
                .buttonStyle(FlatGlassTextButtonStyle())
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 430)
        .background(SeqraTheme.sidebarBackground)
    }

    private var calendarDays: [Date?] {
        let calendar = Calendar.planner
        let start = monthStart(for: visibleMonth)
        let weekday = calendar.component(.weekday, from: start)
        let leadingEmpty = (weekday + 5) % 7
        let dayRange = calendar.range(of: .day, in: .month, for: start) ?? 1..<31
        let days = dayRange.compactMap { day -> Date? in
            calendar.date(byAdding: .day, value: day - 1, to: start)
        }
        return Array(repeating: nil, count: leadingEmpty) + days
    }

    private var monthTitle: String {
        let calendar = Calendar.planner
        return "\(calendar.component(.year, from: visibleMonth)) 年 \(calendar.component(.month, from: visibleMonth)) 月"
    }

    private func shiftMonth(_ value: Int) {
        visibleMonth = Calendar.planner.date(byAdding: .month, value: value, to: visibleMonth) ?? visibleMonth
    }

    private func monthStart(for value: Date) -> Date {
        let components = Calendar.planner.dateComponents([.year, .month], from: value)
        return Calendar.planner.date(from: components) ?? value.startOfDay
    }

    private func dayBackgroundColor(_ value: Date) -> Color {
        if Calendar.planner.isDate(value, inSameDayAs: date) {
            return PlannerGlass.accent
        }
        if Calendar.planner.isDateInToday(value) {
            return SeqraTheme.summaryBackground
        }
        return SeqraTheme.controlFill
    }

    private func dayTextColor(_ value: Date) -> Color {
        Calendar.planner.isDate(value, inSameDayAs: date) ? .white : SeqraTheme.text
    }

    private func dayStrokeColor(_ value: Date) -> Color {
        Calendar.planner.isDateInToday(value) ? PlannerGlass.accent.opacity(0.28) : SeqraTheme.controlStroke
    }
}

struct TaskReorderDropDelegate: DropDelegate {
    let targetTask: PlannerTask
    let visibleTasks: [PlannerTask]
    @Binding var draggingTaskID: UUID?
    let store: PlannerStore

    func dropEntered(info: DropInfo) {
        guard let draggingTaskID, draggingTaskID != targetTask.id else { return }

        withAnimation(SeqraMotion.grid) {
            store.reorderTasks(
                visibleTasks: visibleTasks,
                dragging: draggingTaskID,
                target: targetTask.id
            )
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingTaskID = nil
        return true
    }
}
