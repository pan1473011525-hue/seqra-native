import AppKit
import SwiftUI

/// Seqra 2.0 Space 页（spec §2.5，核心复刻对象）。
///
/// - 无选中 Space：全部 Space 的大卡片网格总览 + "＋ 新建空间"。
/// - 选中 Space：面包屑 + ☆ + 画布/列表视图切换。
///   - 画布视图：顶部居中 Space 根卡，Bezier 曲线连接各分支列，
///     列 = 列头卡 + 任务小卡 + "+ 添加任务"，列尾 "+ 添加分支" 虚框列，
///     最右渲染 "未分配分支" 列（P0-8）。
///   - 列表视图：Space → 分支 → 任务 三层树 + 未分配分支区 + 暂不分类区。
/// 所有弹窗（编辑空间/重命名分支/新建分支/删除确认）均定义在本文件内。
struct SpacePage: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    // MARK: - 视图模式（记住选择，默认画布）

    private enum SpacePageViewMode: String, CaseIterable, Identifiable {
        case canvas = "画布视图"
        case list = "列表视图"

        var id: String { rawValue }
    }

    @SceneStorage("SpacePage.viewMode") private var viewModeRaw = SpacePageViewMode.canvas.rawValue
    @AppStorage("SpacePage.canvasShowsCompleted") private var canvasShowsCompleted = true

    private var viewMode: SpacePageViewMode {
        SpacePageViewMode(rawValue: viewModeRaw) ?? .canvas
    }

    private var viewModeBinding: Binding<SpacePageViewMode> {
        Binding(
            get: { viewMode },
            set: { viewModeRaw = $0.rawValue }
        )
    }

    // MARK: - 弹窗 / 编辑态

    @State private var isCreatingSpace = false
    @State private var editingSpace: ProjectRecord?
    @State private var deletingSpace: ProjectRecord?
    @State private var coloringModule: SpaceModuleRecord?
    @AppStorage(BranchColorPreferences.key) private var branchColors = "{}"
    @State private var renamingModule: SpaceModuleRecord?
    @State private var moduleNameDraft = ""
    @State private var deletingModule: SpaceModuleRecord?
    @State private var addingBranchSpaceID: UUID?
    @State private var branchNameDraft = ""
    /// 分支列 "+ 添加任务" 弹窗目标（v2-2：二选一 sheet，替代内联输入）。
    @State private var addTaskTarget: BranchAddTaskTarget?
    // Keep zoom across canvas/list navigation without observing camera changes in the data page.
    @State private var canvasCamera = SpaceCanvasScale()
    /// The actively highlighted canvas drop target. This is presentation-only;
    /// assignment is still validated by PlannerStore before it reaches SQLite.
    @State private var canvasDropTargetKey: String?

    // MARK: - Body

    var body: some View {
        Group {
            if let space = selectedSpace {
                detailView(space: space)
            } else {
                overviewView
            }
        }
        .background(SeqraTheme.appBackground)
        .onAppear {
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--seqra-space-list") {
                viewModeRaw = SpacePageViewMode.list.rawValue
            } else if arguments.contains("--seqra-space-canvas") {
                viewModeRaw = SpacePageViewMode.canvas.rawValue
            }
            #endif
        }
        .onChange(of: store.spaces) {
            // 选中的 Space 被删除（如从其他入口）时清理选中态。
            if let id = appState.selectedSpaceID,
               !store.spaces.contains(where: { $0.id == id && $0.deletedAt == nil }) {
                appState.selectSpace(nil)
            }
        }
        .sheet(isPresented: $isCreatingSpace) {
            SpaceCreateSheet(isPresented: $isCreatingSpace) { newSpaceID in
                appState.selectSpace(newSpaceID)
            }
            .environmentObject(store)
        }
        .sheet(item: $editingSpace) { space in
            SpaceEditSheet(space: space)
                .environmentObject(store)
        }
        .sheet(item: $addTaskTarget) { target in
            BranchAddTaskSheet(spaceID: target.spaceID, moduleID: target.moduleID)
                .environmentObject(store)
        }
        .alert(
            "删除空间",
            isPresented: Binding(
                get: { deletingSpace != nil },
                set: { if !$0 { deletingSpace = nil } }
            ),
            presenting: deletingSpace
        ) { space in
            Button("删除空间", role: .destructive) {
                store.deleteSpace(space.id)
                appState.selectSpace(nil)
                deletingSpace = nil
            }
            Button("取消", role: .cancel) { deletingSpace = nil }
        } message: { space in
            Text("删除后，「\(space.name)」及其分支将被移除，空间内任务将转为暂不分类。")
        }
        .alert(
            "重命名分支",
            isPresented: Binding(
                get: { renamingModule != nil },
                set: { if !$0 { renamingModule = nil } }
            )
        ) {
            TextField("分支名称", text: $moduleNameDraft)
            Button("取消", role: .cancel) { renamingModule = nil }
            Button("保存") {
                if let module = renamingModule {
                    store.renameSpaceModule(module.id, name: moduleNameDraft)
                }
                renamingModule = nil
            }
        }
        .alert(
            "删除分支",
            isPresented: Binding(
                get: { deletingModule != nil },
                set: { if !$0 { deletingModule = nil } }
            ),
            presenting: deletingModule
        ) { module in
            Button("删除分支", role: .destructive) {
                store.deleteSpaceModule(module.id)
                if appState.selectedSpaceModuleID == module.id {
                    appState.selectSpaceModule(nil)
                }
                deletingModule = nil
            }
            Button("取消", role: .cancel) { deletingModule = nil }
        } message: { module in
            Text("删除后，「\(module.name)」内任务将保留在空间中，并移入「未分配分支」。")
        }
        .sheet(
            isPresented: Binding(
                get: { addingBranchSpaceID != nil },
                set: { if !$0 { addingBranchSpaceID = nil } }
            )
        ) {
            if let spaceID = addingBranchSpaceID {
                BranchCreateSheet(
                    isPresented: Binding(
                        get: { addingBranchSpaceID != nil },
                        set: { if !$0 { addingBranchSpaceID = nil } }
                    ),
                    name: $branchNameDraft
                ) {
                    store.addSpaceModule(name: branchNameDraft, to: spaceID)
                }
            }
        }
    }

    // MARK: - 数据查询

    private var activeSpaces: [ProjectRecord] {
        store.spaces.filter { $0.deletedAt == nil }
    }

    private var selectedSpace: ProjectRecord? {
        guard let id = appState.selectedSpaceID else { return nil }
        return activeSpaces.first { $0.id == id }
    }

    private func modulesFor(_ space: ProjectRecord) -> [SpaceModuleRecord] {
        store.spaceModules
            .filter { $0.spaceID == space.id && $0.deletedAt == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    private func tasksFor(_ module: SpaceModuleRecord) -> [PlannerTask] {
        presentationSorted(store.executionTasks(inModule: module.id))
    }

    /// 归属 Space 但未选分支的任务（P0-8，"未分配分支"列/区）。
    private func unassignedTasks(for space: ProjectRecord) -> [PlannerTask] {
        presentationSorted(store.executionTasks(inSpace: space.id).filter { $0.spaceModuleID == nil })
    }

    /// Canvas order is intentionally semantic rather than manually sortable:
    /// all unfinished work remains visible first, with completed tasks grouped
    /// below it. Existing order keeps each group stable between refreshes.
    private func presentationSorted(_ tasks: [PlannerTask]) -> [PlannerTask] {
        tasks.filter { viewMode != .canvas || canvasShowsCompleted || $0.status != .done }.sorted { lhs, rhs in
            let lhsGroup = lhs.status == .done ? 1 : 0
            let rhsGroup = rhs.status == .done ? 1 : 0
            if lhsGroup != rhsGroup { return lhsGroup < rhsGroup }
            if lhs.order != rhs.order { return lhs.order < rhs.order }
            return lhs.createdAt < rhs.createdAt
        }
    }

    private func canvasDropKey(moduleID: UUID?) -> String {
        moduleID?.uuidString ?? "unassigned"
    }

    private func acceptCanvasDrop(_ values: [String], spaceID: UUID, moduleID: UUID?) -> Bool {
        guard let rawID = values.first, let taskID = UUID(uuidString: rawID) else { return false }
        store.moveTask(taskID, within: spaceID, toModuleID: moduleID)
        return true
    }

    private var unclassifiedTasks: [PlannerTask] {
        store.unclassifiedExecutionTasks()
            .sorted { $0.order < $1.order }
    }

    private func spaceColor(_ space: ProjectRecord, index: Int) -> Color {
        if let hex = space.color, let color = Color(hexString: hex) {
            return color
        }
        return SeqraTheme.branchHeaderColor(at: index)
    }

    private func spaceIndex(_ space: ProjectRecord) -> Int {
        activeSpaces.firstIndex(where: { $0.id == space.id }) ?? 0
    }

    // MARK: - 总览（无选中 Space）

    private var overviewView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
                HStack {
                    Text("空间")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    Spacer()
                    Button {
                        isCreatingSpace = true
                    } label: {
                        Text("＋ 新建空间")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }

                if activeSpaces.isEmpty {
                    VStack(spacing: SeqraTheme.spacing12) {
                        EmptyStateView(
                            icon: "square.grid.2x2",
                            text: "还没有任何空间",
                            detail: "创建第一个项目空间，用画布组织分支与任务。"
                        )
                        Button {
                            isCreatingSpace = true
                        } label: {
                            Text("＋ 新建空间")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 380), spacing: 24)],
                        spacing: 24
                    ) {
                        ForEach(Array(activeSpaces.enumerated()), id: \.element.id) { index, space in
                            overviewCard(space: space, index: index)
                        }
                    }
                }
                if !unclassifiedTasks.isEmpty { unclassifiedListSection.padding(.top, 28) }
            }
            // 与共享顶栏同为 20pt 水平边距，使“新建空间”与右上角“新建任务”右缘对齐。
            .padding(.horizontal, 32)
            .padding(.vertical, SeqraTheme.spacing24)
        }
        .seqraPlainScroll()
    }

    private func overviewCard(space: ProjectRecord, index: Int) -> some View {
        let stats = store.spaceStats(for: space)
        let progress = stats.total > 0 ? Double(stats.done) / Double(stats.total) : 0
        return Button { appState.selectSpace(space.id) } label: {
            VStack(alignment: .leading, spacing: 0) {
                LucideIcon(symbol: space.icon, size: 26).foregroundStyle(spaceColor(space, index: index))
                    .padding(.bottom, 28)
                Text(space.name).font(.system(size: 18, weight: .medium)).foregroundStyle(SeqraTheme.textPrimary).lineLimit(1)
                    .padding(.bottom, 16)
                Text(space.description?.isEmpty == false ? space.description! : "把相关的任务放在一起")
                    .font(.system(size: 13)).foregroundStyle(SeqraTheme.textSecondary).lineLimit(1)
                Spacer(minLength: 20)
                Text("\(stats.total) 项任务 · \(store.spaceModules.filter { $0.spaceID == space.id && $0.deletedAt == nil }.count) 个分支")
                    .font(.system(size: 12)).foregroundStyle(SeqraTheme.textTertiary).padding(.bottom, 24)
                ProgressBar(value: progress, tint: spaceColor(space, index: index), height: 3)
            }.padding(28).frame(maxWidth: .infinity).frame(height: 264).glassSurface()
        }.buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Menu {
                Button("编辑空间") { editingSpace = space }
                Button("删除空间", role: .destructive) { deletingSpace = space }
            } label: { LucideIcon(symbol: "ellipsis", size: 14).frame(width: 24, height: 24) }
            .menuStyle(.borderlessButton).fixedSize().padding(24)
            .accessibilityLabel("空间「\(space.name)」更多操作")
        }
    }

    // MARK: - 详情（选中 Space）

    private func detailView(space: ProjectRecord) -> some View {
        Group {
            if viewMode == .canvas {
                let snapshot = canvasMetrics(for: space)
                SpaceCanvasCamera(camera: canvasCamera, spaceID: space.id, metrics: snapshot.metrics,
                    layoutRevision: CanvasLayoutRevision(tasks: store.canvasTaskLayoutRevision, space: space,
                        modules: snapshot.modules, showsCompleted: canvasShowsCompleted, dropTarget: canvasDropTargetKey),
                    isInputEnabled: appState.selectedTask == nil,
                    header: { scale, center in detailHeader(space: space, scale: scale, onCenter: center) },
                    content: { scale in canvasView(space: space, snapshot: snapshot, scale: scale) })
            } else {
                VStack(spacing: 0) {
                    detailHeader(space: space)
                    listView(space: space)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
        }
    }

    private func detailHeader(space: ProjectRecord, scale: Binding<CGFloat> = .constant(1), onCenter: @escaping () -> Void = {}) -> some View {
        HStack(spacing: 8) {
            Button {
                appState.selectSpace(nil)
            } label: {
                Text("空间")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .buttonStyle(.plain)

            LucideIcon(symbol: "chevron.right", size: 10)
                .foregroundStyle(SeqraTheme.textTertiary)

            Text(space.name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
                .lineLimit(1)

            // 纯视觉（spec §2.5-4：☆ 不做功能）。
            LucideIcon(symbol: "star", size: 13)
                .foregroundStyle(SeqraTheme.textTertiary)

            Spacer()

            if viewMode == .canvas {
                Toggle("显示已完成", isOn: $canvasShowsCompleted)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.system(size: 11))
                    .fixedSize()
                    .help("仅切换画布中的已完成任务；空间统计保留全部任务")
                canvasZoomControls(scale: scale, onCenter: onCenter)
            }

            viewModeToggle
        }
        .padding(.horizontal, SeqraTheme.spacing24)
        .padding(.vertical, SeqraTheme.spacing12)
    }

    private func canvasZoomControls(scale: Binding<CGFloat>, onCenter: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Button {
                onCenter()
            } label: {
                LucideIcon(symbol: "viewfinder", size: 11)
            }
            .buttonStyle(.plain)
            .foregroundStyle(SeqraTheme.textSecondary)
            .help("回中画布（保持当前缩放）")
            .accessibilityLabel("回中画布")

            LucideIcon(symbol: "magnifyingglass", size: 10)
                .foregroundStyle(SeqraTheme.textTertiary)

            Slider(value: scale, in: 0.5...1.6)
                .tint(SeqraTheme.accent)
                .frame(width: 82)
                .accessibilityLabel("画布缩放")

            Button {
                scale.wrappedValue = 1
            } label: {
                Text("\(Int((scale.wrappedValue * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }
            .buttonStyle(.plain)
            .help("还原为 100%")
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(SeqraTheme.textSecondary)
        .padding(.horizontal, 4)
        .help("缩放范围 50%–160%；点击百分比可还原为 100%，触控板双指捏合也可缩放")
    }

    private var viewModeToggle: some View {
        CanvasSegmentedControl(
            Array(SpacePageViewMode.allCases),
            selection: viewModeBinding,
            title: \.rawValue
        )
    }

    // MARK: - 画布视图

    private func canvasView(space: ProjectRecord, snapshot: CanvasSnapshot, scale: CGFloat) -> some View {
        let columnWidth = 240 * scale
        let columnSpacing = 16 * scale
        let rootCardWidth = 300 * scale
        let connectorHeight = 48 * scale
        let contentSize = CGSize(width: snapshot.metrics.contentSize.width * scale, height: snapshot.metrics.contentSize.height * scale)
        let columnCount = snapshot.metrics.branchCount - 1
        let stackWidth = CGFloat(snapshot.metrics.branchCount) * columnWidth
            + CGFloat(max(0, snapshot.metrics.branchCount - 1)) * columnSpacing
        let stackOffset = (contentSize.width - stackWidth) / 2
        return VStack(alignment: .center, spacing: 0) {
            rootCard(space: space, stats: snapshot.stats, scale: scale)
                .frame(width: rootCardWidth)
                .padding(.top, SeqraTheme.spacing8 * scale)

            connectorCanvas(columnCount: columnCount, stackOffset: stackOffset, scale: scale)
                .frame(width: contentSize.width, height: connectorHeight)

            HStack(alignment: .top, spacing: columnSpacing) {
                ForEach(Array(snapshot.modules.enumerated()), id: \.element.id) { index, module in
                    branchColumn(space: space, module: module, index: index,
                        tasks: snapshot.tasksByModule[module.id] ?? [],
                        counts: snapshot.countsByModule[module.id] ?? (0, 0), scale: scale)
                }
                if !snapshot.unassigned.isEmpty {
                    unassignedColumn(space: space, tasks: snapshot.unassigned, counts: snapshot.unassignedCounts, scale: scale)
                }
                addBranchColumn(space: space, scale: scale)
            }
            .padding(.bottom, SeqraTheme.spacing24 * scale)
        }
        .frame(width: contentSize.width, height: contentSize.height, alignment: .top)
        .animation(.easeOut(duration: 0.22), value: store.canvasTaskLayoutRevision)
    }

    private func canvasMetrics(for space: ProjectRecord) -> CanvasSnapshot {
        let modules = modulesFor(space)
        let unassigned = unassignedTasks(for: space)
        let tasksByModule = Dictionary(uniqueKeysWithValues: modules.map { ($0.id, tasksFor($0)) })
        let countsByModule = Dictionary(uniqueKeysWithValues: modules.map { module in
            let all = store.executionTasks(inModule: module.id)
            return (module.id, (total: all.count, done: all.filter { $0.status == .done }.count))
        })
        let unassignedAll = store.executionTasks(inSpace: space.id).filter { $0.spaceModuleID == nil }
        let branchCount = modules.count + (unassigned.isEmpty ? 0 : 1) + 1
        let stackWidth = CGFloat(branchCount) * 240 + CGFloat(max(0, branchCount - 1)) * 16
        let largestColumn = max(tasksByModule.values.map(\.count).max() ?? 0, unassigned.count)
        return CanvasSnapshot(
            metrics: CanvasMetrics(branchCount: branchCount, contentSize: CGSize(
                width: max(stackWidth, 300), height: max(CGFloat(largestColumn) * 96 + 190, 360))),
            modules: modules, tasksByModule: tasksByModule, countsByModule: countsByModule,
            unassigned: unassigned,
            unassignedCounts: (unassignedAll.count, unassignedAll.filter { $0.status == .done }.count),
            stats: store.spaceStats(for: space)
        )
    }

    /// 连接曲线：根卡底中点 → 各分支列顶中点，垂直 cubic bezier（固定几何计算 x 坐标）。
    private func connectorCanvas(columnCount: Int, stackOffset: CGFloat, scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        let columnWidth = canvasValue(240)
        let columnSpacing = canvasValue(16)
        let connectorColor = Color(hexString: "D8DAE6") ?? Color.gray
        return Canvas { context, size in
            guard columnCount > 0 else { return }
            let startX = size.width / 2
            let midY = size.height / 2
            for index in 0..<columnCount {
                let endX = stackOffset
                    + CGFloat(index) * (columnWidth + columnSpacing)
                    + columnWidth / 2
                var path = Path()
                path.move(to: CGPoint(x: startX, y: 0))
                path.addCurve(
                    to: CGPoint(x: endX, y: size.height - 4),
                    control1: CGPoint(x: startX, y: midY),
                    control2: CGPoint(x: endX, y: midY)
                )
                context.stroke(path, with: .color(connectorColor), lineWidth: canvasValue(1.5))
                // 列顶 6px 小圆点，同色。
                let dotSize = canvasValue(6)
                let dotRect = CGRect(x: endX - dotSize / 2, y: size.height - canvasValue(7), width: dotSize, height: dotSize)
                context.fill(Path(ellipseIn: dotRect), with: .color(connectorColor))
            }
        }
    }

    // MARK: - 根卡

    private func rootCard(space: ProjectRecord, stats: (total: Int, active: Int, done: Int), scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        let pending = max(0, stats.total - stats.active - stats.done)
        let progress = stats.total > 0 ? Double(stats.done) / Double(stats.total) : 0
        let color = spaceColor(space, index: spaceIndex(space))
        return ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: canvasValue(SeqraTheme.spacing8)) {
                HStack(spacing: canvasValue(10)) {
                    spaceIconBlock(space: space, index: spaceIndex(space), size: canvasValue(36))
                    VStack(alignment: .leading, spacing: canvasValue(3)) {
                        Text(space.name)
                            .font(.system(size: canvasValue(14), weight: .semibold))
                            .foregroundStyle(SeqraTheme.textPrimary)
                            .lineLimit(1)
                        CanvasTagChip("项目空间", background: SeqraTheme.accentSoft, textColor: SeqraTheme.accentDeep)
                    }
                    Spacer(minLength: canvasValue(4))
                    // 给右上角 "..." 菜单让位。
                    Color.clear.frame(width: canvasValue(24), height: canvasValue(24))
                }

                if let description = space.description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: canvasValue(11)))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .lineLimit(1)
                }

                VStack(alignment: .leading, spacing: canvasValue(4)) {
                    CanvasProgressBar(value: progress)
                    Text("整体进度 \(Int(progress * 100))%")
                        .font(.system(size: canvasValue(11)))
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .monospacedDigit()
                }

                Text("🕐 \(stats.active) 进行中 · ✅ \(stats.done) 已完成 · ⏳ \(pending) 待处理")
                    .font(.system(size: canvasValue(11)))
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .padding(canvasValue(14))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius)
                    .strokeBorder(color.opacity(0.30), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
            .onTapGesture {
                // 点击根卡空白：选中该 Space 并清除任务选中 → Context Panel 显示空间详情。
                appState.selectSpace(space.id)
                appState.clearTaskSelection()
            }

            Menu {
                Button("重命名空间") { editingSpace = space }
                Divider()
                Button("删除空间", role: .destructive) { deletingSpace = space }
            } label: {
                LucideIcon(symbol: "ellipsis", size: canvasValue(12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .frame(width: canvasValue(24), height: canvasValue(24))
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(canvasValue(10))
            .accessibilityLabel("空间「\(space.name)」更多操作")
        }
    }

    private func branchColor(_ module: SpaceModuleRecord, index: Int) -> Color {
        (BranchColorPreferences.selection(for: module.id, in: branchColors)
            ?? BranchColorPreset.allCases[index % BranchColorPreset.allCases.count]).color
    }

    private func branchColorPresented(_ module: SpaceModuleRecord) -> Binding<Bool> {
        Binding(get: { coloringModule?.id == module.id }, set: { if !$0 && coloringModule?.id == module.id { coloringModule = nil } })
    }

    private func branchColorPicker(_ module: SpaceModuleRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("分支颜色").font(.system(size: 15, weight: .semibold))
            Text(module.name).font(.system(size: 12)).foregroundStyle(SeqraTheme.textSecondary).lineLimit(1)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(BranchColorPreset.allCases) { preset in
                    let selected = BranchColorPreferences.selection(for: module.id, in: branchColors) == preset
                    Button {
                        branchColors = BranchColorPreferences.setting(preset, for: module.id, in: branchColors)
                    } label: {
                        VStack(spacing: 6) {
                            Circle().fill(preset.color.opacity(0.16))
                                .overlay(Circle().strokeBorder(preset.color.opacity(selected ? 1 : 0.4), lineWidth: selected ? 2 : 1))
                                .overlay {
                                    if selected { LucideIcon(symbol: "checkmark", size: 14).foregroundStyle(preset.color) }
                                }.frame(width: 32, height: 32)
                            Text(preset.title).font(.system(size: 12)).foregroundStyle(SeqraTheme.textPrimary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(preset.title)
                        .accessibilityValue(selected ? "已选择" : "未选择")
                }
            }
            Divider()
            Button("恢复自动配色") {
                branchColors = BranchColorPreferences.setting(nil, for: module.id, in: branchColors)
            }.buttonStyle(QuietActionButtonStyle())
        }.padding(20).frame(width: 288)
            .foregroundStyle(SeqraTheme.textPrimary).background(SeqraTheme.cardBackground)
            .environment(\.colorScheme, SeqraTheme.isDarkTheme ? .dark : .light)
    }

    // MARK: - 分支列

    private func branchColumn(space: ProjectRecord, module: SpaceModuleRecord, index: Int, tasks: [PlannerTask], counts: (total: Int, done: Int), scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        let columnWidth = canvasValue(240)
        let color = branchColor(module, index: index)
        let isDropTarget = canvasDropTargetKey == canvasDropKey(moduleID: module.id)
        return VStack(alignment: .leading, spacing: canvasValue(SeqraTheme.spacing8)) {
            columnHeaderCard(
                color: color,
                indexText: String(format: "%02d", index + 1),
                name: module.name,
                progressText: "\(counts.done)/\(counts.total) 完成", scale: scale
            ) {
                Button("分支颜色…") {
                    DispatchQueue.main.async { coloringModule = module }
                }
                Button("重命名分支") {
                    moduleNameDraft = module.name
                    renamingModule = module
                }
                Divider()
                Button("删除分支", role: .destructive) { deletingModule = module }
            }
            .popover(isPresented: branchColorPresented(module), arrowEdge: .trailing) { branchColorPicker(module) }

            ForEach(tasks) { task in
                SpaceCanvasDeferredCard(id: task.id, measurementKey: CanvasCardMeasurementKey(task: task, scale: scale),
                    isSelected: appState.selectedTask?.id == task.id) {
                    taskCard(task, scale: scale)
                }
            }

            addTaskRow(spaceID: space.id, moduleID: module.id, scale: scale)
        }
        .padding(canvasValue(SeqraTheme.spacing8))
        .frame(width: columnWidth, alignment: .top)
        .background(isDropTarget ? color.opacity(0.12) : SeqraTheme.controlFill.opacity(0.32), in: RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius)
                .strokeBorder(isDropTarget ? color.opacity(0.72) : .clear, lineWidth: isDropTarget ? 1.5 : 0)
        }
        .scaleEffect(isDropTarget ? 1.01 : 1)
        .animation(.easeOut(duration: 0.18), value: isDropTarget)
        .dropDestination(for: String.self, action: { values, _ in
            acceptCanvasDrop(values, spaceID: space.id, moduleID: module.id)
        }, isTargeted: { isTargeted in
            withAnimation(.easeOut(duration: 0.16)) {
                canvasDropTargetKey = isTargeted ? canvasDropKey(moduleID: module.id) : nil
            }
        })
    }

    /// "未分配分支" 列：spaceID 匹配但 spaceModuleID == nil 的任务（灰色系）。
    private func unassignedColumn(space: ProjectRecord, tasks: [PlannerTask], counts: (total: Int, done: Int), scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        let columnWidth = canvasValue(240)
        let color = SeqraTheme.textSecondary
        let isDropTarget = canvasDropTargetKey == canvasDropKey(moduleID: nil)
        return VStack(alignment: .leading, spacing: canvasValue(SeqraTheme.spacing8)) {
            columnHeaderCard(
                color: color,
                indexText: "未",
                name: "未分配分支",
                progressText: "\(counts.done)/\(counts.total) 完成", scale: scale
            ) {
                EmptyView()
            }

            ForEach(tasks) { task in
                SpaceCanvasDeferredCard(id: task.id, measurementKey: CanvasCardMeasurementKey(task: task, scale: scale),
                    isSelected: appState.selectedTask?.id == task.id) {
                    taskCard(task, scale: scale)
                }
            }

            addTaskRow(spaceID: space.id, moduleID: nil, scale: scale)
        }
        .padding(canvasValue(SeqraTheme.spacing8))
        .frame(width: columnWidth, alignment: .top)
        .background(isDropTarget ? color.opacity(0.12) : SeqraTheme.controlFill.opacity(0.32), in: RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius)
                .strokeBorder(isDropTarget ? color.opacity(0.72) : .clear, lineWidth: isDropTarget ? 1.5 : 0)
        }
        .scaleEffect(isDropTarget ? 1.01 : 1)
        .animation(.easeOut(duration: 0.18), value: isDropTarget)
        .dropDestination(for: String.self, action: { values, _ in
            acceptCanvasDrop(values, spaceID: space.id, moduleID: nil)
        }, isTargeted: { isTargeted in
            withAnimation(.easeOut(duration: 0.16)) {
                canvasDropTargetKey = isTargeted ? canvasDropKey(moduleID: nil) : nil
            }
        })
    }

    /// 项目卡：对应分支色的低饱和磨砂材质，和白底任务卡形成稳定层级。
    private func columnHeaderCard<MenuContent: View>(
        color: Color,
        indexText: String,
        name: String,
        progressText: String,
        scale: CGFloat,
        @ViewBuilder menuContent: () -> MenuContent
    ) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        return VStack(alignment: .leading, spacing: canvasValue(4)) {
            HStack(spacing: canvasValue(6)) {
                Text(indexText)
                    .font(.system(size: canvasValue(12), weight: .bold))
                    .foregroundStyle(color)
                Text(name)
                    .font(.system(size: canvasValue(13), weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: canvasValue(4))
                if MenuContent.self != EmptyView.self {
                    Menu {
                        menuContent()
                    } label: {
                        LucideIcon(symbol: "ellipsis", size: canvasValue(11))
                            .foregroundStyle(SeqraTheme.textSecondary)
                            .frame(width: canvasValue(20), height: canvasValue(20))
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("分支「\(name)」更多操作")
                }
            }
            Text(progressText)
                .font(.system(size: canvasValue(10)))
                .foregroundStyle(SeqraTheme.textTertiary)
                .monospacedDigit()
        }
        .padding(.horizontal, canvasValue(12))
        .padding(.vertical, canvasValue(10))
        .background(color.opacity(SeqraTheme.isDarkTheme ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius)
                .strokeBorder(color.opacity(0.32), lineWidth: 1)
        )
    }

    private func columnHeaderCard(
        color: Color,
        indexText: String,
        name: String,
        progressText: String,
        scale: CGFloat
    ) -> some View {
        columnHeaderCard(color: color, indexText: indexText, name: name, progressText: progressText, scale: scale) {
            EmptyView()
        }
    }

    /// "+ 添加分支" 虚框列。
    private func addBranchColumn(space: ProjectRecord, scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        let columnWidth = canvasValue(240)
        return Button {
            branchNameDraft = ""
            addingBranchSpaceID = space.id
        } label: {
            VStack(spacing: canvasValue(6)) {
                LucideIcon(symbol: "plus", size: canvasValue(14))
                Text("添加分支")
                    .font(.system(size: canvasValue(12), weight: .medium))
            }
            .foregroundStyle(SeqraTheme.textTertiary)
            // 维持原有虚线样式，仅把分支入口的可感知尺寸扩至更稳定的点击区域。
            .frame(width: columnWidth, height: canvasValue(132))
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.canvasCardRadius)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(SeqraTheme.textTertiary)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 任务小卡（画布）

    private func taskCard(_ task: PlannerTask, scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        let isDone = task.status == .done
        let isSelected = appState.selectedTask?.id == task.id
        return Button {
            withAnimation(SeqraMotion.detail) {
                appState.selectTask(task)
            }
        } label: {
            VStack(alignment: .leading, spacing: canvasValue(6)) {
                HStack(alignment: .top, spacing: canvasValue(6)) {
                    Text(task.title)
                        .font(.system(size: canvasValue(12), weight: .medium))
                        .foregroundStyle(isDone ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                        .strikethrough(isDone)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: canvasValue(4))
                    CanvasTagChip(
                        task.priority.rawValue,
                        background: SeqraTheme.priorityColor(task.priority).opacity(0.14),
                        textColor: SeqraTheme.priorityColor(task.priority)
                    )
                }
                HStack {
                    Text(task.status.rawValue)
                        .font(.system(size: canvasValue(10)))
                        .foregroundStyle(SeqraTheme.statusColor(task.status))
                    Spacer()
                    Text(taskDateText(task))
                        .font(.system(size: canvasValue(10)))
                        .foregroundStyle(SeqraTheme.textTertiary)
                        .monospacedDigit()
                }
            }
            .padding(canvasValue(10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? SeqraTheme.accentSoft.opacity(0.5) : SeqraTheme.cardBackground,
                in: RoundedRectangle(cornerRadius: canvasValue(10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: canvasValue(10))
                    .strokeBorder(isSelected ? SeqraTheme.accent.opacity(0.4) : SeqraTheme.cardBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(SeqraTheme.isDarkTheme ? 0.14 : 0.045), radius: 5, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: canvasValue(10)))
            .animation(SeqraMotion.selection, value: isSelected)
            .animation(SeqraMotion.completion, value: task.status)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.992, pressedOpacity: 0.96))
        .draggable(task.id.uuidString)
        .contextMenu { taskContextMenu(task) }
    }

    // MARK: - 列底 "+ 添加任务"（v2-2：点击弹出二选一 sheet）

    private func addTaskRow(spaceID: UUID, moduleID: UUID?, scale: CGFloat) -> some View {
        let canvasValue: (CGFloat) -> CGFloat = { $0 * scale }
        return Button {
            addTaskTarget = BranchAddTaskTarget(spaceID: spaceID, moduleID: moduleID)
        } label: {
            Text("＋ 添加任务")
                .font(.system(size: canvasValue(11)))
                .foregroundStyle(SeqraTheme.textTertiary)
                .frame(maxWidth: .infinity)
                // 任务入口从 30pt 提升到 36pt，缩放后仍保持容易命中的点击区域。
                .frame(height: max(canvasValue(36), 28))
                .overlay(
                    RoundedRectangle(cornerRadius: SeqraTheme.canvasControlRadius)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(SeqraTheme.textTertiary.opacity(0.8))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 任务通用（右键菜单 / 状态切换 / 日期文案）

    @ViewBuilder
    private func taskContextMenu(_ task: PlannerTask) -> some View {
        Button(store.isFocus(task.id) ? "取消今日重点" : "设为今日重点") {
            withAnimation(SeqraMotion.completion) {
                appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
            }
        }
        Divider()
        Button("移到回收站", role: .destructive) {
            withAnimation(SeqraMotion.listChange) {
                store.moveToTrash(task)
                if appState.selectedTask?.id == task.id {
                    appState.clearTaskSelection()
                }
            }
        }
    }

    private func toggleTaskDone(_ task: PlannerTask) {
        var updated = task
        updated.status = task.status == .done ? .todo : .done
        withAnimation(SeqraMotion.completion) {
            store.updateTask(updated, actionName: task.status == .done ? "标记任务为未完成" : "完成任务")
            if appState.selectedTask?.id == task.id {
                appState.selectTask(updated)
            }
        }
    }

    private func taskDateText(_ task: PlannerTask) -> String {
        let calendar = Calendar.planner
        if task.end.startOfDay == Date().startOfDay {
            return "今天"
        }
        return "\(calendar.component(.month, from: task.end))月\(calendar.component(.day, from: task.end))日"
    }

    // MARK: - 共享小件

    private func spaceIconBlock(space: ProjectRecord, index: Int, size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(spaceColor(space, index: index))
            .frame(width: size, height: size)
            .overlay {
                LucideIcon(symbol: space.icon, size: size * 0.44)
                    .foregroundStyle(.white)
            }
    }

    // MARK: - 列表视图

    private func listView(space: ProjectRecord) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
                LazyVStack(alignment: .leading, spacing: SeqraTheme.spacing12) {
                    spaceListHeaderRow(space: space)

                    let modules = modulesFor(space)
                    ForEach(Array(modules.enumerated()), id: \.element.id) { index, module in
                        branchListSection(module: module, index: index)
                    }
                    if modules.isEmpty {
                        Text("还没有分支，可以从右上角菜单新建分支。")
                            .font(.system(size: 11))
                            .foregroundStyle(SeqraTheme.textTertiary)
                            .padding(.leading, 30)
                    }

                    let unassigned = unassignedTasks(for: space)
                    if !unassigned.isEmpty {
                        unassignedListSection(tasks: unassigned)
                    }
                }

                unclassifiedListSection
            }
            .padding(SeqraTheme.spacing24)
        }
        .seqraPlainScroll()
    }

    private func spaceListHeaderRow(space: ProjectRecord) -> some View {
        HStack(spacing: 10) {
            spaceIconBlock(space: space, index: spaceIndex(space), size: 28)
            Text(space.name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
                .lineLimit(1)
            TagChip("项目空间", background: SeqraTheme.accentSoft, textColor: SeqraTheme.accentDeep)
            Spacer()
            let stats = store.spaceStats(for: space)
            Text("\(stats.done)/\(stats.total) 完成")
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)
                .monospacedDigit()
            Menu {
                Button("重命名空间") { editingSpace = space }
                Button("新建分支") {
                    branchNameDraft = ""
                    addingBranchSpaceID = space.id
                }
                Divider()
                Button("删除空间", role: .destructive) { deletingSpace = space }
            } label: {
                LucideIcon(symbol: "ellipsis", size: 12)
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("空间「\(space.name)」更多操作")
        }
    }

    private func branchListSection(module: SpaceModuleRecord, index: Int) -> some View {
        let color = branchColor(module, index: index)
        let tasks = tasksFor(module)
        let done = tasks.filter { $0.status == .done }.count
        return LazyVStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(module.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)
                Text("\(done)/\(tasks.count) 完成")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .monospacedDigit()
                Spacer()
                Menu {
                    Button("分支颜色…") {
                        DispatchQueue.main.async { coloringModule = module }
                    }
                    Button("重命名分支") {
                        moduleNameDraft = module.name
                        renamingModule = module
                    }
                    Divider()
                    Button("删除分支", role: .destructive) { deletingModule = module }
                } label: {
                    LucideIcon(symbol: "ellipsis", size: 11)
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .popover(isPresented: branchColorPresented(module), arrowEdge: .trailing) { branchColorPicker(module) }
                .accessibilityLabel("分支「\(module.name)」更多操作")
            }
            .padding(.leading, 12)

            if tasks.isEmpty {
                Text("暂无任务")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .padding(.leading, 30)
            } else {
                ForEach(tasks) { task in
                    listTaskRow(task)
                        .padding(.leading, 24)
                }
            }
        }
    }

    /// 未分配分支区（列表视图）。
    private func unassignedListSection(tasks: [PlannerTask]) -> some View {
        LazyVStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(SeqraTheme.textTertiary)
                    .frame(width: 8, height: 8)
                Text("未分配分支")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textSecondary)
                Text("\(tasks.count) 个任务")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .monospacedDigit()
                Spacer()
            }
            .padding(.leading, 12)

            ForEach(tasks) { task in
                listTaskRow(task)
                    .padding(.leading, 24)
            }
        }
    }

    /// 暂不分类区（spaceID == nil 的任务）。
    private var unclassifiedListSection: some View {
        Group {
            if !unclassifiedTasks.isEmpty {
                LazyVStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
                    Text("暂不分类")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textSecondary)
                    ForEach(unclassifiedTasks) { task in
                        listTaskRow(task)
                    }
                }
            }
        }
    }

    private func listTaskRow(_ task: PlannerTask) -> some View {
        TaskRow(
            task: task,
            dateText: taskDateText(task),
            isSelected: appState.selectedTask?.id == task.id,
            onToggle: { toggleTaskDone(task) },
            onSelect: {
                withAnimation(SeqraMotion.detail) {
                    appState.selectTask(task)
                }
            },
            contextMenu: { taskContextMenu(task) }
        )
    }
}

// MARK: - 新建分支弹窗

/// 与空间弹窗共用表单层级和按钮语义，替代系统 alert，保持空间页内操作的一致性。
struct BranchCreateSheet: View {
    @Binding var isPresented: Bool
    @Binding var name: String
    let onCreate: () -> Void

    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("新建分支")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                SeqraSheetField("名称") {
                    TextField("输入分支名称", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($isNameFocused)
                        .seqraInputChrome()
                }

                Text("分支用于归类当前空间内的任务。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .padding(20)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            HStack(spacing: 8) {
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                Button("创建") {
                    onCreate()
                    isPresented = false
                }
                .buttonStyle(PrimaryButtonStyle(height: 34))
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(width: 460)
        .background(SeqraTheme.panelBackground)
        .onAppear {
            isNameFocused = true
        }
    }
}

// MARK: - 编辑空间弹窗（名称 / 描述 / 颜色）

/// 根卡 "..." → 重命名空间弹窗。色板与 SpaceCreateSheet 预设一致。
struct SpaceEditSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    let space: ProjectRecord

    @State private var name: String
    @State private var spaceDescription: String
    @State private var selectedColorHex: String?
    @State private var selectedIcon: String

    init(space: ProjectRecord) {
        self.space = space
        _name = State(initialValue: space.name)
        _spaceDescription = State(initialValue: space.description ?? "")
        _selectedColorHex = State(initialValue: space.color ?? SpaceCreateSheet.presetColorHexes.first)
        _selectedIcon = State(initialValue: space.icon)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("编辑空间")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                SeqraSheetField("名称") {
                    TextField("空间名称", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .seqraInputChrome()
                }

                SeqraSheetField("描述") {
                    TextField("一句话描述这个空间（可留空）", text: $spaceDescription)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .seqraInputChrome()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("颜色")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textSecondary)
                    HStack(spacing: 10) {
                        ForEach(SpaceCreateSheet.presetColorHexes, id: \.self) { hex in
                            let color = Color(hexString: hex) ?? SeqraTheme.accent
                            let isSelected = selectedColorHex == hex
                            Button {
                                selectedColorHex = hex
                            } label: {
                                Circle()
                                    .fill(color)
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        if isSelected {
                                            LucideIcon(symbol: "checkmark", size: 11)
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .overlay(
                                        Circle()
                                            .strokeBorder(SeqraTheme.accent, lineWidth: 2)
                                            .frame(width: 34, height: 34)
                                            .opacity(isSelected ? 1 : 0)
                                    )
                                    .frame(width: 34, height: 34)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(PressableButtonStyle(pressedScale: 0.92, pressedOpacity: 0.88))
                            .accessibilityLabel(SpaceCreateSheet.colorAccessibilityLabel(hex))
                            .accessibilityValue(isSelected ? "已选择" : "未选择")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }

                SpaceIconPicker(selection: $selectedIcon)
            }
            .padding(20)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer：取消 次按钮 + 保存 主按钮（同高 34，与框体同高，v4 统一）
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                Button("保存") { save() }
                    .buttonStyle(PrimaryButtonStyle(height: 34))
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(width: 380)
        .background(SeqraTheme.panelBackground)
    }

    private func save() {
        let trimmedDescription = spaceDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateSpaceProfile(
            space.id,
            name: name,
            description: trimmedDescription.isEmpty ? nil : trimmedDescription,
            color: selectedColorHex,
            icon: selectedIcon
        )
        dismiss()
    }
}

// MARK: - 分支加任务弹窗（v2-2：选择未分类任务 / 新建任务 二选一）

/// "+ 添加任务" 弹窗目标：目标 Space + 分支（nil = 未分配分支列）。
struct BranchAddTaskTarget: Identifiable {
    let spaceID: UUID
    let moduleID: UUID?

    var id: String { "\(spaceID.uuidString)-\(moduleID?.uuidString ?? "unassigned")" }
}

/// 分支列 "+ 添加任务" 弹窗（spec v2-2 / v2-13）。
/// 「选择未分类任务」：多选 spaceID == nil 的未删除执行任务后挂入该分支；
/// 「新建任务」：标题 + 可选备注，创建时直接写入 spaceID / spaceModuleID，开始日期默认今天。
struct BranchAddTaskSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    let spaceID: UUID
    let moduleID: UUID?

    @State private var mode = 0
    @State private var selectedIDs: Set<UUID> = []
    @State private var newTitle = ""
    @State private var newNote = ""
    @FocusState private var newTitleFocused: Bool

    /// 未分类执行任务（spaceID == nil、未删除、非子任务）。
    private var unclassifiedTasks: [PlannerTask] {
        store.executionTasks()
            .filter { !$0.isDeleted && $0.spaceID == nil }
            .sorted { $0.order < $1.order }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("添加任务")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            // 添加方式：accentSoft 胶囊切换（v4 替代系统 segmented，与按钮同一套几何语言）
            HStack(spacing: 8) {
                modeCapsule(title: "选择未分类任务", tag: 0)
                modeCapsule(title: "新建任务", tag: 1)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            if mode == 0 {
                pickExistingContent
            } else {
                createNewContent
            }

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer：与内容区间距 16，不贴边（v2-13）；按钮同高 34 与框体同高（v4）
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                if mode == 0 {
                    Button("添加 \(selectedIDs.count) 项到分支") { attachSelected() }
                        .buttonStyle(PrimaryButtonStyle(height: 34))
                        .disabled(selectedIDs.isEmpty)
                } else {
                    Button("创建并添加") { createAndAttach() }
                        .buttonStyle(PrimaryButtonStyle(height: 34))
                        .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .keyboardShortcut(.return, modifiers: [.command])
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(width: 520, height: 480)
        .background(SeqraTheme.panelBackground)
        .onChange(of: mode) { _, newMode in
            if newMode == 1 { newTitleFocused = true }
        }
    }

    /// 模式切换胶囊：选中 = accentSoft 底 + accent 文字，未选中 = fieldStroke 描边 + textSecondary。
    private func modeCapsule(title: String, tag: Int) -> some View {
        let isActive = mode == tag
        return Button {
            withAnimation(SeqraMotion.selection) {
                mode = tag
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? SeqraTheme.accent : SeqraTheme.textSecondary)
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background(
                    isActive ? SeqraTheme.accentSoft : Color.clear,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(isActive ? SeqraTheme.accent.opacity(0.35) : SeqraTheme.fieldStroke, lineWidth: 1)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.97, pressedOpacity: 0.90))
    }

    // MARK: - 选择未分类任务

    private var pickExistingContent: some View {
        ScrollView {
            if unclassifiedTasks.isEmpty {
                VStack(spacing: 8) {
                    LucideIcon(symbol: "tray", size: 22)
                        .foregroundStyle(SeqraTheme.textTertiary)
                    Text("没有可关联的未分类任务")
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
            } else {
                VStack(spacing: 4) {
                    ForEach(unclassifiedTasks) { task in
                        pickRow(task)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
        .seqraPlainScroll()
    }

    private func pickRow(_ task: PlannerTask) -> some View {
        let isSelected = selectedIDs.contains(task.id)
        return Button {
            withAnimation(SeqraMotion.selection) {
                if isSelected {
                    selectedIDs.remove(task.id)
                } else {
                    selectedIDs.insert(task.id)
                }
            }
        } label: {
            HStack(spacing: 10) {
                LucideIcon(symbol: isSelected ? "checkmark.circle.fill" : "circle", size: 15)
                    .foregroundStyle(isSelected ? SeqraTheme.accent : SeqraTheme.textTertiary)
                Text(task.title)
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Circle()
                    .fill(SeqraTheme.priorityColor(task.priority))
                    .frame(width: 6, height: 6)
                Text(task.priority.rawValue)
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                isSelected ? SeqraTheme.accentSoft.opacity(0.6) : Color.clear,
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .stroke(isSelected ? SeqraTheme.accent.opacity(0.35) : SeqraTheme.fieldStroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .animation(SeqraMotion.selection, value: isSelected)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.995, pressedOpacity: 0.96))
    }

    // MARK: - 新建任务

    private var createNewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                SeqraSheetField("标题") {
                    TextField("输入任务标题", text: $newTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($newTitleFocused)
                        .seqraInputChrome()
                }

                SeqraSheetField("备注（可选）") {
                    TextField("一句话备注", text: $newNote)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .seqraInputChrome()
                }

                Text("任务将挂到当前分支，开始日期默认为今天。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .padding(20)
        }
        .seqraPlainScroll()
        .onAppear { newTitleFocused = true }
    }

    // MARK: - Actions

    /// 把选中的未分类任务挂到该 Space + 分支。
    private func attachSelected() {
        let tasks = unclassifiedTasks.filter { selectedIDs.contains($0.id) }
        for task in tasks {
            var updated = task
            updated.spaceID = spaceID
            updated.spaceModuleID = moduleID
            guard store.updateTask(updated) else { return }
        }
        dismiss()
    }

    /// 新建任务并直接挂到该 Space + 分支（开始日期默认今天）。
    private func createAndAttach() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let order = (store.tasks.map(\.order).max() ?? 0) + 10
        let task = PlannerTask(
            id: UUID(),
            title: title,
            owner: AppSettings.defaultTaskOwner,
            start: Date().startOfDay,
            end: Date().startOfDay,
            order: order,
            priority: .medium,
            status: .todo,
            noteColor: .paper,
            note: newNote.trimmingCharacters(in: .whitespacesAndNewlines),
            deletedAt: nil,
            spaceID: spaceID,
            spaceModuleID: moduleID
        )
        if store.addTask(task) { dismiss() }
    }
}

// MARK: - PlannerStore 扩展（Space 页专用）

extension PlannerStore {
    /// 更新 Space 的名称 / 描述 / 颜色 / 图标。
    /// 先写入内存记录，再复用 `renameSpace` 的全量记录持久化通道落库。
    func updateSpaceProfile(_ id: UUID, name: String, description: String?, color: String?, icon: String) {
        guard let index = spaces.firstIndex(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        spaces[index].description = description
        spaces[index].color = color
        spaces[index].icon = icon
        spaces[index].updatedAt = Date()
        renameSpace(id, name: name)
    }
}

// MARK: - 画布全览 / 输入

private struct CanvasMetrics {
    let branchCount: Int
    let contentSize: CGSize
}

private struct CanvasViewportState: Equatable {
    var origin: CGPoint = .zero
    var documentSize: CGSize = .zero
    var viewportSize: CGSize = .zero
    var documentIsFlipped = true
}

/// Data is prepared by SpacePage only when its inputs change; camera state never owns it.
@MainActor
private struct CanvasSnapshot {
    let metrics: CanvasMetrics
    let modules: [SpaceModuleRecord]
    let tasksByModule: [UUID: [PlannerTask]]
    let countsByModule: [UUID: (total: Int, done: Int)]
    let unassigned: [PlannerTask]
    let unassignedCounts: (total: Int, done: Int)
    let stats: (total: Int, active: Int, done: Int)
}

@MainActor
private final class SpaceCanvasScale: ObservableObject {
    @Published var scale: CGFloat = 1
}

/// Scale still relays out text at native resolution. Panning only moves the stored content view.
@MainActor
private struct SpaceCanvasCamera<Header: View, Content: View>: View {
    @ObservedObject var camera: SpaceCanvasScale
    let spaceID: UUID
    let metrics: CanvasMetrics
    let layoutRevision: CanvasLayoutRevision
    let isInputEnabled: Bool
    @ViewBuilder let header: (Binding<CGFloat>, @escaping () -> Void) -> Header
    @ViewBuilder let content: (CGFloat) -> Content
    @State private var centerRequest = 0

    var body: some View {
        VStack(spacing: 0) {
            header($camera.scale, { centerRequest += 1 })
            SpaceCanvasViewport(spaceID: spaceID, metrics: metrics, layoutRevision: layoutRevision, isInputEnabled: isInputEnabled,
                scale: $camera.scale, centerRequest: centerRequest, content: content(camera.scale))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear {
            #if DEBUG
            if let argument = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--seqra-space-zoom=") }),
               let percent = Double(argument.replacingOccurrences(of: "--seqra-space-zoom=", with: "")) {
                camera.scale = min(1.6, max(0.5, percent / 100))
            }
            #endif
        }
    }
}

@MainActor
private struct SpaceCanvasViewport<Content: View>: View {
    let spaceID: UUID
    let metrics: CanvasMetrics
    let layoutRevision: CanvasLayoutRevision
    let isInputEnabled: Bool
    @Binding var scale: CGFloat
    let centerRequest: Int
    let content: Content
    @State private var offset = CGSize.zero
    @State private var visibility = CanvasVisibilityController()
    @State private var scaleAtGestureStart: CGFloat = 1
    @State private var isMagnifying = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                content
                    .environment(\.canvasVisibility, visibility)
                    .coordinateSpace(name: "space-canvas-world")
                    .onPreferenceChange(CanvasItemGeometries.self) { visibility.update($0) }
                    .offset(offset)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    if !isMagnifying { scaleAtGestureStart = scale; isMagnifying = true }
                    scale = min(1.6, max(0.5, scaleAtGestureStart * value.magnification))
                }
                .onEnded { _ in scaleAtGestureStart = scale; isMagnifying = false })
            .background(CanvasInputMonitor(isEnabled: isInputEnabled,
                onPan: { delta in offset.width += delta.width; offset.height += delta.height },
                onZoomIn: { scale = min(1.6, scale + 0.1) },
                onZoomOut: { scale = max(0.5, scale - 0.1) }, onResetZoom: { scale = 1 })
                .frame(maxWidth: .infinity, maxHeight: .infinity))
            .onAppear { center(in: proxy.size); updateVisibility(in: proxy.size) }
            .onChange(of: offset) { updateVisibility(in: proxy.size) }
            .onChange(of: layoutRevision) { visibility.invalidate() }
            .onChange(of: scale) { visibility.invalidate() }
            .onChange(of: dynamicTypeSize) { visibility.invalidate() }
            .onChange(of: legibilityWeight) { visibility.invalidate() }
            .onChange(of: proxy.size) { updateVisibility(in: proxy.size) }
            .onChange(of: spaceID) {
                var transaction = Transaction(); transaction.animation = nil
                withTransaction(transaction) { center(in: proxy.size) }
            }
            .onChange(of: centerRequest) { center(in: proxy.size) }
            .overlay(alignment: .bottomTrailing) {
                CanvasOverviewMap(branchCount: metrics.branchCount, contentSize: metrics.contentSize,
                    viewportSize: proxy.size, canvasOffset: offset, canvasScale: scale,
                    onNavigate: { point in
                        offset = CGSize(width: proxy.size.width / 2 - point.x * scale,
                            height: proxy.size.height / 2 - point.y * scale)
                    })
                    .padding(SeqraTheme.spacing16)
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private func updateVisibility(in viewportSize: CGSize) {
        visibility.setViewport(CGRect(x: -offset.width, y: -offset.height,
            width: viewportSize.width, height: viewportSize.height))
    }

    private func center(in viewportSize: CGSize) {
        offset = CGSize(width: (viewportSize.width - metrics.contentSize.width * scale) / 2,
            height: (viewportSize.height - metrics.contentSize.height * scale) / 2)
    }
}

// Geometry values cross SwiftUI's nonisolated preference reduction; they carry no mutable state.
private struct CanvasItemGeometry: Equatable, Sendable {
    let generation: UInt64
    let frame: CGRect
    let size: CGSize
}

private struct CanvasItemGeometries: PreferenceKey {
    static let defaultValue: [UUID: CanvasItemGeometry] = [:]
    static func reduce(value: inout [UUID: CanvasItemGeometry], nextValue: () -> [UUID: CanvasItemGeometry]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private struct CanvasLayoutRevision: Equatable {
    let tasks: UInt64
    let spaceID: UUID
    let description: String?
    let modules: [String]
    let showsCompleted: Bool
    let dropTarget: String?
    @MainActor init(tasks: UInt64, space: ProjectRecord, modules: [SpaceModuleRecord], showsCompleted: Bool, dropTarget: String?) {
        self.tasks = tasks; spaceID = space.id; description = space.description
        self.modules = modules.map { "\($0.id):\($0.name):\($0.sortOrder)" }
        self.showsCompleted = showsCompleted; self.dropTarget = dropTarget
    }
}

@MainActor
private final class CanvasVisibilityController {
    private var viewport: CGRect?
    private var geometry: [UUID: CanvasItemGeometry] = [:]
    private var observers: [UUID: (CGSize?, Bool, UInt64?) -> Void] = [:]
    private var generation: UInt64 = 0
    private var isMeasuring = true
    private var settleTask: Task<Void, Never>?

    func observe(_ id: UUID, update: @escaping (CGSize?, Bool, UInt64?) -> Void) {
        settleTask?.cancel()
        observers[id] = update
        if !isMeasuring && geometry[id] == nil { invalidate() }
        refresh(id)
        scheduleFreezeIfComplete()
    }
    func remove(_ id: UUID) {
        observers.removeValue(forKey: id); geometry.removeValue(forKey: id)
        if isMeasuring { scheduleFreezeIfComplete() }
    }
    func invalidate() {
        settleTask?.cancel()
        generation &+= 1
        isMeasuring = true
        for id in observers.keys { refresh(id) }
    }
    func update(_ values: [UUID: CanvasItemGeometry]) {
        guard isMeasuring else { return }
        var changed = false
        for (id, value) in values where value.generation == generation && geometry[id] != value {
            geometry[id] = value
            refresh(id)
            changed = true
        }
        if changed { scheduleFreezeIfComplete() }
    }
    func setViewport(_ rect: CGRect) {
        guard viewport != rect else { return }
        viewport = rect
        for id in observers.keys { refresh(id) }
    }
    private func scheduleFreezeIfComplete() {
        settleTask?.cancel()
        let measured = Set(geometry.filter { $0.value.generation == generation }.keys)
        guard !observers.isEmpty, measured.isSuperset(of: observers.keys) else { return }
        let expectedGeneration = generation
        settleTask = Task { @MainActor [weak self] in
            if expectedGeneration == 0 {
                // Initial layout has no value-change animation; finish this preference pass first.
                await Task.yield()
            } else {
                // Subsequent layouts still finish the existing 220 ms animation before detaching.
                do { try await Task.sleep(for: .milliseconds(260)) }
                catch { return } // A newer layout or registration superseded this measurement pass.
            }
            guard !Task.isCancelled, let self, self.generation == expectedGeneration else { return }
            let measured = Set(self.geometry.filter { $0.value.generation == self.generation }.keys)
            guard measured.isSuperset(of: self.observers.keys) else { return }
            self.isMeasuring = false
            for id in self.observers.keys { self.refresh(id) }
        }
    }
    private func refresh(_ id: UUID) {
        let item = geometry[id]
        // Overscan preserves shadows and starts rebuilding a card before it reaches the viewport.
        let visible = item.map { item in viewport.map { item.frame.intersects($0.insetBy(dx: -160, dy: -160)) } ?? true } ?? true
        let currentSize = item?.generation == generation ? item?.size : nil
        observers[id]?(currentSize, visible, isMeasuring ? generation : nil)
    }
    deinit { settleTask?.cancel() }
}

private struct CanvasVisibilityKey: EnvironmentKey {
    static let defaultValue: CanvasVisibilityController? = nil
}

private extension EnvironmentValues {
    var canvasVisibility: CanvasVisibilityController? {
        get { self[CanvasVisibilityKey.self] }
        set { self[CanvasVisibilityKey.self] = newValue }
    }
}

private struct CanvasCardMeasurementKey: Equatable {
    let title: String
    let priority: TaskPriority
    let status: TaskStatus
    let end: Date
    let scale: CGFloat
    @MainActor init(task: PlannerTask, scale: CGFloat) {
        title = task.title; priority = task.priority; status = task.status; end = task.end; self.scale = scale
    }
}

/// The canvas is unbounded, so ScrollView's lazy layout cannot infer its viewport.
/// Keep each measured slot and the branch drop surface in place; only the heavy card goes dormant.
@MainActor
private struct SpaceCanvasDeferredCard<Content: View>: View {
    let id: UUID
    let measurementKey: CanvasCardMeasurementKey
    let isSelected: Bool
    @ViewBuilder let content: () -> Content
    @Environment(\.canvasVisibility) private var visibility
    @State private var measuredSize: CGSize?
    @State private var isVisible = true
    @State private var measurementGeneration: UInt64? = 0

    var body: some View {
        Group {
            if isVisible || isSelected || measuredSize == nil {
                content()
            } else {
                Color.clear.frame(height: measuredSize?.height ?? 0)
                    .allowsHitTesting(false)
            }
        }
        .taskPresentationSource(id)
        .background {
            if let generation = measurementGeneration {
                GeometryReader { proxy in
                    Color.clear.preference(key: CanvasItemGeometries.self,
                        value: [id: CanvasItemGeometry(generation: generation,
                            frame: proxy.frame(in: .named("space-canvas-world")), size: proxy.size)])
                }
            }
        }
        .onAppear {
            visibility?.observe(id) { size, visible, generation in
                if measuredSize != size { measuredSize = size }
                // Keep a pressed/dragged source alive until the next camera update after mouse-up.
                if isVisible != visible && (!isVisible || NSEvent.pressedMouseButtons == 0) { isVisible = visible }
                if measurementGeneration != generation { measurementGeneration = generation }
            }
        }
        .onDisappear { visibility?.remove(id) }
        .onChange(of: measurementKey) {
            // Titles and zoom may change wrapping. Measure the actual renderer once again.
            measuredSize = nil
            isVisible = true
        }
    }
}

/// 仅呈现结构关系的缩略图：避免重复绘制文字和任务内容，让它在密集项目中仍保持低干扰。
private struct CanvasOverviewMap: View {
    let branchCount: Int
    let contentSize: CGSize
    let viewportSize: CGSize
    let canvasOffset: CGSize
    let canvasScale: CGFloat
    let onNavigate: (CGPoint) -> Void

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let drawingRect = CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 20)
            let contentRect = CGRect(origin: .zero, size: contentSize)
            let safeCanvasScale = max(canvasScale, 0.01)
            let viewportRectInWorld = CGRect(
                x: -canvasOffset.width / safeCanvasScale,
                y: -canvasOffset.height / safeCanvasScale,
                width: viewportSize.width / safeCanvasScale,
                height: viewportSize.height / safeCanvasScale
            )
            // 缩略图永远以内容的逻辑坐标为基准：平移、缩放画布都不会改变结构图比例。
            let padding = max(80, min(contentRect.width, contentRect.height) * 0.12)
            let worldRect = contentRect.insetBy(dx: -padding, dy: -padding)
            let scale = min(drawingRect.width / max(worldRect.width, 1), drawingRect.height / max(worldRect.height, 1))
            let mapRect: (CGRect) -> CGRect = { rect in
                CGRect(
                    x: drawingRect.minX + (rect.minX - worldRect.minX) * scale,
                    y: drawingRect.minY + (rect.minY - worldRect.minY) * scale,
                    width: rect.width * scale,
                    height: rect.height * scale
                )
            }
            let viewportRect = mapRect(viewportRectInWorld)

            Canvas { context, _ in
                let rootWidth = contentSize.width * 0.34
                let rootRect = mapRect(CGRect(
                    x: contentSize.width / 2 - rootWidth / 2,
                    y: 5,
                    width: rootWidth,
                    height: 10
                ))
                context.fill(Path(roundedRect: rootRect, cornerRadius: 3), with: .color(SeqraTheme.accent.opacity(0.48)))

                let columns = max(1, branchCount)
                let gap = contentSize.width * 0.02
                let totalGap = CGFloat(max(0, columns - 1)) * gap
                let columnWidth = max(18, (contentSize.width - totalGap) / CGFloat(columns))
                let columnY = min(contentSize.height - 22, max(34, contentSize.height * 0.22))
                let columnHeight = max(18, contentSize.height - columnY - 3)
                for index in 0..<columns {
                    let sourceColumnRect = CGRect(
                        x: CGFloat(index) * (columnWidth + gap),
                        y: columnY,
                        width: columnWidth,
                        height: columnHeight
                    )
                    let columnRect = mapRect(sourceColumnRect)
                    var connector = Path()
                    connector.move(to: CGPoint(x: rootRect.midX, y: rootRect.maxY))
                    connector.addCurve(
                        to: CGPoint(x: columnRect.midX, y: columnRect.minY),
                        control1: CGPoint(x: rootRect.midX, y: rootRect.maxY + 8),
                        control2: CGPoint(x: columnRect.midX, y: columnRect.minY - 7)
                    )
                    context.stroke(connector, with: .color(SeqraTheme.textTertiary.opacity(0.32)), lineWidth: 1)
                    context.fill(
                        Path(roundedRect: columnRect, cornerRadius: 2),
                        with: .color(index == columns - 1 ? SeqraTheme.textTertiary.opacity(0.16) : SeqraTheme.accent.opacity(0.25))
                    )
                }

                context.fill(Path(roundedRect: viewportRect, cornerRadius: 4), with: .color(SeqraTheme.cardBackground.opacity(0.28)))
                context.stroke(Path(roundedRect: viewportRect, cornerRadius: 4), with: .color(SeqraTheme.accent.opacity(0.68)), lineWidth: 1)
            }
            .overlay {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let x = min(drawingRect.maxX, max(drawingRect.minX, value.location.x))
                                let y = min(drawingRect.maxY, max(drawingRect.minY, value.location.y))
                                onNavigate(
                                    CGPoint(
                                        x: worldRect.minX + (x - drawingRect.minX) / scale,
                                        y: worldRect.minY + (y - drawingRect.minY) / scale
                                    )
                                )
                            }
                    )
            }
        }
        .frame(width: 156, height: 106)
        .background(SeqraTheme.cardBackground.opacity(0.92), in: RoundedRectangle(cornerRadius: SeqraTheme.canvasControlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: SeqraTheme.canvasControlRadius)
                .strokeBorder(SeqraTheme.cardBorder.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
        .accessibilityLabel("画布全览，当前可视区域已标出")
    }
}

/// 仅在画布宿主存在时注册的本地输入处理器。它不会安装在侧栏、列表或详情面板中。
/// 只接管画布相机操作；撤回/重做等全局快捷键始终向下传递。
private struct CanvasInputMonitor: NSViewRepresentable {
    let isEnabled: Bool
    let onPan: (CGSize) -> Void
    let onZoomIn: () -> Void
    let onZoomOut: () -> Void
    let onResetZoom: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.isEnabled = isEnabled
        context.coordinator.onPan = onPan
        context.coordinator.onZoomIn = onZoomIn
        context.coordinator.onZoomOut = onZoomOut
        context.coordinator.onResetZoom = onResetZoom
        context.coordinator.attach(to: nsView)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        var isEnabled = true
        var onPan: ((CGSize) -> Void)?
        var onZoomIn: (() -> Void)?
        var onZoomOut: (() -> Void)?
        var onResetZoom: (() -> Void)?
        private weak var view: NSView?
        private var eventMonitor: Any?
        private var middlePanning = false

        func attach(to view: NSView) {
            self.view = view
            guard eventMonitor == nil else { return }
            eventMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.keyDown, .scrollWheel, .otherMouseDown, .otherMouseDragged, .otherMouseUp]
            ) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        func stop() {
            if let eventMonitor {
                NSEvent.removeMonitor(eventMonitor)
            }
            eventMonitor = nil
            middlePanning = false
            view = nil
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard isEnabled, let view, let window = view.window, event.window === window else { return event }

            // 键盘快捷键在画布视图内即生效，不依赖键盘事件的鼠标坐标；滚动和
            // 中键仍严格要求指针位于画布，避免影响侧栏、列表和详情面板。
            if event.type != .keyDown, !isPointerInsideCanvas(event, view: view) {
                return event
            }

            switch event.type {
            case .keyDown:
                // 仅恢复既有的相机快捷键。⌘Z / ⇧⌘Z 及其他按键一律透传给应用。
                guard event.modifierFlags.contains(.command) else { return event }
                switch event.keyCode {
                case 24: // ⌘+（同一物理键也覆盖 ⌘=）
                    onZoomIn?()
                    return nil
                case 27: // ⌘−
                    onZoomOut?()
                    return nil
                case 29: // ⌘0
                    onResetZoom?()
                    return nil
                default:
                    return event
                }

            case .scrollWheel:
                // 不额外反转纵向增量：保持用户在系统或鼠标软件中配置的滚动方向。
                onPan?(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
                return nil

            case .otherMouseDown:
                guard event.buttonNumber == 2 else { return event }
                middlePanning = true
                return nil

            case .otherMouseDragged:
                guard middlePanning, event.buttonNumber == 2 else { return event }
                onPan?(CGSize(width: event.deltaX, height: event.deltaY))
                return nil

            case .otherMouseUp:
                guard event.buttonNumber == 2 else { return event }
                middlePanning = false
                return nil

            default:
                return event
            }
        }

        private func isPointerInsideCanvas(_ event: NSEvent, view: NSView) -> Bool {
            let location = view.convert(event.locationInWindow, from: nil)
            return view.visibleRect.contains(location)
        }
    }
}
