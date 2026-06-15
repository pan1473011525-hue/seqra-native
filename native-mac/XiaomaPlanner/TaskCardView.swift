import SwiftUI

struct TaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    @State var task: PlannerTask

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Picker("优先级", selection: $task.priority) {
                    ForEach(TaskPriority.allCases) { priority in
                        Text(priority.rawValue).tag(priority)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 64)
                .tint(task.priority.foreground)
                .background(task.priority.color, in: RoundedRectangle(cornerRadius: 8))
                .onChange(of: task.priority) { _, _ in persist() }

                VStack(alignment: .leading, spacing: 7) {
                    Text(task.title)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)
                    Text("\(store.dateLabel(task.start)) / \(store.dateLabel(task.end))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()

                Button {
                    task.isDeleted ? store.restore(task) : store.moveToTrash(task)
                } label: {
                    Image(systemName: task.isDeleted ? "arrow.uturn.backward" : "delete.left")
                        .font(.headline)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("模块")
                        .fieldLabel()
                    Picker("模块", selection: $task.module) {
                        ForEach(store.modules, id: \.self) { module in
                            Text(module).tag(module)
                        }
                    }
                    .onChange(of: task.module) { _, _ in persist() }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("负责人")
                        .fieldLabel()
                    TextField("负责人", text: $task.owner)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { persist() }
                        .onChange(of: task.owner) { _, _ in persist() }
                }
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("状态")
                        .fieldLabel()
                    Picker("状态", selection: $task.status) {
                        ForEach(TaskStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                    .onChange(of: task.status) { _, _ in persist() }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("颜色")
                        .fieldLabel()
                    Picker("颜色", selection: $task.noteColor) {
                        ForEach(NoteColor.allCases) { color in
                            Text(color.title).tag(color)
                        }
                    }
                    .onChange(of: task.noteColor) { _, _ in persist() }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("▣ 便签")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)
                TextEditor(text: $task.note)
                    .font(.body.weight(.semibold))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 92, maxHeight: 92)
                    .padding(8)
                    .background(.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
                    .onChange(of: task.note) { _, _ in persist() }
            }
        }
        .padding(18)
        .frame(minHeight: 320, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(task.noteColor.accent)
                .frame(width: 5)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8))
        }
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .shadow(color: .black.opacity(0.04), radius: 18, x: 0, y: 10)
    }

    private func persist() {
        store.updateTask(task)
    }
}

private extension Text {
    func fieldLabel() -> some View {
        self
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.secondary)
    }
}
