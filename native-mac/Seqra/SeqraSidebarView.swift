import SwiftUI

/// Seqra 2.0 Sidebar（spec §2.2）— 品牌区 / 一级导航 / 我的空间 / 底部系统区。
///
/// 自上而下：品牌区 → 5 项导航 → "我的空间"（+ 新建）→ 弹性留白 →
/// 设置｜回收站 半宽双按钮 → 用户行 → "本地模式已连接" 状态行。
struct SeqraSidebarView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState

    let onNavigate: (SeqraRoute) -> Void

    @State private var isAddingSpace = false
    @State private var hoveredRoute: SeqraRoute?
    @State private var hoveredSpaceID: UUID?
    @State private var hoveredBottom: SeqraRoute?

    /// 侧栏一级导航固定 5 项（spec §0-1）；设置 / 回收站在底部。
    private let primaryRoutes: [SeqraRoute] = [.today, .cycle, .task, .space, .data]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                .padding(.bottom, SeqraTheme.spacing20)

            primaryNavigation

            mySpacesSection
                .padding(.top, SeqraTheme.spacing20)

            Spacer(minLength: SeqraTheme.spacing20)

            bottomActions

            userRow
                .padding(.top, SeqraTheme.spacing12)

            statusRow
                .padding(.top, SeqraTheme.spacing8)
        }
        .sheet(isPresented: $isAddingSpace) {
            SpaceCreateSheet(isPresented: $isAddingSpace) { newSpaceID in
                appState.selectSpace(newSpaceID)
                onNavigate(.space)
            }
            .environmentObject(store)
        }
    }

    // MARK: - Brand

    /// 品牌区：紫底圆角方块 logo（白 "S"）+ "Seqra 2.0" 15 semibold。
    private var brand: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 8)
                .fill(SeqraTheme.accent)
                .frame(width: 28, height: 28)
                .overlay {
                    Text("S")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }

            Text("Seqra 2.0")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)

            Spacer()
        }
        .padding(.horizontal, 8)
    }

    // MARK: - Primary Navigation

    private var primaryNavigation: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(primaryRoutes) { route in
                navButton(route)
            }
        }
    }

    /// 导航项：icon(16) + 文字(13)，左右 padding 12/8；
    /// 选中 = accentSoft 底 + accentDeep 文字图标；未选中 = textSecondary；hover 浅灰底（spec §1.4）。
    private func navButton(_ route: SeqraRoute) -> some View {
        let isActive = appState.route == route
        let isHovered = hoveredRoute == route
        return Button {
            onNavigate(route)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: route.systemImage)
                    .font(.system(size: 16))
                    .frame(width: 20)
                Text(route.title)
                    .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                Spacer(minLength: 4)
                if route == .space {
                    betaBadge
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isActive ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .background(
                isActive
                    ? SeqraTheme.accentSoft
                    : (isHovered ? SeqraTheme.textSecondary.opacity(0.08) : Color.clear),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusPill)
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusPill))
        }
        .buttonStyle(.plain)
        .onHover { hoveredRoute = $0 ? route : nil }
    }

    /// 空间导航项右侧的 "Beta" 小胶囊。
    private var betaBadge: some View {
        Text("Beta")
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(SeqraTheme.accentDeep)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(SeqraTheme.accentSoft, in: Capsule())
            .overlay(
                Capsule().strokeBorder(SeqraTheme.accentDeep.opacity(0.25), lineWidth: 0.5)
            )
    }

    // MARK: - 我的空间

    private var mySpacesSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionLabel("我的空间")
                Spacer()
                Button {
                    isAddingSpace = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textTertiary)
                        .frame(width: 20, height: 20)
                        .contentShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .help("新建空间")
            }
            .padding(.trailing, 4)

            let spaces = activeSpaces
            ForEach(Array(spaces.enumerated()), id: \.element.id) { index, space in
                spaceRow(space, index: index)
            }
        }
    }

    private var activeSpaces: [ProjectRecord] {
        store.spaces.filter { $0.deletedAt == nil }
    }

    /// 空间列表项：彩色圆点（取 ProjectRecord.color，无则按序循环）+ 名称；选中高亮。
    private func spaceRow(_ space: ProjectRecord, index: Int) -> some View {
        let isActive = appState.route == .space && appState.selectedSpaceID == space.id
        let isHovered = hoveredSpaceID == space.id
        let dotColor = space.color.flatMap { Color(hexString: $0) } ?? SeqraTheme.branchHeaderColor(at: index)

        return Button {
            appState.selectSpace(space.id)
            onNavigate(.space)
        } label: {
            HStack(spacing: 9) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
                Text(space.name)
                    .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(isActive ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .background(
                isActive
                    ? SeqraTheme.accentSoft
                    : (isHovered ? SeqraTheme.textSecondary.opacity(0.08) : Color.clear),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusPill)
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusPill))
        }
        .buttonStyle(.plain)
        .onHover { hoveredSpaceID = $0 ? space.id : nil }
    }

    // MARK: - Bottom Actions（设置｜回收站 半宽双按钮）

    private var bottomActions: some View {
        HStack(spacing: 8) {
            bottomButton(title: "设置", systemImage: "gearshape", route: .settings)
            bottomButton(title: "回收站", systemImage: "trash", route: .trash)
        }
    }

    private func bottomButton(title: String, systemImage: String, route: SeqraRoute) -> some View {
        let isActive = appState.route == route
        let isHovered = hoveredBottom == route
        return Button {
            onNavigate(route)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                Text(title)
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
            .background(
                isActive
                    ? SeqraTheme.accentSoft
                    : (isHovered ? SeqraTheme.textSecondary.opacity(0.08) : Color.clear),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusPill)
            )
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusPill))
        }
        .buttonStyle(.plain)
        .onHover { hoveredBottom = $0 ? route : nil }
    }

    // MARK: - User Row

    /// 用户行：圆形头像(28, 紫底白字取首字) + 用户名/"个人空间" + 右侧 chevron。
    private var userRow: some View {
        let name = Self.localUserName
        return HStack(spacing: 10) {
            Circle()
                .fill(SeqraTheme.accent)
                .frame(width: 28, height: 28)
                .overlay {
                    Text(String(name.prefix(1)))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)
                Text("个人空间")
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(SeqraTheme.textTertiary)
        }
        .padding(.horizontal, 8)
    }

    /// 用户名：读 AppSettings 默认负责人，空则静态 "本地用户"。
    private static var localUserName: String {
        let owner = AppSettings.defaultTaskOwner.trimmingCharacters(in: .whitespacesAndNewlines)
        return owner.isEmpty ? "本地用户" : owner
    }

    // MARK: - Status Row

    /// 最底状态行：绿点 + "本地模式已连接"(10 tertiary)。
    private var statusRow: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(SeqraTheme.success)
                .frame(width: 6, height: 6)
            Text("本地模式已连接")
                .font(.system(size: 10))
                .foregroundStyle(SeqraTheme.textTertiary)
            Spacer()
        }
        .padding(.horizontal, 8)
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

    /// 预设色板（hex 字符串，与 ProjectRecord.color 存储格式一致）。
    static let presetColorHexes: [String] = [
        "#7C6CF0", "#4C8DFF", "#34C08B", "#F5A623",
        "#F2635B", "#E15A9B", "#1FA9A0", "#6B7288"
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("新建空间")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(.plain)
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                // 名称
                VStack(alignment: .leading, spacing: 6) {
                    Text("名称")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    TextField("输入空间名称", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(10)
                        .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                        .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
                }

                // 描述
                VStack(alignment: .leading, spacing: 6) {
                    Text("描述")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    TextField("可选，一句话说明这个空间", text: $spaceDescription)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(10)
                        .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                        .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
                }

                // 颜色（预设色板）
                VStack(alignment: .leading, spacing: 8) {
                    Text("颜色")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SeqraTheme.textPrimary)
                    HStack(spacing: 10) {
                        ForEach(Self.presetColorHexes, id: \.self) { hex in
                            let color = Color(hexString: hex) ?? SeqraTheme.accent
                            let isSelected = selectedColorHex == hex
                            Button {
                                selectedColorHex = hex
                            } label: {
                                Circle()
                                    .fill(color)
                                    .frame(width: 20, height: 20)
                                    .overlay {
                                        if isSelected {
                                            Circle()
                                                .strokeBorder(color.opacity(0.4), lineWidth: 3)
                                                .frame(width: 28, height: 28)
                                        }
                                    }
                                    .frame(width: 28, height: 28)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(20)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer
            HStack {
                Spacer()
                Button("创建空间") {
                    createSpace()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 380, height: 330)
        .background(SeqraTheme.panelBackground)
    }

    private func createSpace() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let description = spaceDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        store.addSpace(
            name: trimmed,
            description: description.isEmpty ? nil : description,
            color: selectedColorHex
        )
        if let newSpace = store.spaces.last {
            onCreated?(newSpace.id)
        }
        isPresented = false
    }
}
