import SwiftUI

/// Seqra 2.0 task creation sheet — aligned with the Space/Cycle/Task data model.
struct TaskCreationSheet: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    @Binding var isPresented: Bool

    @State private var title = ""
    @State private var note = ""
    @State private var selectedSpaceID: UUID? = nil
    @State private var selectedModuleID: UUID? = nil
    @State private var selectedCycleID: UUID? = nil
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
                    .font(.title2.weight(.bold))
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(.plain)
                    .foregroundStyle(SeqraTheme.secondaryText)
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Title
                    VStack(alignment: .leading, spacing: 6) {
                        Text("标题").font(.callout.weight(.semibold))
                        TextField("输入任务标题", text: $title)
                            .textFieldStyle(.plain)
                            .font(.body)
                            .padding(10)
                            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
                    }

                    // Note
                    VStack(alignment: .leading, spacing: 6) {
                        Text("备注").font(.callout.weight(.semibold))
                        TextEditor(text: $note)
                            .font(.callout)
                            .scrollContentBackground(.hidden)
                            .frame(height: 72)
                            .padding(6)
                            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.fieldStroke))
                    }

                    // Space picker
                    VStack(alignment: .leading, spacing: 6) {
                        Text("分类").font(.callout.weight(.semibold))
                        Picker("Space", selection: $selectedSpaceID) {
                            Text("不分类").tag(nil as UUID?)
                            ForEach(store.spaces.filter { $0.deletedAt == nil }) { space in
                                Text(space.name).tag(space.id as UUID?)
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: selectedSpaceID) {
                            selectedModuleID = nil
                        }
                    }

                    // Space Module picker (only when Space is selected)
                    if selectedSpaceID != nil, !modulesForSelectedSpace.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("模块").font(.callout.weight(.semibold))
                            Picker("Module", selection: $selectedModuleID) {
                                Text("不选择").tag(nil as UUID?)
                                ForEach(modulesForSelectedSpace) { mod in
                                    Text(mod.name).tag(mod.id as UUID?)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }

                    // Cycle picker
                    VStack(alignment: .leading, spacing: 6) {
                        Text("周期").font(.callout.weight(.semibold))
                        Picker("Cycle", selection: $selectedCycleID) {
                            ForEach(store.cycles) { cycle in
                                Text(cycleLabel(cycle)).tag(cycle.id as UUID?)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    // Status + Priority
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("状态").font(.callout.weight(.semibold))
                            Picker("Status", selection: $status) {
                                ForEach(TaskStatus.allCases) { s in
                                    Text(s.rawValue).tag(s)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("优先级").font(.callout.weight(.semibold))
                            Picker("Priority", selection: $priority) {
                                ForEach(TaskPriority.allCases) { p in
                                    Text(p.rawValue).tag(p)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }

                    // Dates
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("开始日期").font(.callout.weight(.semibold))
                            DatePicker("", selection: $startDate, displayedComponents: .date)
                                .labelsHidden()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("截止日期").font(.callout.weight(.semibold))
                            DatePicker("", selection: $endDate, displayedComponents: .date)
                                .labelsHidden()
                        }
                    }
                }
                .padding(24)
            }

            Divider()

            // Footer
            HStack {
                Spacer()
                Button("创建任务") {
                    createTask()
                }
                .buttonStyle(.borderedProminent)
                .tint(SeqraTheme.accent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 520, height: 620)
        .background(SeqraTheme.panelBackground)
        .onAppear {
            selectedSpaceID = appState.selectedSpaceID ?? store.currentSpaceID
            selectedCycleID = appState.selectedCycleID ?? store.currentCycleID
        }
    }

    // MARK: - Helpers

    private var modulesForSelectedSpace: [SpaceModuleRecord] {
        guard let sid = selectedSpaceID else { return [] }
        return store.spaceModules.filter { $0.spaceID == sid && $0.deletedAt == nil }
    }

    private func cycleLabel(_ cycle: CycleRecord) -> String {
        let s = store.shortDateLabel(cycle.startDate)
        let e = store.shortDateLabel(cycle.endDate)
        let t = cycle.type == "week" ? "本周" : cycle.type == "month" ? "本月" : cycle.type
        return "\(t) (\(s) — \(e))"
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
            cycleID: selectedCycleID
        )
        store.addTask(task)
        isPresented = false
    }
}
