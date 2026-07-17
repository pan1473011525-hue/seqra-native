import SwiftUI

/// Seqra 2.0 新建任务弹窗（v2-9/13：min 宽 540、padding 20、内容滚动防裁切、
/// 底部 取消次按钮 + 创建主按钮）。视觉统一 2.0 token：标签 11 semibold secondary、
/// 输入框 fieldBackground/fieldStroke radius 8、Picker 统一 .menu。
struct TaskCreationSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @Binding var isPresented: Bool

    @State private var title = ""
    @State private var note = ""
    @State private var selectedSpaceID: UUID? = nil
    @State private var selectedModuleID: UUID? = nil
    @State private var status: TaskStatus = .todo
    @State private var priority: TaskPriority = .medium
    @State private var startDate = Date().startOfDay
    @State private var endDate = Calendar.planner.date(byAdding: .day, value: 3, to: Date().startOfDay) ?? Date()

    init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("新建任务")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(.plain)
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: SeqraTheme.spacing16) {
                    // Title
                    fieldContainer("标题") {
                        TextField("输入任务标题", text: $title)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .padding(10)
                            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                            .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
                    }

                    // Note
                    fieldContainer("备注") {
                        TextEditor(text: $note)
                            .font(.system(size: 12))
                            .scrollContentBackground(.hidden)
                            .frame(height: 64)
                            .padding(6)
                            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                            .overlay(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl).stroke(SeqraTheme.fieldStroke))
                    }

                    // Space picker
                    fieldContainer("Space") {
                        Picker("Space", selection: $selectedSpaceID) {
                            Text("暂不关联").tag(nil as UUID?)
                            ForEach(store.spaces.filter { $0.deletedAt == nil }) { space in
                                Text(space.name).tag(space.id as UUID?)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .onChange(of: selectedSpaceID) {
                            selectedModuleID = nil
                        }
                    }

                    // 分支 picker（选 Space 且有分支时显示）
                    if selectedSpaceID != nil, !modulesForSelectedSpace.isEmpty {
                        fieldContainer("分支") {
                            Picker("分支", selection: $selectedModuleID) {
                                Text("暂不分配").tag(nil as UUID?)
                                ForEach(modulesForSelectedSpace) { mod in
                                    Text(mod.name).tag(mod.id as UUID?)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                        }
                    }

                    // Status + Priority
                    HStack(spacing: 16) {
                        fieldContainer("状态") {
                            Picker("状态", selection: $status) {
                                ForEach(TaskStatus.allCases) { s in
                                    Text(s.rawValue).tag(s)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                        }

                        fieldContainer("优先级") {
                            Picker("优先级", selection: $priority) {
                                ForEach(TaskPriority.allCases) { p in
                                    Text(p.rawValue).tag(p)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                        }
                    }

                    // Dates
                    HStack(spacing: 16) {
                        fieldContainer("开始日期") {
                            DatePicker("", selection: $startDate, displayedComponents: .date)
                                .labelsHidden()
                        }
                        fieldContainer("截止日期") {
                            DatePicker("", selection: $endDate, displayedComponents: .date)
                                .labelsHidden()
                        }
                    }
                }
                .padding(20)
            }
            .seqraPlainScroll()

            Rectangle().fill(SeqraTheme.divider).frame(height: 1)

            // Footer：取消 次按钮 + 创建 主按钮，与内容区间距 16 不贴边（v2-13）
            HStack {
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(SecondaryButtonStyle(height: 30))
                Button("创建任务") {
                    createTask()
                }
                .buttonStyle(PrimaryButtonStyle(height: 30))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(minWidth: 540, idealWidth: 540, maxWidth: 560, minHeight: 520, idealHeight: 600, maxHeight: 680)
        .background(SeqraTheme.panelBackground)
        .onAppear {
            selectedSpaceID = appState.selectedSpaceID ?? store.currentSpaceID
        }
    }

    // MARK: - Helpers

    /// Form 风格字段容器：label(11 semibold secondary) + 内容（v2-9 token）。
    private func fieldContainer<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SeqraTheme.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var modulesForSelectedSpace: [SpaceModuleRecord] {
        guard let sid = selectedSpaceID else { return [] }
        return store.spaceModules.filter { $0.spaceID == sid && $0.deletedAt == nil }
    }

    private func createTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let task = PlannerTask(
            id: UUID(),
            title: trimmed,
            owner: "我",
            start: startDate.startOfDay,
            end: max(endDate.startOfDay, startDate.startOfDay),
            order: Double((store.tasks.count + 1) * 10),
            priority: priority,
            status: status,
            noteColor: .paper,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            deletedAt: nil,
            spaceID: selectedSpaceID,
            spaceModuleID: selectedModuleID,
            cycleID: nil
        )
        store.addTask(task)
        isPresented = false
    }
}
