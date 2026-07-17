import SwiftUI

/// Seqra 2.0 任务编辑弹窗（spec §2.8）— 替代 1.x EditTaskView。
///
/// 可编辑：标题 / 备注 / 状态 / 优先级 / 负责人 / 起止日期 /
/// Space（含"暂不关联"）/ 分支（随 Space 联动过滤，含"暂不分配"）/ 周期关联（含"不关联"）。
/// 保存走 store.updateTask；UI 用原生 Picker + Form 风格排版，视觉按规范 token。
struct TaskEditSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    let task: PlannerTask

    @State private var title: String
    @State private var note: String
    @State private var status: TaskStatus
    @State private var priority: TaskPriority
    @State private var owner: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var selectedSpaceID: UUID?
    @State private var selectedModuleID: UUID?
    @State private var selectedCycleID: UUID?

    init(task: PlannerTask) {
        self.task = task
        _title = State(initialValue: task.title)
        _note = State(initialValue: task.note)
        _status = State(initialValue: task.status)
        _priority = State(initialValue: task.priority)
        _owner = State(initialValue: task.owner)
        _startDate = State(initialValue: task.start)
        _endDate = State(initialValue: task.end)
        _selectedSpaceID = State(initialValue: task.spaceID)
        _selectedModuleID = State(initialValue: task.spaceModuleID)
        _selectedCycleID = State(initialValue: task.cycleID)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("编辑任务")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                    titleField
                    noteField
                    spaceField
                    moduleField
                    cycleField
                    statusAndPriorityFields
                    ownerField
                    dateFields
                }
                .padding(24)
            }

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer
            HStack {
                Spacer()
                Button("保存修改") {
                    saveChanges()
                }
                .buttonStyle(PrimaryButtonStyle(height: 30))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 520, height: 660)
        .background(SeqraTheme.panelBackground)
    }

    // MARK: - Fields

    private var titleField: some View {
        fieldContainer("标题") {
            TextField("输入任务标题", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(10)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
        }
    }

    private var noteField: some View {
        fieldContainer("备注") {
            TextEditor(text: $note)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .frame(height: 64)
                .padding(6)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
        }
    }

    /// Space：含"暂不关联"；变更时分支联动过滤（不在新 Space 下的分支被清空）。
    private var spaceField: some View {
        fieldContainer("Space") {
            Picker("Space", selection: $selectedSpaceID) {
                Text("暂不关联").tag(nil as UUID?)
                ForEach(store.spaces.filter { $0.deletedAt == nil }) { space in
                    Text(space.name).tag(space.id as UUID?)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .onChange(of: selectedSpaceID) { _, _ in
                if let mid = selectedModuleID,
                   !modulesForSelectedSpace.contains(where: { $0.id == mid }) {
                    selectedModuleID = nil
                }
            }
        }
    }

    /// 分支：随 Space 联动过滤，含"暂不分配"；未选 Space 时只有"暂不分配"。
    private var moduleField: some View {
        fieldContainer("分支") {
            Picker("分支", selection: $selectedModuleID) {
                Text("暂不分配").tag(nil as UUID?)
                ForEach(modulesForSelectedSpace) { module in
                    Text(module.name).tag(module.id as UUID?)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .disabled(selectedSpaceID == nil)
        }
    }

    /// 周期关联：列出 store.cycles 选项 + "不关联"。
    private var cycleField: some View {
        fieldContainer("周期") {
            Picker("周期", selection: $selectedCycleID) {
                Text("不关联").tag(nil as UUID?)
                ForEach(store.cycles) { cycle in
                    Text(cycleLabel(cycle)).tag(cycle.id as UUID?)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
    }

    private var statusAndPriorityFields: some View {
        HStack(spacing: 16) {
            fieldContainer("状态") {
                Picker("状态", selection: $status) {
                    ForEach(TaskStatus.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            fieldContainer("优先级") {
                Picker("优先级", selection: $priority) {
                    ForEach(TaskPriority.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
        }
    }

    private var ownerField: some View {
        fieldContainer("负责人") {
            TextField("负责人", text: $owner)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(10)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
        }
    }

    private var dateFields: some View {
        HStack(spacing: 16) {
            fieldContainer("开始日期") {
                DatePicker("", selection: $startDate, displayedComponents: .date)
                    .labelsHidden()
            }
            fieldContainer("截止日期") {
                DatePicker("", selection: $endDate, displayedComponents: .date)
                    .labelsHidden()
            }
        }
    }

    /// Form 风格字段容器：label(12 semibold) + 内容。
    private func fieldContainer<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SeqraTheme.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Data

    private var modulesForSelectedSpace: [SpaceModuleRecord] {
        guard let sid = selectedSpaceID else { return [] }
        return store.spaceModules
            .filter { $0.spaceID == sid && $0.deletedAt == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    private func cycleLabel(_ cycle: CycleRecord) -> String {
        let start = store.shortDateLabel(cycle.startDate)
        let end = store.shortDateLabel(cycle.endDate)
        let type = cycle.type == "week" ? "周" : cycle.type == "month" ? "月" : cycle.type
        return "\(type) (\(start) — \(end))"
    }

    // MARK: - Save

    private func saveChanges() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        var updated = task
        updated.title = trimmedTitle
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.status = status
        updated.priority = priority
        let trimmedOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.owner = trimmedOwner.isEmpty ? "我" : trimmedOwner
        updated.start = startDate.startOfDay
        updated.end = max(endDate.startOfDay, startDate.startOfDay)
        updated.spaceID = selectedSpaceID
        updated.spaceModuleID = selectedSpaceID == nil ? nil : selectedModuleID
        updated.cycleID = selectedCycleID

        store.updateTask(updated)
        dismiss()
    }
}
