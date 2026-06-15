import SwiftUI

struct AddTaskView: View {
    @EnvironmentObject private var store: PlannerStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var module: String
    @State private var owner = "我"
    @State private var start: Date
    @State private var end: Date
    @State private var priority: TaskPriority = .medium
    @State private var status: TaskStatus = .todo
    @State private var noteColor: NoteColor = .paper
    @State private var note = ""

    init(anchorDate: Date) {
        let startDate = anchorDate.startOfDay
        _module = State(initialValue: "内容生产")
        _start = State(initialValue: startDate)
        _end = State(initialValue: Calendar.planner.date(byAdding: .day, value: 2, to: startDate) ?? startDate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            addHeader

            VStack(alignment: .leading, spacing: 12) {
                AddTaskSectionLabel("工作")
                TextField("工作名称", text: $title)
                    .textFieldStyle(.plain)
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))

                HStack(spacing: 12) {
                    AddTaskMenuField(title: "模块", value: module) {
                        ForEach(store.modules, id: \.self) { item in
                            Button(item) { module = item }
                        }
                    }

                    AddTaskTextField(title: "负责人", text: $owner)
                }
            }
            .panelBlock()

            VStack(alignment: .leading, spacing: 12) {
                AddTaskSectionLabel("排期")
                HStack(spacing: 12) {
                    DateSelectorButton(title: "开始", date: $start)
                        .onChange(of: start) { _, newValue in
                            if end < newValue {
                                end = newValue
                            }
                        }
                    DateSelectorButton(title: "截止", date: $end)
                        .onChange(of: end) { _, newValue in
                            if newValue < start {
                                end = start
                            }
                        }
                    Spacer(minLength: 0)
                }
            }
            .panelBlock()

            VStack(alignment: .leading, spacing: 12) {
                AddTaskSectionLabel("属性")
                HStack(spacing: 12) {
                    priorityButtons

                    AddTaskMenuField(title: "状态", value: status.rawValue) {
                        ForEach(TaskStatus.allCases) { item in
                            Button(item.rawValue) { status = item }
                        }
                    }
                }

                AddTaskMenuField(title: "便签颜色", value: noteColor.title, noteColor: noteColor) {
                    ForEach(NoteColor.allCases) { item in
                        Button {
                            noteColor = item
                        } label: {
                            NoteColorMenuLabel(color: item)
                        }
                    }
                }
            }
            .panelBlock()

            VStack(alignment: .leading, spacing: 10) {
                AddTaskSectionLabel("便签")
                TextEditor(text: $note)
                    .font(.callout.weight(.semibold))
                    .scrollContentBackground(.hidden)
                    .frame(height: 104)
                    .padding(8)
                    .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
            }
            .panelBlock()

            HStack {
                Spacer()
                Button {
                    addTask()
                } label: {
                    Label("添加排期", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 560)
        .background(Color(red: 0.93, green: 0.93, blue: 0.91))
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
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))

            VStack(alignment: .leading, spacing: 3) {
                Text("新工作任务")
                    .font(.title2.weight(.bold))
                Text("快速添加")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.bordered)
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private var priorityButtons: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("优先级")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(TaskPriority.allCases) { item in
                    Button {
                        priority = item
                    } label: {
                        Text(item.rawValue)
                            .font(.callout.weight(.bold))
                            .foregroundStyle(priority == item ? item.foreground : .primary)
                            .frame(width: 42, height: 32)
                            .background(priority == item ? item.stripColor : Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.black.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            .foregroundStyle(.secondary)
    }
}

struct AddTaskTextField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            TextField(title, text: $text)
                .textFieldStyle(.plain)
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AddTaskMenuField<Content: View>: View {
    let title: String
    let value: String
    let noteColor: NoteColor?
    @ViewBuilder let content: Content

    init(title: String, value: String, noteColor: NoteColor? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.value = value
        self.noteColor = noteColor
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Menu {
                content
            } label: {
                HStack(spacing: 8) {
                    if let noteColor {
                        NoteColorSwatch(color: noteColor)
                    }
                    Text(value)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 10)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    func panelBlock() -> some View {
        self
            .padding(12)
            .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.08)))
    }
}
