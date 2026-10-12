import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Task detail content for the centered glass card.
struct ContextPanelView: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager

    let selectedTask: PlannerTask

    init(selectedTask: PlannerTask) {
        self.selectedTask = selectedTask
    }

    @State private var editingStep: PlannerTask?
    @State private var newStepTitle = ""
    @State private var showTrashConfirm = false
    @State private var taskPendingCompletion: PlannerTask?
    @State private var stepPendingDelete: PlannerTask?
    @GestureState private var stepDrag: StepVerticalDrag?
    @State private var stepFrames: [UUID: CGRect] = [:]

    var body: some View {
        glassTaskDetail(selectedTask)
        .foregroundStyle(SeqraTheme.textPrimary)
        .environment(\.colorScheme, theme.glassPalette.isDark ? .dark : .light)
        .sheet(item: $editingStep) { step in
            TaskStepEditSheet(step: step)
                .environmentObject(store)
                .environmentObject(appState)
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

    private func requestCompletion(_ task: PlannerTask) {
        guard task.status != .done else { return }
        if store.steps(for: task).contains(where: { $0.status != .done }) {
            taskPendingCompletion = task
        } else {
            store.setTaskStatus(taskID: task.id, status: .done)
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

    // MARK: - Shared Helpers

    private func spaceName(for task: PlannerTask) -> String? {
        guard let sid = task.spaceID else { return nil }
        return store.spaces.first(where: { $0.id == sid })?.name
    }

    private func moduleName(for task: PlannerTask) -> String? {
        guard let mid = task.spaceModuleID else { return nil }
        return store.spaceModules.first(where: { $0.id == mid })?.name
    }

    private func monthDayText(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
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
