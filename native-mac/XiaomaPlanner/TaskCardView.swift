import SwiftUI

struct TaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    let sourceTask: PlannerTask
    @State private var task: PlannerTask
    let onEdit: (PlannerTask) -> Void
    @State private var isPriorityPickerPresented = false
    @State private var isConfirmingPermanentDelete = false
    @State private var isOwnerEditing = false
    @FocusState private var isOwnerFocused: Bool
    private let fieldSpacing: CGFloat = 14

    init(task: PlannerTask, onEdit: @escaping (PlannerTask) -> Void = { _ in }) {
        self.sourceTask = task
        _task = State(initialValue: task)
        self.onEdit = onEdit
    }

    var body: some View {
        ZStack(alignment: .leading) {
            priorityStripFill
            priorityStripHitArea

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(task.title)
                            .font(.headline.weight(.bold))
                            .lineLimit(2)
                        Text("\(store.dateLabel(task.start)) / \(store.dateLabel(task.end))")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    cardActions
                }

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "模块",
                        value: task.module,
                        options: store.modules.map { SelectOption(title: $0) }
                    ) { module in
                        task.module = module.title
                        persist()
                    }

                    FieldColumn(title: "负责人") {
                        ownerField
                    }
                }

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "状态",
                        value: task.status.rawValue,
                        options: TaskStatus.allCases.map { SelectOption(title: $0.rawValue) }
                    ) { option in
                        if let status = TaskStatus(rawValue: option.title) {
                            task.status = status
                            persist()
                        }
                    }

                    SelectField(
                        title: "颜色",
                        value: task.noteColor.title,
                        options: NoteColor.allCases.map { SelectOption(title: $0.title, swatch: $0.background, stroke: $0.accent) }
                    ) { option in
                        if let color = NoteColor.allCases.first(where: { $0.title == option.title }) {
                            task.noteColor = color
                            persist()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("▣ 便签")
                        .font(.callout.weight(.bold))
                        .foregroundStyle(.secondary)
                    TextEditor(text: $task.note)
                        .font(.body.weight(.semibold))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 70, maxHeight: 70)
                        .padding(8)
                        .background(.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
                        .onChange(of: task.note) { _, _ in persist() }
                }
            }
            .padding(.vertical, 12)
            .padding(.leading, 22)
            .padding(.trailing, 12)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            finishOwnerEditing()
        }
        .onChange(of: sourceTask) { _, newValue in
            task = newValue
            isOwnerEditing = false
            isOwnerFocused = false
        }
        .frame(minHeight: 224, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .shadow(color: .black.opacity(0.035), radius: 10, x: 0, y: 6)
        .alert("彻底删除任务？", isPresented: $isConfirmingPermanentDelete) {
            Button("取消", role: .cancel) {}
            Button("彻底删除", role: .destructive) {
                store.permanentlyDelete(task)
            }
        } message: {
            Text("此操作会永久删除“\(task.title)”，无法从回收站恢复。")
        }
    }

    private func persist() {
        store.updateTask(task)
    }

    @ViewBuilder
    private var ownerField: some View {
        if isOwnerEditing {
            TextField("负责人", text: $task.owner)
                .textFieldStyle(.plain)
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .fieldPill(
                    height: .plannerFieldHeight,
                    background: ownerFieldBackground,
                    stroke: ownerFieldStroke
                )
                .focused($isOwnerFocused)
                .onSubmit {
                    finishOwnerEditing()
                }
                .onChange(of: task.owner) { _, _ in persist() }
                .onChange(of: isOwnerFocused) { _, focused in
                    if !focused {
                        finishOwnerEditing()
                    }
                }
        } else {
            Button {
                isOwnerEditing = true
                DispatchQueue.main.async {
                    isOwnerFocused = true
                }
            } label: {
                Text(task.owner.isEmpty ? "我" : task.owner)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .fieldPill(
                        height: .plannerFieldHeight,
                        background: ownerFieldBackground,
                        stroke: ownerFieldStroke
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private func finishOwnerEditing() {
        persist()
        isOwnerFocused = false
        isOwnerEditing = false
    }

    private var ownerFieldBackground: Color {
        isOwnerFocused ? .white : Color.black.opacity(0.045)
    }

    private var ownerFieldStroke: Color {
        isOwnerFocused ? Color.accentColor.opacity(0.65) : Color.black.opacity(0.075)
    }

    @ViewBuilder
    private var cardActions: some View {
        HStack(spacing: 6) {
            if task.isDeleted {
                Button {
                    store.restore(task)
                    task.deletedAt = nil
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.headline)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .help("恢复任务")

                Button {
                    isConfirmingPermanentDelete = true
                } label: {
                    Image(systemName: "trash")
                        .font(.headline)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .help("彻底删除")
            } else {
                Button {
                    onEdit(task)
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.headline)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .help("编辑任务")

                Button {
                    store.moveToTrash(task)
                    task.deletedAt = Date().startOfDay
                } label: {
                    Image(systemName: "delete.left")
                        .font(.headline)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .help("移入回收站")
            }
        }
    }

    private var priorityStripFill: some View {
        Rectangle()
            .fill(task.priority.stripColor)
            .frame(width: 10)
            .frame(maxHeight: .infinity)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8))
    }

    private var priorityStripHitArea: some View {
        Button {
            isPriorityPickerPresented.toggle()
        } label: {
            Color.clear
                .frame(width: 36)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .help("优先级：\(task.priority.rawValue)")
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPriorityPickerPresented, arrowEdge: .leading) {
            VStack(spacing: 6) {
                ForEach(TaskPriority.allCases) { priority in
                    Button {
                        task.priority = priority
                        persist()
                        isPriorityPickerPresented = false
                    } label: {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(priority.stripColor)
                            .frame(width: 132, height: 26)
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.black.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
    }
}

extension Text {
    func fieldLabel() -> some View {
        self
            .font(.callout.weight(.bold))
            .foregroundStyle(.secondary)
    }
}

struct FieldColumn<Content: View>: View {
    let title: String
    var width: CGFloat? = nil
    @ViewBuilder let content: Content

    init(title: String, width: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.width = width
        self.content = content()
    }

    var body: some View {
        let column = VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .fieldLabel()
            content
        }

        if let width {
            column.frame(width: width, alignment: .leading)
        } else {
            column.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct SelectOption: Identifiable {
    let id = UUID()
    let title: String
    var swatch: Color?
    var stroke: Color?
    var isRail = false
}

struct SelectField: View {
    let title: String
    let value: String
    var width: CGFloat? = nil
    let options: [SelectOption]
    let onSelect: (SelectOption) -> Void
    @State private var isPresented = false

    var body: some View {
        FieldColumn(title: title, width: width) {
            Button {
                isPresented.toggle()
            } label: {
                SelectFieldLabel(
                    value: compactValue(value),
                    railColor: options.first(where: { $0.title == value && $0.isRail })?.swatch,
                    width: width
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(options) { option in
                        Button {
                            onSelect(option)
                            isPresented = false
                        } label: {
                            SelectOptionRow(option: option)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
            }
        }
    }

    private func compactValue(_ raw: String) -> String {
        if raw.count > 5 {
            let prefix = raw.prefix(5)
            return "\(prefix)..."
        }
        return raw
    }
}

struct SelectOptionRow: View {
    let option: SelectOption

    var body: some View {
        if let swatch = option.swatch {
            HStack(spacing: 12) {
                HStack {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: option.isRail ? 5 : 4)
                        .fill(swatch)
                        .frame(width: option.isRail ? 132 : 88, height: option.isRail ? 26 : 22)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(option.stroke ?? Color.black.opacity(0.12), lineWidth: 1.5))
                }
                .frame(width: option.isRail ? 142 : 104)

                Text(option.title)
                    .font(.body.weight(.semibold))
                    .frame(width: 82, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .frame(width: option.isRail ? 246 : 218, height: 42, alignment: .center)
            .contentShape(Rectangle())
        } else {
            Text(option.title)
                .font(.body.weight(.semibold))
                .frame(width: 160, height: 38, alignment: .center)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
        }
    }
}

struct SelectFieldLabel: View {
    let value: String
    let railColor: Color?
    let width: CGFloat?

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.075))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))

            if let railColor {
                Rectangle()
                    .fill(railColor)
                    .frame(width: 12)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8))
            }

            Text(value)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.leading, railColor == nil ? 0 : 12)
                .padding(.horizontal, 12)
        }
        .frame(width: width, height: .plannerFieldHeight)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

extension View {
    func fieldPill(height: CGFloat = .plannerFieldHeight, width: CGFloat? = nil, background: Color = Color.black.opacity(0.075), stroke: Color = Color.black.opacity(0.10)) -> some View {
        self
            .padding(.horizontal, 12)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .center)
            .background(background, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(stroke))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

extension CGFloat {
    static let plannerFieldHeight: CGFloat = 40
}

struct NoteColorSwatch: View {
    let color: NoteColor

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(color.background)
            .frame(width: 14, height: 14)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(color.accent, lineWidth: 1.5))
    }
}

struct NoteColorMenuLabel: View {
    let color: NoteColor

    var body: some View {
        HStack(spacing: 8) {
            NoteColorSwatch(color: color)
            Text(color.title)
        }
    }
}
