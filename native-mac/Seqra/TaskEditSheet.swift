import SwiftUI

/// Seqra 2.0 任务编辑弹窗（spec §2.8 + v3 实测反馈重设计）。
///
/// 可编辑：标题 / 备注 / 状态 / 优先级 / 负责人 / 起止日期 /
/// Space（含"暂不关联"）/ 分支（随 Space 联动过滤，含"暂不分配"）。
/// v2-1：周期纯按时间派生，不再提供周期关联编辑；cycleID 字段保留不读写。
/// 保存走 store.updateTask。
///
/// v3：替代系统 Form/Picker/DatePicker 堆砌——
/// - 选择器统一为自绘菜单字段 `SeqraMenuField`（与输入框同底同描边同圆角，
///   语义着色：状态=statusColor、优先级=priorityColor、Space=Space 色圆点、分支=git-branch）；
/// - 日期用自绘 `SeqraDateField` + `SeqraCalendarPopover`（288 宽日历弹层）；
/// - Space｜分支、状态｜优先级、开始｜截止 三行均为两列等宽网格，杜绝宽窄不一。
///
/// 本文件同时承载 TaskCreationSheet 复用的全部私有组件：
/// `SeqraSheetField` / `seqraInputChrome()` / `SeqraDotLabel` /
/// `SeqraMenuField` / `SeqraDateField` / `SeqraCalendarPopover`。
struct TaskEditSheet: View {
    @EnvironmentObject private var store: PlannerStore
    let task: PlannerTask
    let onClose: () -> Void

    @State private var title: String
    @State private var note: String
    @State private var status: TaskStatus
    @State private var priority: TaskPriority
    @State private var owner: String
    @State private var noteColor: NoteColor
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var selectedSpaceID: UUID?
    @State private var selectedModuleID: UUID?

    init(task: PlannerTask, onClose: @escaping () -> Void) {
        self.task = task
        self.onClose = onClose
        _title = State(initialValue: task.title)
        _note = State(initialValue: task.note)
        _status = State(initialValue: task.status)
        _priority = State(initialValue: task.priority)
        _owner = State(initialValue: task.owner)
        _noteColor = State(initialValue: task.noteColor)
        // 展示层兜底（K1）：存量倒挂数据（end < start）初始化时立即本地纠正，
        // 弹窗永远不展示倒挂日期；onChange 联动与保存钳制继续生效。
        _startDate = State(initialValue: task.start)
        _endDate = State(initialValue: task.end < task.start ? task.start : task.end)
        _selectedSpaceID = State(initialValue: task.spaceID)
        _selectedModuleID = State(initialValue: task.spaceModuleID)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("编辑任务")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                    titleField
                    noteField
                    spaceAndModuleFields
                    statusAndPriorityFields
                    dateFields
                    ownerAndColorFields
                }
                .padding(28)
            }
            .seqraPlainScroll()

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer：取消 次按钮 + 保存 主按钮（同高 34，与框体同高），与内容区间距 16（v4）
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { onClose() }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                Button("保存修改") {
                    saveChanges()
                }
                .buttonStyle(PrimaryButtonStyle(height: 34))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 截止 ≥ 开始：实时联动（保存时仍做最终钳制，双保险）
        .onChange(of: startDate) { _, newValue in
            if endDate < newValue { endDate = newValue }
        }
        .onChange(of: endDate) { _, newValue in
            if newValue < startDate { endDate = startDate }
        }
    }

    // MARK: - Fields

    private var titleField: some View {
        SeqraSheetField("标题") {
            TextField("输入任务标题", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .seqraInputChrome()
        }
    }

    private var noteField: some View {
        SeqraSheetField("备注") {
            TextEditor(text: $note)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 68)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke, lineWidth: 1))
        }
    }

    /// Space｜分支：一行两列等宽。Space 含"暂不关联"；分支随 Space 联动过滤，含"暂不分配"。
    private var spaceAndModuleFields: some View {
        HStack(spacing: 16) {
            SeqraSheetField("空间") {
                SeqraMenuField(items: spaceMenuItems) {
                    if let space = selectedSpace {
                        SeqraDotLabel(color: spaceColor(space), text: space.name)
                    } else {
                        SeqraDotLabel(text: "暂不关联", placeholder: true)
                    }
                }
                .onChange(of: selectedSpaceID) { _, _ in
                    if let mid = selectedModuleID,
                       !modulesForSelectedSpace.contains(where: { $0.id == mid }) {
                        selectedModuleID = nil
                    }
                }
            }

            SeqraSheetField("分支") {
                SeqraMenuField(isDisabled: selectedSpaceID == nil, items: moduleMenuItems) {
                    if let module = selectedModule {
                        SeqraDotLabel(text: module.name, icon: "arrow.triangle.branch")
                    } else {
                        SeqraDotLabel(text: "暂不分配", placeholder: true)
                    }
                }
            }
        }
    }

    /// 状态｜优先级：一行两列等宽，语义着色圆点（statusColor / priorityColor）。
    private var statusAndPriorityFields: some View {
        HStack(spacing: 16) {
            SeqraSheetField("状态") {
                SeqraMenuField(items: statusMenuItems) {
                    SeqraDotLabel(color: SeqraTheme.statusColor(status), text: status.rawValue)
                }
            }

            SeqraSheetField("优先级") {
                SeqraMenuField(items: priorityMenuItems) {
                    SeqraDotLabel(color: SeqraTheme.priorityColor(priority), text: priority.rawValue)
                }
            }
            SeqraSheetField("负责人") {
                TextField("负责人", text: $owner).textFieldStyle(.plain).font(.system(size: 13)).seqraInputChrome()
            }
        }
    }

    private var ownerAndColorFields: some View {
        SeqraSheetField("卡片颜色") {
            HStack(spacing: 12) {
                ForEach(NoteColor.allCases) { color in
                    Button { noteColor = color } label: {
                        Circle().fill(color.accent).frame(width: 24, height: 24)
                            .overlay(Circle().strokeBorder(noteColor == color ? SeqraTheme.accentDeep : Color.clear, lineWidth: 2))
                    }.buttonStyle(.plain).help(color.title)
                        .accessibilityLabel(color.title).accessibilityAddTraits(noteColor == color ? .isSelected : [])
                }
                Spacer()
            }.frame(height: 34)
        }
    }

    /// 开始｜截止：一行两列等宽，自绘日历字段。
    /// 「清除」= 合理默认：开始 → 今天；截止 → 开始日期。
    private var dateFields: some View {
        HStack(spacing: 16) {
            SeqraSheetField("开始日期") {
                SeqraDateField(date: $startDate, onClear: {
                    startDate = Date().startOfDay
                })
            }
            SeqraSheetField("截止日期") {
                SeqraDateField(date: $endDate, onClear: {
                    endDate = startDate
                })
            }
        }
    }

    // MARK: - Data

    private var activeSpaces: [ProjectRecord] {
        store.spaces.filter { $0.deletedAt == nil }
    }

    private var selectedSpace: ProjectRecord? {
        activeSpaces.first { $0.id == selectedSpaceID }
    }

    private var selectedModule: SpaceModuleRecord? {
        modulesForSelectedSpace.first { $0.id == selectedModuleID }
    }

    private var modulesForSelectedSpace: [SpaceModuleRecord] {
        guard let sid = selectedSpaceID else { return [] }
        return store.spaceModules
            .filter { $0.spaceID == sid && $0.deletedAt == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    // MARK: 菜单选项（v4：Button + popover 数据源）

    private var spaceMenuItems: [SeqraMenuItem] {
        [SeqraMenuItem(text: "暂不关联", isSelected: selectedSpaceID == nil) { selectedSpaceID = nil }]
        + activeSpaces.map { space in
            SeqraMenuItem(text: space.name, dotColor: spaceColor(space), isSelected: selectedSpaceID == space.id) {
                selectedSpaceID = space.id
            }
        }
    }

    private var moduleMenuItems: [SeqraMenuItem] {
        [SeqraMenuItem(text: "暂不分配", isSelected: selectedModuleID == nil) { selectedModuleID = nil }]
        + modulesForSelectedSpace.map { module in
            SeqraMenuItem(text: module.name, icon: "arrow.triangle.branch", isSelected: selectedModuleID == module.id) {
                selectedModuleID = module.id
            }
        }
    }

    private var statusMenuItems: [SeqraMenuItem] {
        TaskStatus.allCases.map { s in
            SeqraMenuItem(text: s.rawValue, dotColor: SeqraTheme.statusColor(s), isSelected: status == s) { status = s }
        }
    }

    private var priorityMenuItems: [SeqraMenuItem] {
        TaskPriority.allCases.map { p in
            SeqraMenuItem(text: p.rawValue, dotColor: SeqraTheme.priorityColor(p), isSelected: priority == p) { priority = p }
        }
    }

    private var noteColorMenuItems: [SeqraMenuItem] {
        NoteColor.allCases.map { color in
            SeqraMenuItem(text: color.title, dotColor: color.accent, isSelected: noteColor == color) {
                noteColor = color
            }
        }
    }

    /// Space 色：ProjectRecord.color（hex）优先，否则分支循环色（与 Space 页/Data 页一致）。
    private func spaceColor(_ space: ProjectRecord) -> Color {
        if let hex = space.color, let color = Color(hexString: hex) {
            return color
        }
        let index = activeSpaces.firstIndex(where: { $0.id == space.id }) ?? 0
        return SeqraTheme.branchHeaderColor(at: index)
    }

    // MARK: - Save

    private func saveChanges() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        // The same detail surface can receive live subtask/sync updates while editing.
        // Keep fields outside this form from the latest record.
        guard var updated = store.tasks.first(where: { $0.id == task.id && !$0.isDeleted }) else { return }
        updated.title = trimmedTitle
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.status = status
        updated.priority = priority
        updated.noteColor = noteColor
        let trimmedOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.owner = trimmedOwner.isEmpty ? AppSettings.defaultTaskOwner : trimmedOwner
        updated.start = startDate.startOfDay
        updated.end = max(endDate.startOfDay, startDate.startOfDay)
        updated.spaceID = selectedSpaceID
        updated.spaceModuleID = selectedSpaceID == nil ? nil : selectedModuleID
        // cycleID 不在此读写（v2-1：周期纯按时间派生）。

        if store.updateTask(updated) { onClose() }
    }
}

// MARK: - 共享弹窗组件（TaskEditSheet / TaskCreationSheet 同模块复用）

/// 字段容器：上方 label（11 semibold，textSecondary）+ 下方控件（v3 统一字段节奏，字段间距 16 由父级控制）。
struct SeqraSheetField<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    init(_ label: String, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// 输入框 chrome：高 34、fieldBackground 底 + fieldStroke 1px 描边、radius 8、水平 padding 10。
    func seqraInputChrome(height: CGFloat = 34) -> some View {
        self
            .padding(.horizontal, 10)
            .frame(height: height)
            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .stroke(SeqraTheme.fieldStroke, lineWidth: 1)
            )
    }
}

/// 菜单字段当前值：可选语义圆点或图标 + 文字（12）。
/// `placeholder` = true 用于"暂不关联 / 暂不分配"等占位项（textSecondary）。
struct SeqraDotLabel: View {
    var color: Color? = nil
    let text: String
    var icon: String? = nil
    var placeholder: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            if let color {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            } else if let icon {
                LucideIcon(symbol: icon, size: 13)
                    .foregroundStyle(placeholder ? SeqraTheme.textSecondary : SeqraTheme.textPrimary)
                    .frame(width: 14, height: 14)
            }
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(placeholder ? SeqraTheme.textSecondary : SeqraTheme.textPrimary)
                .lineLimit(1)
        }
    }
}

/// 菜单项：文字 + 可选语义圆点或图标 + 选中态 + 点击动作（v4 起替代 SeqraMenuItemLabel）。
/// `isFooterAction` = 低频操作行（如"新建空间…"）：渲染在选项列表底部，
/// 上方带分隔线、＋ 图标、次要色——不与常规选项争抢视觉权重。
struct SeqraMenuItem: Identifiable {
    let id = UUID()
    let text: String
    var dotColor: Color? = nil
    var icon: String? = nil
    var isSelected: Bool = false
    var isFooterAction: Bool = false
    let action: () -> Void
}

/// 自绘菜单字段（v4 重构：Button + .popover 自绘下拉，替代系统 Menu）。
///
/// v3 的 `Menu { } label: { }` + `.menuStyle(.borderlessButton)` 在 macOS 上会
/// 把 label 渲染成系统按钮单元并按内容尺寸布局——label 内的 frame(maxWidth: .infinity)/
/// padding 被吞掉，外部 background/overlay 只包住内容，实测渲染为"内容包裹宽度的小灰盒"。
/// v4 改为 Button（chrome 与输入框完全一致：高 34、radius 8、fieldBackground 底、
/// fieldStroke 1px 描边、水平 padding 10）+ .popover 自绘选项面板
/// （宽 = 字段宽，圆点 + 文字，选中 ✓ accent，maxHeight 260 内滚动）。
struct SeqraMenuField<Label: View>: View {
    var isDisabled: Bool = false
    let items: [SeqraMenuItem]
    @ViewBuilder var label: () -> Label

    @State private var isPresented = false
    @State private var fieldWidth: CGFloat = 220

    init(
        isDisabled: Bool = false,
        items: [SeqraMenuItem],
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.isDisabled = isDisabled
        self.items = items
        self.label = label
    }

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 8) {
                label()
                Spacer(minLength: 4)
                LucideIcon(symbol: "chevron.up.chevron.down", size: 12)
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.55 : 1)
        .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                .stroke(SeqraTheme.fieldStroke, lineWidth: 1)
        )
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { fieldWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, newWidth in
                        fieldWidth = newWidth
                    }
            }
        )
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            SeqraMenuFieldPanel(items: items, panelWidth: fieldWidth) {
                isPresented = false
            }
        }
    }
}

/// 菜单下拉面板：选项行高 28（圆点 8 + 文字 12，选中 ✓ accent，hover 浅底），
/// 宽 = 字段宽；高度按选项数收缩，上限 260，超出内滚动。
private struct SeqraMenuFieldPanel: View {
    let items: [SeqraMenuItem]
    let panelWidth: CGFloat
    let onDismiss: () -> Void

    @State private var hoveredID: UUID? = nil

    /// 行高 28 + 行距 2，面板内边距 4×2；低频操作行额外 +9（分隔线 + 间距）。
    private var contentHeight: CGFloat {
        let footerCount = items.filter(\.isFooterAction).count
        return min(CGFloat(items.count) * 30 + CGFloat(footerCount) * 9 + 8, 260)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(items) { item in
                    if item.isFooterAction {
                        Rectangle()
                            .fill(SeqraTheme.divider)
                            .frame(height: 1)
                            .padding(.vertical, 4)
                    }
                    Button {
                        item.action()
                        onDismiss()
                    } label: {
                        HStack(spacing: 8) {
                            if item.isFooterAction {
                                LucideIcon(symbol: "plus", size: 10)
                                    .foregroundStyle(SeqraTheme.textSecondary)
                                    .frame(width: 8, height: 8)
                            } else if let dotColor = item.dotColor {
                                Circle()
                                    .fill(dotColor)
                                    .frame(width: 8, height: 8)
                            } else if let icon = item.icon {
                                LucideIcon(symbol: icon, size: 13)
                                    .foregroundStyle(SeqraTheme.textPrimary)
                                    .frame(width: 14, height: 14)
                            }
                            Text(item.text)
                                .font(.system(size: 12))
                                .foregroundStyle(item.isFooterAction ? SeqraTheme.textSecondary : SeqraTheme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if item.isSelected {
                                LucideIcon(symbol: "checkmark", size: 11)
                                    .foregroundStyle(SeqraTheme.accent)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(hoveredID == item.id ? SeqraTheme.textPrimary.opacity(0.06) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredID = hovering ? item.id : nil
                    }
                }
            }
            .padding(4)
        }
        .frame(width: panelWidth, height: contentHeight)
    }
}

// MARK: - SeqraDateField（自绘日期选择器，v3 核心）

/// 日期字段：外观与菜单字段一致（高 34）——左 📅 图标（secondary）+
/// "2026年7月19日 周日"（12），右 chevron.down（tertiary）；点击弹 288 宽自绘日历弹层。
///
/// - `date`：非空绑定（PlannerTask.start/end 均为非可选 Date）。
/// - `onClear`：「清除」按钮行为；nil 时不显示清除按钮。由调用方决定合理默认
///   （开始日期清除 = 今天；截止日期清除 = 开始日期）。
struct SeqraDateField: View {
    @Binding var date: Date
    var onClear: (() -> Void)? = nil

    @State private var isCalendarPresented = false

    /// "2026年7月19日 周日"（zh_CN，EEE → 周日/周一…）。
    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 EEE"
        return formatter
    }()

    var body: some View {
        Button {
            isCalendarPresented = true
        } label: {
            HStack(spacing: 8) {
                LucideIcon(symbol: "calendar", size: 12)
                    .foregroundStyle(SeqraTheme.textSecondary)
                Text(Self.displayFormatter.string(from: date))
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                LucideIcon(symbol: "chevron.down", size: 12)
                    .foregroundStyle(SeqraTheme.textTertiary)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                .stroke(SeqraTheme.fieldStroke, lineWidth: 1)
        )
        .popover(isPresented: $isCalendarPresented, arrowEdge: .bottom) {
            SeqraCalendarPopover(
                selection: $date,
                onClear: onClear,
                onDone: { isCalendarPresented = false }
            )
        }
    }
}

/// 自绘日历弹层（宽 288）：
/// - 头部：`<` "2026年7月" `>` 月导航（12 semibold，按钮圆描边）；
/// - 星期行：veryShortWeekdaySymbols（日 一 二 …）按系统当前「日起始」日历排序（10 tertiary）；
/// - 日期网格 7 列：日期号 12，单元格高 32；非本月 tertiary；今天 = accent 细描边圆；
///   选中 = accent 实底白字圆角 8；hover 浅底；点选即写回并关闭；
/// - 底部快捷行：「今天」（accent 文字按钮）+「清除」（可选）。
/// 全部走 SeqraTheme token，暗色主题同样成立。
struct SeqraCalendarPopover: View {
    @Binding var selection: Date
    var onClear: (() -> Void)? = nil
    var onDone: () -> Void

    /// 与系统当前「日起始」日历保持一致（zh_CN 环境为周日起始）。
    private let calendar = Calendar.current

    /// 当前展示月份（该月 1 日 00:00）。
    @State private var displayedMonth: Date = Date()
    @State private var hoveredDay: Date? = nil

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月"
        return formatter
    }()

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, 10)

            weekdayRow
                .padding(.bottom, 4)

            dayGrid

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)
                .padding(.vertical, 10)

            footer
        }
        .padding(12)
        .frame(width: 288)
        .background(SeqraTheme.cardBackground)
        .preferredColorScheme(SeqraTheme.isDarkTheme ? .dark : .light)
        .onAppear {
            displayedMonth = monthStart(of: selection)
        }
    }

    // MARK: Header（月导航）

    private var header: some View {
        HStack {
            monthNavButton(systemName: "chevron.left") { shiftMonth(by: -1) }
            Spacer()
            Text(Self.monthFormatter.string(from: displayedMonth))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
            Spacer()
            monthNavButton(systemName: "chevron.right") { shiftMonth(by: 1) }
        }
    }

    /// 月导航按钮：24×24 圆描边。
    private func monthNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LucideIcon(symbol: systemName, size: 10)
                .foregroundStyle(SeqraTheme.textSecondary)
                .frame(width: 24, height: 24)
                .overlay(Circle().stroke(SeqraTheme.fieldStroke, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(systemName == "chevron.left" ? "上个月" : "下个月")
    }

    // MARK: 星期行

    /// 按系统 firstWeekday 旋转的星期符号（周日→周六 源数组）。
    private var orderedWeekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    private var weekdayRow: some View {
        LazyVGrid(columns: gridColumns, spacing: 0) {
            ForEach(orderedWeekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.system(size: 10))
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 20)
            }
        }
    }

    // MARK: 日期网格

    /// 当前展示月的网格日期（含前后月补位，整周填满）。
    private var gridDays: [Date] {
        let firstOfMonth = monthStart(of: displayedMonth)
        let weekday = calendar.component(.weekday, from: firstOfMonth)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -leading, to: firstOfMonth),
              let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }
        let total = ((leading + dayRange.count + 6) / 7) * 7
        return (0..<total).compactMap { calendar.date(byAdding: .day, value: $0, to: gridStart) }
    }

    private var dayGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 0) {
            ForEach(gridDays, id: \.self) { day in
                dayCell(day)
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let inMonth = calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
        let isToday = calendar.isDateInToday(day)
        let isSelected = calendar.isDate(day, inSameDayAs: selection)
        let isHovered = hoveredDay == day

        return Button {
            selection = day
            onDone()
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.system(size: 12))
                .foregroundStyle(
                    isSelected ? Color.white : (inMonth ? SeqraTheme.textPrimary : SeqraTheme.textTertiary)
                )
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                            .fill(SeqraTheme.accent)
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                            .fill(SeqraTheme.textPrimary.opacity(0.06))
                    }
                }
                .overlay {
                    if isToday && !isSelected {
                        Circle()
                            .stroke(SeqraTheme.accent, lineWidth: 1)
                            .frame(width: 24, height: 24)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredDay = hovering ? day : nil
        }
    }

    // MARK: 底部快捷行

    private var footer: some View {
        HStack {
            Button("今天") {
                selection = calendar.startOfDay(for: Date())
                onDone()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(SeqraTheme.accent)

            Spacer()

            if let onClear {
                Button("清除") {
                    onClear()
                    onDone()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(SeqraTheme.textSecondary)
            }
        }
    }

    // MARK: 月份计算

    private func monthStart(of date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    private func shiftMonth(by delta: Int) {
        displayedMonth = calendar.date(byAdding: .month, value: delta, to: displayedMonth) ?? displayedMonth
    }
}
