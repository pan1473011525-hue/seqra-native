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
            HStack {
                VStack(alignment: .leading, spacing: 4) {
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
                }
                .buttonStyle(.bordered)
            }

            TextField("工作名称", text: $title)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 12) {
                Picker("模块", selection: $module) {
                    ForEach(store.modules, id: \.self) { module in
                        Text(module).tag(module)
                    }
                }
                TextField("负责人", text: $owner)
                    .textFieldStyle(.roundedBorder)
            }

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
            }

            HStack(spacing: 12) {
                Picker("优先级", selection: $priority) {
                    ForEach(TaskPriority.allCases) { priority in
                        Text(priority.rawValue).tag(priority)
                    }
                }
                Picker("状态", selection: $status) {
                    ForEach(TaskStatus.allCases) { status in
                        Text(status.rawValue).tag(status)
                    }
                }
            }

            Picker("便签颜色", selection: $noteColor) {
                ForEach(NoteColor.allCases) { color in
                    Text(color.title).tag(color)
                }
            }

            TextEditor(text: $note)
                .frame(height: 110)
                .padding(8)
                .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))

            Button("添加排期") {
                addTask()
            }
            .buttonStyle(.borderedProminent)
            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(22)
        .frame(width: 500)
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
}
