import SwiftUI

/// Seqra 2.0 新建任务弹窗（v3 实测反馈重设计，与 TaskEditSheet 同一套设计语言）。
///
/// v3：替代系统 Form/Picker/DatePicker——选择器统一为 `SeqraMenuField`（Space=Space 色圆点、
/// 分支=⑂、状态=statusColor、优先级=priorityColor 语义着色），日期用自绘 `SeqraDateField`；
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
    @State private var startDate = Date().startOfDay
    @State private var endDate = Calendar.planner.date(byAdding: .day, value: 3, to: Date().startOfDay) ?? Date()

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
                Button("取消") { isPresented = false }
                    .buttonStyle(.plain)
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                    titleField
                    noteField
                    spaceAndModuleFields
                    statusAndPriorityFields
                    ownerField
                    dateFields
                }
                .padding(20)
            }
            .seqraPlainScroll()

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer：取消 次按钮 + 创建 主按钮（同高 32），与内容区间距 16（v2-13）
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(SecondaryButtonStyle(height: 32))
                Button("创建任务") {
                    createTask()
                }
                .buttonStyle(PrimaryButtonStyle(height: 32))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(minWidth: 560, idealWidth: 560, maxWidth: 620, minHeight: 560, idealHeight: 660, maxHeight: 760)
        .background(SeqraTheme.panelBackground)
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
    private var spaceAndModuleFields: some View {
        HStack(spacing: 16) {
            SeqraSheetField("Space") {
                SeqraMenuField {
                    if let space = selectedSpace {
                        SeqraDotLabel(color: spaceColor(space), text: space.name)
                    } else {
                        SeqraDotLabel(text: "暂不关联", placeholder: true)
                    }
                } content: {
                    Button { selectedSpaceID = nil } label: {
                        SeqraMenuItemLabel(text: "暂不关联", isSelected: selectedSpaceID == nil)
                    }
                    ForEach(activeSpaces) { space in
                        Button { selectedSpaceID = space.id } label: {
                            SeqraMenuItemLabel(text: space.name, dotColor: spaceColor(space), isSelected: selectedSpaceID == space.id)
                        }
                    }
                }
                .onChange(of: selectedSpaceID) {
                    selectedModuleID = nil
                }
            }

            SeqraSheetField("分支") {
                SeqraMenuField(isDisabled: selectedSpaceID == nil) {
                    if let module = selectedModule {
                        SeqraDotLabel(text: "⑂ \(module.name)")
                    } else {
                        SeqraDotLabel(text: "暂不分配", placeholder: true)
                    }
                } content: {
                    Button { selectedModuleID = nil } label: {
                        SeqraMenuItemLabel(text: "暂不分配", isSelected: selectedModuleID == nil)
                    }
                    ForEach(modulesForSelectedSpace) { module in
                        Button { selectedModuleID = module.id } label: {
                            SeqraMenuItemLabel(text: "⑂ \(module.name)", isSelected: selectedModuleID == module.id)
                        }
                    }
                }
            }
        }
    }

    /// 状态｜优先级：一行两列等宽，语义着色圆点（statusColor / priorityColor）。
    private var statusAndPriorityFields: some View {
        HStack(spacing: 16) {
            SeqraSheetField("状态") {
                SeqraMenuField {
                    SeqraDotLabel(color: SeqraTheme.statusColor(status), text: status.rawValue)
                } content: {
                    ForEach(TaskStatus.allCases) { s in
                        Button { status = s } label: {
                            SeqraMenuItemLabel(text: s.rawValue, dotColor: SeqraTheme.statusColor(s), isSelected: status == s)
                        }
                    }
                }
            }

            SeqraSheetField("优先级") {
                SeqraMenuField {
                    SeqraDotLabel(color: SeqraTheme.priorityColor(priority), text: priority.rawValue)
                } content: {
                    ForEach(TaskPriority.allCases) { p in
                        Button { priority = p } label: {
                            SeqraMenuItemLabel(text: p.rawValue, dotColor: SeqraTheme.priorityColor(p), isSelected: priority == p)
                        }
                    }
                }
            }
        }
    }

    private var ownerField: some View {
        SeqraSheetField("负责人") {
            TextField("负责人", text: $owner)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .seqraInputChrome()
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
            noteColor: .paper,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            deletedAt: nil,
            spaceID: selectedSpaceID,
            spaceModuleID: selectedModuleID,
            cycleID: nil
        )
        store.addTask(task)
        isPresented = false
    }
}
