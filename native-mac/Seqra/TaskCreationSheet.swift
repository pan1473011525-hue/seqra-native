import SwiftUI

/// Seqra 2.0 新建任务弹窗（v3 实测反馈重设计，与 TaskEditSheet 同一套设计语言）。
///
/// v3：替代系统 Form/Picker/DatePicker——选择器统一为 `SeqraMenuField`（Space=Space 色圆点、
/// 分支=git-branch、状态=statusColor、优先级=priorityColor 语义着色），日期用自绘 `SeqraDateField`；
/// Space｜分支、状态｜优先级、开始｜截止 三行两列等宽网格。
/// 私有组件（SeqraSheetField / seqraInputChrome / SeqraDotLabel / SeqraMenuField /
/// SeqraDateField）定义在 TaskEditSheet.swift，本文件直接复用。
///
/// 默认值逻辑保留：状态 待开始 / 优先级 中 / 开始 今天 / 截止 今天+3 天 /
/// 负责人 AppSettings.defaultTaskOwner / Space 取当前选中 Space。
struct TaskCreationSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @Binding var isPresented: Bool

    @State private var title = ""
    @State private var note = ""
    @State private var selectedSpaceID: UUID? = nil
    @State private var selectedModuleID: UUID? = nil
    @State private var status: TaskStatus = .todo
    @State private var priority: TaskPriority = .medium
    @State private var owner: String = AppSettings.defaultTaskOwner
    @State private var noteColor: NoteColor = .paper
    @State private var startDate = Date().startOfDay
    @State private var endDate = Calendar.planner.date(byAdding: .day, value: 3, to: Date().startOfDay) ?? Date()
    /// 低频行内新建态：点菜单底部「新建空间…/新建分支…」后字段原位变输入框。
    @State private var isCreatingSpace = false
    @State private var newSpaceName = ""
    @State private var isCreatingBranch = false
    @State private var newBranchName = ""
    @FocusState private var focusedInlineInput: InlineInput?
    private enum InlineInput { case space, branch }

    init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("新建任务")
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

            // Footer：取消 次按钮 + 创建 主按钮（同高 34，与框体同高），与内容区间距 16（v4）
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(SecondaryButtonStyle(height: 34))
                Button("创建任务") {
                    createTask()
                }
                .buttonStyle(PrimaryButtonStyle(height: 34))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
        .frame(minWidth: 680, idealWidth: 680, maxWidth: 680, minHeight: 620, idealHeight: 680, maxHeight: 720)
        .background(SeqraTheme.panelBackground.opacity(0.88))
        .modifier(GlassSheetSurface())
        // 截止 ≥ 开始：实时联动（创建时仍做最终钳制，双保险）
        .onChange(of: startDate) { _, newValue in
            if endDate < newValue { endDate = newValue }
        }
        .onChange(of: endDate) { _, newValue in
            if newValue < startDate { endDate = startDate }
        }
        .onAppear {
            selectedSpaceID = appState.selectedSpaceID ?? store.currentSpaceID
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

    /// Space｜分支：一行两列等宽。Space 含"暂不关联"；分支随 Space 联动（未选 Space 时禁用，仅"暂不分配"）。
    /// 菜单底部有低频「新建空间…/新建分支…」入口，点击后字段原位变为行内输入框，
    /// 回车创建并自动选中，× 或 Esc 取消——不增加常驻 UI，也不打断新建任务主流程。
    private var spaceAndModuleFields: some View {
        HStack(spacing: 16) {
            SeqraSheetField("空间") {
                if isCreatingSpace {
                    inlineCreateInput(
                        placeholder: "输入新空间名称，回车创建",
                        text: $newSpaceName,
                        focus: .space,
                        onCommit: commitNewSpace,
                        onCancel: { isCreatingSpace = false; newSpaceName = "" }
                    )
                } else {
                    SeqraMenuField(items: spaceMenuItems) {
                        if let space = selectedSpace {
                            SeqraDotLabel(color: spaceColor(space), text: space.name)
                        } else {
                            SeqraDotLabel(text: "暂不关联", placeholder: true)
                        }
                    }
                    .onChange(of: selectedSpaceID) {
                        selectedModuleID = nil
                        isCreatingBranch = false
                        newBranchName = ""
                    }
                }
            }

            SeqraSheetField("分支") {
                if isCreatingBranch {
                    inlineCreateInput(
                        placeholder: "输入新分支名称，回车创建",
                        text: $newBranchName,
                        focus: .branch,
                        onCommit: commitNewBranch,
                        onCancel: { isCreatingBranch = false; newBranchName = "" }
                    )
                } else {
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
    }

    /// 行内新建输入框：chrome 与菜单字段完全一致（高 34），右侧 × 取消；
    /// 回车提交、Esc 取消，出现时自动聚焦。
    private func inlineCreateInput(
        placeholder: String,
        text: Binding<String>,
        focus: InlineInput,
        onCommit: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 4) {
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($focusedInlineInput, equals: focus)
                .onSubmit(onCommit)
                .onExitCommand(perform: onCancel)
            Button(action: onCancel) {
                LucideIcon(symbol: "xmark", size: 10)
                    .foregroundStyle(SeqraTheme.textTertiary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(focus == .space ? "取消新建空间" : "取消新建分支")
        }
        .seqraInputChrome()
        .onAppear { focusedInlineInput = focus }
    }

    private func commitNewSpace() {
        let name = newSpaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        isCreatingSpace = false
        newSpaceName = ""
        guard !name.isEmpty, let space = store.addSpace(name: name) else { return }
        selectedSpaceID = space.id
    }

    private func commitNewBranch() {
        let name = newBranchName.trimmingCharacters(in: .whitespacesAndNewlines)
        let spaceID = selectedSpaceID
        isCreatingBranch = false
        newBranchName = ""
        guard !name.isEmpty, let spaceID, let module = store.addSpaceModule(name: name, to: spaceID) else { return }
        selectedModuleID = module.id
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
        return store.spaceModules.filter { $0.spaceID == sid && $0.deletedAt == nil }
    }

    // MARK: 菜单选项（v4：Button + popover 数据源）

    private var spaceMenuItems: [SeqraMenuItem] {
        [SeqraMenuItem(text: "暂不关联", isSelected: selectedSpaceID == nil) { selectedSpaceID = nil }]
        + activeSpaces.map { space in
            SeqraMenuItem(text: space.name, dotColor: spaceColor(space), isSelected: selectedSpaceID == space.id) {
                selectedSpaceID = space.id
            }
        }
        + [SeqraMenuItem(text: "新建空间…", isFooterAction: true) { isCreatingSpace = true }]
    }

    private var moduleMenuItems: [SeqraMenuItem] {
        [SeqraMenuItem(text: "暂不分配", isSelected: selectedModuleID == nil) { selectedModuleID = nil }]
        + modulesForSelectedSpace.map { module in
            SeqraMenuItem(text: module.name, icon: "arrow.triangle.branch", isSelected: selectedModuleID == module.id) {
                selectedModuleID = module.id
            }
        }
        + [SeqraMenuItem(text: "新建分支…", isFooterAction: true) { isCreatingBranch = true }]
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

    // MARK: - Create

    private func createTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let trimmedOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        let task = PlannerTask(
            id: UUID(),
            title: trimmed,
            owner: trimmedOwner.isEmpty ? AppSettings.defaultTaskOwner : trimmedOwner,
            start: startDate.startOfDay,
            end: max(endDate.startOfDay, startDate.startOfDay),
            order: Double((store.tasks.count + 1) * 10),
            priority: priority,
            status: status,
            noteColor: noteColor,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            deletedAt: nil,
            spaceID: selectedSpaceID,
            spaceModuleID: selectedModuleID,
            cycleID: nil
        )
        if store.addTask(task) { isPresented = false }
    }
}
