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
    private let fieldSpacing: CGFloat = 14

    init(anchorDate: Date) {
        let startDate = anchorDate.startOfDay
        _module = State(initialValue: "内容生产")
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
                .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.black.opacity(0.12)))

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
                    AddTaskPriorityField(priority: $priority)
                }

                HStack(spacing: fieldSpacing) {
                    AddTaskMenuField(title: "模块", value: module) {
                        ForEach(store.modules, id: \.self) { item in
                            Button(item) { module = item }
                        }
                    }
                    AddTaskTextField(title: "负责人", text: $owner)
                }

                HStack(spacing: fieldSpacing) {
                    AddTaskMenuField(title: "状态", value: status.rawValue) {
                        ForEach(TaskStatus.allCases) { item in
                            Button(item.rawValue) { status = item }
                        }
                    }
                    AddTaskMenuField(title: "便签颜色", value: noteColor.title) {
                        ForEach(NoteColor.allCases) { item in
                            Button {
                                noteColor = item
                            } label: {
                                NoteColorMenuLabel(color: item)
                            }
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
                    .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
            }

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
        .padding(20)
        .frame(width: 660)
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
                Text("快速添加")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Text("新工作任务")
                    .font(.title2.weight(.bold))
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
                .fieldPill()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AddTaskMenuField<Content: View>: View {
    let title: String
    let value: String
    @ViewBuilder let content: Content

    init(title: String, value: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.value = value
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
                HStack(spacing: 6) {
                    Text(value)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .fieldPill()
            }
            .buttonStyle(.plain)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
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
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            dateSelector
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AddTaskPriorityField: View {
    @Binding var priority: TaskPriority

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("优先级")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Menu {
                ForEach(TaskPriority.allCases) { item in
                    Button {
                        priority = item
                    } label: {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(item.stripColor)
                                .frame(width: 18, height: 12)
                            Text(item.rawValue)
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(priority.stripColor)
                        .frame(width: 18, height: 12)
                    Text(priority.rawValue)
                        .font(.callout.weight(.semibold))
                    Spacer(minLength: 0)
                }
                .fieldPill()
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
