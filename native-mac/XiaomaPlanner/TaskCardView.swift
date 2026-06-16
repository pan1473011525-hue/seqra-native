import SwiftUI

struct TaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    @State var task: PlannerTask
    @FocusState private var isOwnerFocused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            priorityStripFill
            priorityStripHitArea

            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title)
                            .font(.title3.weight(.bold))
                            .lineLimit(2)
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
                            .onSubmit {
                                persist()
                                isOwnerFocused = false
                            }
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
                            Button {
                                task.noteColor = color
                                persist()
                            } label: {
                                NoteColorMenuLabel(color: color)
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
                        .frame(minHeight: 88, maxHeight: 88)
                        .padding(8)
                        .background(.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
                        .onChange(of: task.note) { _, _ in persist() }
                }
            }
            .padding(.vertical, 16)
            .padding(.leading, 26)
            .padding(.trailing, 16)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            isOwnerFocused = false
        }
        .frame(minHeight: 270, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .shadow(color: .black.opacity(0.04), radius: 18, x: 0, y: 10)
    }

    private func persist() {
        store.updateTask(task)
    }

    private var ownerFieldBackground: Color {
        isOwnerFocused ? .white : Color.black.opacity(0.045)
    }

    private var ownerFieldStroke: Color {
        isOwnerFocused ? Color.accentColor.opacity(0.65) : Color.black.opacity(0.075)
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
                Button {
                    task.priority = priority
                    persist()
                } label: {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(priority.stripColor)
                        .frame(width: 64, height: 20)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.black.opacity(0.10)))
                }
            }
        } label: {
            Color.clear
                .frame(width: 34)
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

    init(title: String, value: String, minWidth: CGFloat, @ViewBuilder content: () -> Content) {
        self.title = title
        self.value = value
        self.minWidth = minWidth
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
                HStack {
                    Text(value)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10)
                .padding(.trailing, 10)
                .frame(minWidth: minWidth, maxWidth: .infinity, minHeight: 34)
                .background(Color.black.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.075)))
            }
            .buttonStyle(.plain)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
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
