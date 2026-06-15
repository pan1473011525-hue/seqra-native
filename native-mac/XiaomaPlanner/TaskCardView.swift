import SwiftUI

struct TaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    @State var task: PlannerTask
    @FocusState private var isOwnerFocused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            priorityStripFill
            priorityStripHitArea

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title)
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                        Text("\(store.dateLabel(task.start)) / \(store.dateLabel(task.end))")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    Button {
                        task.isDeleted ? store.restore(task) : store.moveToTrash(task)
                    } label: {
                        Image(systemName: task.isDeleted ? "arrow.uturn.backward" : "delete.left")
                            .font(.headline)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.bordered)
                }

                HStack(spacing: 12) {
                    CardMenuField(title: "模块", value: task.module, minWidth: 156) {
                        ForEach(store.modules, id: \.self) { module in
                            Button(module) {
                                task.module = module
                                persist()
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("负责人")
                            .fieldLabel()
                        TextField("负责人", text: $task.owner)
                            .textFieldStyle(.plain)
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .focused($isOwnerFocused)
                            .background(ownerFieldBackground, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(ownerFieldStroke))
                            .onSubmit { persist() }
                            .onChange(of: task.owner) { _, _ in persist() }
                    }
                }

                HStack(spacing: 12) {
                    CardMenuField(title: "状态", value: task.status.rawValue, minWidth: 156) {
                        ForEach(TaskStatus.allCases) { status in
                            Button(status.rawValue) {
                                task.status = status
                                persist()
                            }
                        }
                    }

                    CardMenuField(title: "颜色", value: task.noteColor.title, minWidth: 156) {
                        ForEach(NoteColor.allCases) { color in
                            Button(color.title) {
                                task.noteColor = color
                                persist()
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("▣ 便签")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    TextEditor(text: $task.note)
                        .font(.callout.weight(.semibold))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 70, maxHeight: 70)
                        .padding(8)
                        .background(.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
                        .onChange(of: task.note) { _, _ in persist() }
                }
            }
            .padding(.vertical, 14)
            .padding(.leading, 24)
            .padding(.trailing, 14)
        }
        .frame(minHeight: 230, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .shadow(color: .black.opacity(0.04), radius: 18, x: 0, y: 10)
    }

    private func persist() {
        store.updateTask(task)
    }

    private var ownerFieldBackground: Color {
        isOwnerFocused ? .white : .white.opacity(0.46)
    }

    private var ownerFieldStroke: Color {
        isOwnerFocused ? Color.accentColor.opacity(0.65) : Color.black.opacity(0.08)
    }

    private var priorityStripFill: some View {
        Rectangle()
            .fill(task.priority.stripColor)
            .frame(width: 8)
            .frame(maxHeight: .infinity)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8))
    }

    private var priorityStripHitArea: some View {
        Menu {
            ForEach(TaskPriority.allCases) { priority in
                Button(priority.rawValue) {
                    task.priority = priority
                    persist()
                }
            }
        } label: {
            Color.clear
                .frame(width: 22)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .help("优先级：\(task.priority.rawValue)")
        }
        .buttonStyle(.plain)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }
}

private extension Text {
    func fieldLabel() -> some View {
        self
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.secondary)
    }
}

struct CardMenuField<Content: View>: View {
    let title: String
    let value: String
    let minWidth: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Menu {
                content
            } label: {
                HStack(spacing: 8) {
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
                .frame(minWidth: minWidth, maxWidth: .infinity, minHeight: 34)
                .background(.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
