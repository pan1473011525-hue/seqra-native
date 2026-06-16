import SwiftUI

struct TaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    @State var task: PlannerTask
    @FocusState private var isOwnerFocused: Bool
    private let fieldSpacing: CGFloat = 14

    var body: some View {
        ZStack(alignment: .leading) {
            priorityStripFill
            priorityStripHitArea

            VStack(alignment: .leading, spacing: 11) {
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

                    Button {
                        task.isDeleted ? store.restore(task) : store.moveToTrash(task)
                    } label: {
                        Image(systemName: task.isDeleted ? "arrow.uturn.backward" : "delete.left")
                            .font(.headline)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.bordered)
                }

                HStack(spacing: fieldSpacing) {
                    CardMenuField(title: "模块", value: task.module) {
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
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .focused($isOwnerFocused)
                            .background(ownerFieldBackground, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(ownerFieldStroke))
                            .onSubmit {
                                persist()
                                isOwnerFocused = false
                            }
                            .onChange(of: task.owner) { _, _ in persist() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: fieldSpacing) {
                    CardMenuField(title: "状态", value: task.status.rawValue) {
                        ForEach(TaskStatus.allCases) { status in
                            Button(status.rawValue) {
                                task.status = status
                                persist()
                            }
                        }
                    }

                    CardMenuField(title: "颜色", value: task.noteColor.title) {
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
                        .frame(minHeight: 72, maxHeight: 72)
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
        .contentShape(Rectangle())
        .onTapGesture {
            isOwnerFocused = false
        }
        .frame(minHeight: 232, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .shadow(color: .black.opacity(0.035), radius: 10, x: 0, y: 6)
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
            .frame(width: 10)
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
                .frame(width: 30)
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

extension View {
    func fieldPill(height: CGFloat = 36) -> some View {
        self
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.black.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 8))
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
