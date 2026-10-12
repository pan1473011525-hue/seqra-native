import SwiftUI

/// Seqra 2.0 Sidebar（spec §2.2 + v2 第 6/7/8 条）— 品牌区 / 一级导航 / 我的空间 / 底部系统区。
///
/// 自上而下：品牌区（SidebarIcon + 序格）→ 4 项主导航（带业务计数）→
/// "我的空间"总览入口（+ 新建）→ 空间项目（带任务计数）→
/// 弹性留白 → 设置｜回收站 半宽双按钮（贴底）。
/// v2-6：用户行与"本地模式已连接"状态行已删除。
struct SeqraSidebarView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    let onNavigate: (SeqraRoute) -> Void

    @State private var isAddingSpace = false
    @State private var hoveredRoute: SeqraRoute?
    @State private var isMySpacesHovered = false
    @State private var hoveredSpaceID: UUID?
    @State private var hoveredBottom: SeqraRoute?
    @Namespace private var selectionNamespace

    /// 侧栏一级导航；空间总览入口下沉到“我的空间”区标题，设置 / 回收站在底部。
    private let primaryRoutes: [SeqraRoute] = [.today, .cycle, .task, .data]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                .padding(.bottom, 40)

            primaryNavigation

            mySpacesSection
                .padding(.top, 28)

            Spacer(minLength: SeqraTheme.spacing20)

            bottomActions
                // SidebarView 外壳自带 vertical 22；内收 10 使底部按钮视觉贴底（padding 12，v2-6）。
                .padding(.bottom, -10)
        }
        .sheet(isPresented: $isAddingSpace) {
            SpaceCreateSheet(isPresented: $isAddingSpace) { newSpaceID in
                appState.selectSpace(newSpaceID)
                onNavigate(.space)
            }
            .environmentObject(store)
        }
        // 侧栏文字、悬浮态和选中态均使用主题 token；显式订阅保证切换时立即重绘。
        .tint(theme.glassPalette.accent)
    }

    // MARK: - Brand

    /// 品牌区（v2-8）：SidebarIcon 图片 logo（30×30，圆角 7 裁切）+ "序格" 15 semibold（无 "2.0"）。
    private var brand: some View {
        HStack(spacing: 10) {
            Image("SidebarIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7))

            Text("序格 Seqra")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            Spacer()
        }
        .padding(.horizontal, 8)
    }

    // MARK: - Primary Navigation

    private var primaryNavigation: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(primaryRoutes) { route in
                navButton(route)
            }
        }
    }

    /// 导航项（v2-7 加大）：icon(17) + 文字(13)，左右 padding 12/8（行高 ~34），项间距 5；
    /// 选中 = accentSoft 底 + accentDeep 文字图标；未选中 = textSecondary；hover 浅灰底（spec §1.4）。
    /// 图标在 22 宽槽内单独左对齐（SF Symbols 宽度不一，居中会导致左缘错位），文字位置不变。
    private func navButton(_ route: SeqraRoute) -> some View {
        let isActive = appState.route == route
        let isHovered = hoveredRoute == route
        return Button {
            withAnimation(SeqraMotion.selection) {
                onNavigate(route)
            }
        } label: {
            HStack(spacing: 10) {
                LucideIcon(symbol: route.systemImage, size: 17)
                    .frame(width: 22, alignment: .leading)
                Text(route.title)
                    .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                Spacer(minLength: 4)

            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isActive ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .background { sidebarRowBackground(isActive: isActive, isHovered: isHovered) }
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusPill))
            .animation(SeqraMotion.hover, value: isHovered)
            .animation(SeqraMotion.selection, value: isActive)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.99, pressedOpacity: 0.96))
        .onHover { hoveredRoute = $0 ? route : nil }
        .accessibilityLabel("\(route.title)，\(navCount(for: route)) 项")
    }

    // MARK: - 我的空间

    private var mySpacesSection: some View {
        let isOverviewActive = appState.route == .space && appState.selectedSpaceID == nil
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button {
                    withAnimation(SeqraMotion.selection) {
                        appState.selectSpace(nil)
                        onNavigate(.space)
                    }
                } label: {
                    // 区标题加大半号（11 → 12，v2-7）。这里同时作为空间总览入口。
                    HStack(spacing: 7) {
                        Text("我的空间")
                            .font(.system(size: 12, weight: isOverviewActive ? .bold : .semibold))

                    }
                    .foregroundStyle(isOverviewActive ? SeqraTheme.accentDeep : SeqraTheme.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                    .background {
                        if isMySpacesHovered && !isOverviewActive {
                            RoundedRectangle(cornerRadius: SeqraTheme.radiusPill)
                                .fill(SeqraTheme.textSecondary.opacity(0.08))
                            }
                    }
                    .animation(SeqraMotion.hover, value: isMySpacesHovered)
                    .animation(SeqraMotion.selection, value: isOverviewActive)
                }
                .buttonStyle(.plain)
                .help("查看空间总览")
                .accessibilityLabel("我的空间，\(activeSpaces.count) 个空间")
                .onHover { isMySpacesHovered = $0 }
                Spacer()
                Button {
                    withAnimation(SeqraMotion.sheet) {
                        isAddingSpace = true
                    }
                } label: {
                    LucideIcon(symbol: "plus", size: 11)
                        .foregroundStyle(SeqraTheme.textTertiary)
                        // 保持仅显示 “+”，但提供符合 macOS 鼠标操作的稳定热区。
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle(pressedScale: 0.94, pressedOpacity: 0.86))
                .help("新建空间")
                .accessibilityLabel("新建空间")
            }
            .frame(maxWidth: .infinity)

            let spaces = activeSpaces
            ForEach(Array(spaces.enumerated()), id: \.element.id) { index, space in
                spaceRow(space, index: index)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var activeSpaces: [ProjectRecord] {
        store.spaces.filter { $0.deletedAt == nil }
    }

    /// 空间列表项（行高 ~28，v2-7）：彩色圆点（取 ProjectRecord.color，无则按序循环）+ 名称；选中高亮。
    private func spaceRow(_ space: ProjectRecord, index: Int) -> some View {
        let isActive = appState.route == .space && appState.selectedSpaceID == space.id
        let isHovered = hoveredSpaceID == space.id
        let dotColor = space.color.flatMap { Color(hexString: $0) } ?? SeqraTheme.branchHeaderColor(at: index)

        return Button {
            appState.selectSpace(space.id)
            onNavigate(.space)
        } label: {
            HStack(spacing: 9) {
                LucideIcon(symbol: space.icon, size: 12)
                    .foregroundStyle(dotColor)
                    .frame(width: 16, height: 16)
                Text(space.name)
                    .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)

            }
            .padding(.horizontal, 12)
            // 显式撑满侧栏内容宽度并保证至少 32pt 行高，避免只有文字部分可点。
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .foregroundStyle(isActive ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .background { sidebarRowBackground(isActive: isActive, isHovered: isHovered) }
            .contentShape(Rectangle())
            .animation(SeqraMotion.hover, value: isHovered)
            .animation(SeqraMotion.selection, value: isActive)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.99, pressedOpacity: 0.96))
        .onHover { hoveredSpaceID = $0 ? space.id : nil }
        .accessibilityLabel("\(space.name)，\(store.executionTasks(inSpace: space.id).count) 项任务")
    }

    // MARK: - Bottom Actions（设置｜回收站 半宽双按钮，贴底）

    private var bottomActions: some View {
        HStack(spacing: 8) {
            bottomButton(title: "设置", systemImage: "gearshape", route: .settings)
            bottomButton(title: "回收站", systemImage: "trash", route: .trash)
        }
    }

    /// 底部双按钮（v2-6 贴底）：两半等宽 pill；文字固定等宽（40，容纳 3 字），
    /// 使两组 icon+文字 实际同宽，左右外边距一致、整组关于侧栏中线对称（v2-9）。
    private func bottomButton(title: String, systemImage: String, route: SeqraRoute) -> some View {
        let isActive = appState.route == route
        let isHovered = hoveredBottom == route
        return Button {
            withAnimation(SeqraMotion.selection) {
                onNavigate(route)
            }
        } label: {
            HStack(spacing: 6) {
                LucideIcon(symbol: systemImage, size: 12)
                    .frame(width: 14)
                Text(title)
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                    .frame(width: 40)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .background { sidebarRowBackground(isActive: isActive, isHovered: isHovered) }
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusPill))
            .animation(SeqraMotion.hover, value: isHovered)
            .animation(SeqraMotion.selection, value: isActive)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.99, pressedOpacity: 0.96))
        .onHover { hoveredBottom = $0 ? route : nil }
    }

    @ViewBuilder
    private func sidebarRowBackground(isActive: Bool, isHovered: Bool) -> some View {
        if isActive {
            SelectionBackground(cornerRadius: SeqraTheme.radiusPill)
                .matchedGeometryEffect(id: "sidebar-selection", in: selectionNamespace)
        } else if isHovered {
            RoundedRectangle(cornerRadius: SeqraTheme.radiusPill)
                .fill(SeqraTheme.textSecondary.opacity(0.08))
        }
    }

    private func navCount(for route: SeqraRoute) -> Int {
        switch route {
        case .today:
            let day = appState.todayDate
            let unfinished = store.executionTasks().filter { task in
                !task.isDeleted && task.status != .done
            }
            let scheduled = unfinished.filter {
                $0.start.startOfDay <= day && $0.end.startOfDay >= day
            }.map(\.id)
            let focus = unfinished.filter { store.todayFocusTaskIDs.contains($0.id) }.map(\.id)
            return Set(scheduled + focus).count
        case .cycle, .data:
            return store.tasks(in: appState.currentDerivedCycle.interval).count
        case .task:
            return store.executionTasks().filter { !$0.isDeleted }.count
        default:
            return 0
        }
    }

    private func sidebarCount(_ count: Int, emphasized: Bool) -> some View {
        Text("\(count)")
            .font(.system(size: 10.5, weight: emphasized ? .semibold : .regular))
            .foregroundStyle(emphasized ? SeqraTheme.accentDeep : SeqraTheme.textTertiary)
            .monospacedDigit()
            .frame(minWidth: 20, alignment: .trailing)
    }
}

// MARK: - 新建 Space 弹窗

/// "我的空间" "+" 新建 Space 弹窗：名称 + 描述 + 颜色（预设色板选择）（spec §2.2-3）。
struct SpaceCreateSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @Binding var isPresented: Bool
    /// 创建成功回调，参数为新 Space 的 id（用于自动选中并导航）。
    var onCreated: ((UUID) -> Void)? = nil

    @State private var name = ""
    @State private var spaceDescription = ""
    @State private var selectedColorHex: String? = SpaceCreateSheet.presetColorHexes.first
    @State private var selectedIcon = SpaceCreateSheet.presetIcons.first ?? "folder"

    /// 预设色板（hex 字符串，与 ProjectRecord.color 存储格式一致）。
    static let presetColorHexes: [String] = [
        "#7C6CF0", "#4C8DFF", "#34C08B", "#F5A623",
        "#F2635B", "#E15A9B", "#1FA9A0", "#6B7288"
    ]

    static func colorAccessibilityLabel(_ hex: String) -> String {
        switch hex.uppercased() {
        case "#7C6CF0": return "空间颜色：紫色"
        case "#4C8DFF": return "空间颜色：蓝色"
        case "#34C08B": return "空间颜色：绿色"
        case "#F5A623": return "空间颜色：橙色"
        case "#F2635B": return "空间颜色：红色"
        case "#E15A9B": return "空间颜色：粉色"
        case "#1FA9A0": return "空间颜色：青色"
        case "#6B7288": return "空间颜色：灰色"
        default: return "空间颜色：\(hex)"
        }
    }

    /// 空间图标使用 LucideIcon 的本地锁定 SVG 别名，不引入第二套图标。
    static let presetIcons: [String] = [
        "folder", "briefcase", "building.2", "person.2", "megaphone",
        "camera", "video", "photo", "pencil.and.scribble", "paintpalette",
        "hammer", "curlybraces", "wrench.and.screwdriver", "target", "calendar",
        "chart.bar", "house", "heart", "book", "figure.run"
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("新建空间")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                // 名称
                SeqraSheetField("名称") {
                    TextField("输入空间名称", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .seqraInputChrome()
                }

                // 描述
                SeqraSheetField("描述") {
                    TextField("可选，一句话说明这个空间", text: $spaceDescription)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .seqraInputChrome()
                }

                // 颜色（预设色板）：28 圆，选中 = accent 描边 + 白色对勾（v4 统一）
                VStack(alignment: .leading, spacing: 6) {
                    Text("颜色")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textSecondary)
                    HStack(spacing: 10) {
                        ForEach(Self.presetColorHexes, id: \.self) { hex in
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
                            .accessibilityLabel(Self.colorAccessibilityLabel(hex))
                            .accessibilityValue(isSelected ? "已选择" : "未选择")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                SpaceIconPicker(selection: $selectedIcon)
            }
            .padding(20)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer：取消 次按钮 + 创建 主按钮（同高 34，与框体同高，v4 统一）
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                Button("创建空间") {
                    createSpace()
                }
                .buttonStyle(PrimaryButtonStyle(height: 34))
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        // 色板需要完整的呼吸空间；宽度与表单内边距保持和新建任务一致，
        // 高度由内容决定，避免在小框体内挤压左右边缘。
        .frame(width: 460)
        .background(SeqraTheme.panelBackground)
    }

    private func createSpace() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let description = spaceDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        store.addSpace(
            name: trimmed,
            description: description.isEmpty ? nil : description,
            color: selectedColorHex,
            icon: selectedIcon
        )
        if let newSpace = store.spaces.last {
            onCreated?(newSpace.id)
        }
        isPresented = false
    }
}

/// 创建与编辑空间共用的预设图标选择器。图标有名称标签，既支持视觉浏览也保留用途语义。
struct SpaceIconPicker: View {
    @Binding var selection: String

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("图标")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textSecondary)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(SpaceCreateSheet.presetIcons, id: \.self) { icon in
                    let isSelected = selection == icon
                    Button {
                        selection = icon
                    } label: {
                        LucideIcon(symbol: icon, size: 14)
                            .foregroundStyle(isSelected ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
                            .frame(width: 34, height: 30)
                            .background(isSelected ? SeqraTheme.accentSoft : SeqraTheme.controlFill,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(isSelected ? SeqraTheme.accent : Color.clear, lineWidth: 1)
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help(iconLabel(icon))
                    .accessibilityLabel(iconLabel(icon) + "图标")
                    .accessibilityValue(isSelected ? "已选择" : "未选择")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func iconLabel(_ icon: String) -> String {
        switch icon {
        case "briefcase": return "工作"
        case "building.2": return "协作"
        case "person.2": return "团队"
        case "megaphone": return "传播"
        case "camera": return "相机"
        case "video": return "视频"
        case "photo": return "图片"
        case "pencil.and.scribble": return "绘画"
        case "paintpalette": return "调色板"
        case "hammer": return "锤子"
        case "curlybraces": return "代码"
        case "wrench.and.screwdriver": return "工具"
        case "target": return "目标"
        case "calendar": return "日历"
        case "chart.bar": return "统计"
        case "house": return "住宅"
        case "heart": return "爱心"
        case "book": return "书籍"
        case "figure.run": return "跑步"
        default: return "通用空间"
        }
    }
}
