import SwiftUI

struct AddTaskView: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var module: String
    @State private var owner: String
    @State private var start: Date
    @State private var end: Date
    @State private var priority: TaskPriority = .medium
    @State private var status: TaskStatus = .todo
    @State private var noteColor: NoteColor = .paper
    @State private var note = ""
    private let fieldSpacing: CGFloat = 14

    init(anchorDate: Date) {
        let startDate = anchorDate.startOfDay
        _module = State(initialValue: AppSettings.defaultTaskModule)
        _owner = State(initialValue: AppSettings.defaultTaskOwner)
        _start = State(initialValue: startDate)
        _end = State(initialValue: Calendar.planner.date(byAdding: .day, value: 2, to: startDate) ?? startDate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            addHeader

            TextField("工作名称", text: $title)
                .textFieldStyle(.plain)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(SeqraTheme.fieldStroke))

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: fieldSpacing) {
                    AddTaskDateField(title: "开始", dateSelector: DateSelectorButton(title: "开始", date: $start, showsTitle: false)
                        .onChange(of: start) { _, newValue in
                            if end < newValue {
                                end = newValue
                            }
                        })
                    AddTaskDateField(title: "截止", dateSelector: DateSelectorButton(title: "截止", date: $end, showsTitle: false)
                        .onChange(of: end) { _, newValue in
                            if newValue < start {
                                end = start
                            }
                        })
                    SelectField(
                        title: "优先级",
                        value: priority.rawValue,
                        options: TaskPriority.allCases.map { SelectOption(title: $0.rawValue, swatch: $0.stripColor, stroke: SeqraTheme.divider, isRail: true) }
                    ) { option in
                        if let item = TaskPriority(rawValue: option.title) {
                            priority = item
                        }
                    }
                }

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "模块",
                        value: module,
                        options: store.modules.map { SelectOption(title: $0) }
                    ) { option in
                        module = option.title
                    }
                    AddTaskTextField(title: "负责人", text: $owner)
                }

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "状态",
                        value: status.rawValue,
                        options: TaskStatus.allCases.map { SelectOption(title: $0.rawValue) }
                    ) { option in
                        if let item = TaskStatus(rawValue: option.title) {
                            status = item
                        }
                    }
                    SelectField(
                        title: "便签颜色",
                        value: noteColor.title,
                        options: NoteColor.allCases.map { SelectOption(title: $0.title, swatch: $0.signal, stroke: $0.signal.opacity(0.62), isRail: false) }
                    ) { option in
                        if let item = NoteColor.allCases.first(where: { $0.title == option.title }) {
                            noteColor = item
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                AddTaskSectionLabel("便签")
                TextEditor(text: $note)
                    .font(.callout.weight(.semibold))
                    .scrollContentBackground(.hidden)
                    .frame(height: 104)
                    .padding(8)
                    .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
            }

            HStack {
                Spacer()
                Button {
                    dismissTextInputFocus()
                    addTask()
                } label: {
                    Text("添加排期")
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 660)
        .background(
            SeqraTheme.sidebarBackground
                .onTapGesture {
                    dismissTextInputFocus()
                }
        )
        .onAppear {
            if !store.modules.contains(module) {
                module = store.modules.first ?? "内容生产"
            }
        }
    }

    private func addTask() {
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTitle.isEmpty else { return }

        let task = PlannerTask(
            id: UUID(),
            title: normalizedTitle,
            module: module,
            owner: owner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "我" : owner,
            start: start.startOfDay,
            end: max(end.startOfDay, start.startOfDay),
            order: Double((store.tasks.count + 1) * 10),
            priority: priority,
            status: status,
            noteColor: noteColor,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            deletedAt: nil
        )
        store.addTask(task)
        dismiss()
    }

    private var addHeader: some View {
        HStack(spacing: 12) {
            Image("SidebarIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))

            VStack(alignment: .leading, spacing: 3) {
                Text("快速添加")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                Text("新工作任务")
                    .font(.title2.weight(.bold))
            }

            Spacer()

            Button {
                dismissTextInputFocus()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 8))
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}

struct AddTaskSectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(SeqraTheme.secondaryText)
    }
}

struct AddTaskTextField: View {
    let title: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraTheme.secondaryText)
            TextField(title, text: $text)
                .textFieldStyle(.plain)
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .fieldPill(
                    height: .plannerFieldHeight,
                    width: nil,
                    background: isFocused ? Color.white.opacity(0.12) : .clear,
                    stroke: isFocused ? PlannerGlass.accent.opacity(0.18) : .clear
                )
                .focused($isFocused)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AddTaskDateField<Content: View>: View {
    let title: String
    let dateSelector: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .fieldLabel()
            dateSelector
                .frame(maxWidth: .infinity, minHeight: .plannerFieldHeight, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EditTaskView: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    let original: PlannerTask
    @State private var title: String
    @State private var module: String
    @State private var owner: String
    @State private var start: Date
    @State private var end: Date
    @State private var priority: TaskPriority
    @State private var status: TaskStatus
    @State private var noteColor: NoteColor
    @State private var note: String
    @State private var isConfirmingApply = false
    private let fieldSpacing: CGFloat = 14

    init(task: PlannerTask) {
        original = task
        _title = State(initialValue: task.title)
        _module = State(initialValue: task.module)
        _owner = State(initialValue: task.owner)
        _start = State(initialValue: task.start)
        _end = State(initialValue: task.end)
        _priority = State(initialValue: task.priority)
        _status = State(initialValue: task.status)
        _noteColor = State(initialValue: task.noteColor)
        _note = State(initialValue: task.note)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            editHeader

            TextField("工作名称", text: $title)
                .textFieldStyle(.plain)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(SeqraTheme.fieldStroke))

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: fieldSpacing) {
                    AddTaskDateField(title: "开始", dateSelector: DateSelectorButton(title: "开始", date: $start, showsTitle: false)
                        .onChange(of: start) { _, newValue in
                            if end < newValue {
                                end = newValue
                            }
                        })
                    AddTaskDateField(title: "截止", dateSelector: DateSelectorButton(title: "截止", date: $end, showsTitle: false)
                        .onChange(of: end) { _, newValue in
                            if newValue < start {
                                end = start
                            }
                        })
                    SelectField(
                        title: "优先级",
                        value: priority.rawValue,
                        options: TaskPriority.allCases.map { SelectOption(title: $0.rawValue, swatch: $0.stripColor, stroke: SeqraTheme.divider, isRail: true) }
                    ) { option in
                        if let item = TaskPriority(rawValue: option.title) {
                            priority = item
                        }
                    }
                }

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "模块",
                        value: module,
                        options: store.modules.map { SelectOption(title: $0) }
                    ) { option in
                        module = option.title
                    }
                    AddTaskTextField(title: "负责人", text: $owner)
                }

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "状态",
                        value: status.rawValue,
                        options: TaskStatus.allCases.map { SelectOption(title: $0.rawValue) }
                    ) { option in
                        if let item = TaskStatus(rawValue: option.title) {
                            status = item
                        }
                    }
                    SelectField(
                        title: "便签颜色",
                        value: noteColor.title,
                        options: NoteColor.allCases.map { SelectOption(title: $0.title, swatch: $0.signal, stroke: $0.signal.opacity(0.62), isRail: false) }
                    ) { option in
                        if let item = NoteColor.allCases.first(where: { $0.title == option.title }) {
                            noteColor = item
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                AddTaskSectionLabel("便签")
                TextEditor(text: $note)
                    .font(.callout.weight(.semibold))
                    .scrollContentBackground(.hidden)
                    .frame(height: 104)
                    .padding(8)
                    .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
            }

            HStack {
                Spacer()
                Button("取消") {
                    dismissTextInputFocus()
                    dismiss()
                }
                .buttonStyle(FlatGlassTextButtonStyle())

                Button {
                    dismissTextInputFocus()
                    isConfirmingApply = true
                } label: {
                    Text("确认修改")
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 660)
        .background(
            SeqraTheme.sidebarBackground
                .onTapGesture {
                    dismissTextInputFocus()
                }
        )
        .onAppear {
            if !store.modules.contains(module) {
                module = store.modules.first ?? "内容生产"
            }
        }
        .alert("确认修改？", isPresented: $isConfirmingApply) {
            Button("取消", role: .cancel) {}
            Button("确认修改") {
                applyChanges()
            }
        } message: {
            Text("修改会写入当前任务便签。关闭弹窗或点击取消不会保存本次编辑。")
        }
    }

    private var editHeader: some View {
        HStack(spacing: 12) {
            Image("SidebarIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))

            VStack(alignment: .leading, spacing: 3) {
                Text("任务编辑")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                Text("修改工作任务")
                    .font(.title2.weight(.bold))
            }

            Spacer()

            Button {
                dismissTextInputFocus()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 8))
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func applyChanges() {
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTitle.isEmpty else { return }

        var updated = original
        updated.title = normalizedTitle
        updated.module = module
        updated.owner = owner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "我" : owner
        updated.start = start.startOfDay
        updated.end = max(end.startOfDay, start.startOfDay)
        updated.priority = priority
        updated.status = status
        updated.noteColor = noteColor
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateTask(updated)
        dismiss()
    }
}

private extension View {
    func panelBlock() -> some View {
        self
            .padding(12)
            .background(SeqraTheme.controlFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))
    }
}
