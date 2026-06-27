import SwiftUI
import AppKit

@MainActor
func dismissTextInputFocus() {
    NSApp.keyWindow?.makeFirstResponder(nil)
}

struct TaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    let sourceTask: PlannerTask
    @State private var task: PlannerTask
    let onEdit: (PlannerTask) -> Void
    let onOpenCanvas: (PlannerTask) -> Void
    @State private var isPriorityPickerPresented = false
    @State private var isConfirmingPermanentDelete = false
    @State private var isOwnerEditing = false
    @State private var isNoteEditing = false
    @State private var areActionsRevealed = false
    @State private var actionRevealWorkItem: DispatchWorkItem?
    @FocusState private var isOwnerFocused: Bool
    @State private var isNoteFocused = false
    private let fieldSpacing: CGFloat = 14
    private let noteHeight: CGFloat = 86
    private let noteCornerRadius: CGFloat = 8
    private let notePaddingH: CGFloat = 8
    private let notePaddingV: CGFloat = 8
    private let noteLineSpacing: CGFloat = 2
    private let noteFontSize: CGFloat = 13

    init(
        task: PlannerTask,
        onEdit: @escaping (PlannerTask) -> Void = { _ in },
        onOpenCanvas: @escaping (PlannerTask) -> Void = { _ in }
    ) {
        self.sourceTask = task
        _task = State(initialValue: task)
        self.onEdit = onEdit
        self.onOpenCanvas = onOpenCanvas
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    finishInlineEditingIfNeeded()
                }
                .onTapGesture(count: 2) {
                    openCanvasFromPassiveArea()
                }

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
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        openCanvasFromPassiveArea()
                    }
                    Spacer()
                }
                .padding(.trailing, 54)

                HStack(spacing: fieldSpacing) {
                    SelectField(
                        title: "模块",
                        value: task.module,
                        options: store.modules.map { SelectOption(title: $0) },
                        onOpen: finishInlineEditingIfNeeded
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
                        options: TaskStatus.allCases.map { SelectOption(title: $0.rawValue) },
                        onOpen: finishInlineEditingIfNeeded
                    ) { option in
                        if let status = TaskStatus(rawValue: option.title) {
                            task.status = status
                            persist()
                        }
                    }

                    SelectField(
                        title: "颜色",
                        value: task.noteColor.title,
                        options: NoteColor.allCases.map { SelectOption(title: $0.title, swatch: $0.background, stroke: $0.accent) },
                        onOpen: finishInlineEditingIfNeeded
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
                    noteField
                }
            }
            .padding(.vertical, 12)
            .padding(.leading, 22)
            .padding(.trailing, 12)
        }
        .overlay(alignment: .topTrailing) {
            TaskCardActionReveal(
                isDeleted: task.isDeleted,
                isRevealed: areActionsRevealed,
                onHoverChanged: updateActionHover,
                onEdit: {
                    finishInlineEditingIfNeeded()
                    onEdit(task)
                },
                onMoveToTrash: {
                    finishInlineEditingIfNeeded()
                    store.moveToTrash(task)
                    task.deletedAt = Date().startOfDay
                },
                onRestore: {
                    finishInlineEditingIfNeeded()
                    store.restore(task)
                    task.deletedAt = nil
                },
                onPermanentDelete: {
                    finishInlineEditingIfNeeded()
                    isConfirmingPermanentDelete = true
                }
            )
            .padding(.top, 10)
        }
        .contentShape(Rectangle())
        .onChange(of: sourceTask) { _, newValue in
            syncFromSourceTask(newValue)
        }
        .frame(minHeight: 224, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .alert("彻底删除任务？", isPresented: $isConfirmingPermanentDelete) {
            Button("取消", role: .cancel) {}
            Button("彻底删除", role: .destructive) {
                store.permanentlyDelete(task)
            }
        } message: {
            Text("此操作会永久删除“\(task.title)”，无法从回收站恢复。")
        }
    }

    private func openCanvasFromPassiveArea() {
        finishInlineEditingIfNeeded()
        onOpenCanvas(task)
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

    private func finishOwnerEditingIfNeeded() {
        guard isOwnerEditing else { return }
        finishOwnerEditing()
    }

    private var ownerFieldBackground: Color {
        isOwnerFocused ? Color.white.opacity(0.12) : .clear
    }

    private var ownerFieldStroke: Color {
        isOwnerFocused ? PlannerGlass.accent.opacity(0.18) : .clear
    }

    @ViewBuilder
    private var noteField: some View {
        ZStack(alignment: .topLeading) {
            if isNoteEditing {
                PlainNoteTextView(
                    text: $task.note,
                    isFocused: $isNoteFocused,
                    font: noteNSFont,
                    lineSpacing: noteLineSpacing
                ) {
                    finishNoteEditing()
                }
                .padding(.horizontal, notePaddingH)
                .padding(.vertical, notePaddingV)
            } else {
                Text(task.note.isEmpty ? "暂无便签" : task.note)
                    .font(noteFont)
                    .lineSpacing(noteLineSpacing)
                    .foregroundStyle(task.note.isEmpty ? .secondary : .primary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, notePaddingH)
                    .padding(.vertical, notePaddingV)
                    .contentShape(RoundedRectangle(cornerRadius: noteCornerRadius, style: .continuous))
                    .onTapGesture {
                        startNoteEditing()
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: noteHeight)
        .background(.white.opacity(0.66), in: RoundedRectangle(cornerRadius: noteCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: noteCornerRadius, style: .continuous)
                .stroke(Color.black.opacity(0.12), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: noteCornerRadius, style: .continuous))
        .transaction { transaction in
            transaction.animation = nil
        }
    }

    private var noteFont: Font {
        .system(size: noteFontSize, weight: .semibold)
    }

    private var noteNSFont: NSFont {
        .systemFont(ofSize: noteFontSize, weight: .semibold)
    }

    private func startNoteEditing() {
        finishOwnerEditingIfNeeded()
        withTransaction(Transaction(animation: nil)) {
            isNoteEditing = true
            isNoteFocused = true
        }
    }

    private func finishNoteEditing() {
        guard isNoteEditing else { return }
        persist()
        withTransaction(Transaction(animation: nil)) {
            isNoteFocused = false
            isNoteEditing = false
        }
    }

    private func finishNoteEditingIfNeeded() {
        guard isNoteEditing else { return }
        finishNoteEditing()
    }

    private func finishInlineEditingIfNeeded() {
        finishOwnerEditingIfNeeded()
        finishNoteEditingIfNeeded()
    }

    private func syncFromSourceTask(_ newValue: PlannerTask) {
        guard isOwnerEditing || isNoteEditing else {
            task = newValue
            isOwnerEditing = false
            isOwnerFocused = false
            isNoteEditing = false
            isNoteFocused = false
            return
        }

        var mergedTask = newValue
        if isOwnerEditing {
            mergedTask.owner = task.owner
        }
        if isNoteEditing {
            mergedTask.note = task.note
        }
        task = mergedTask
    }

    private func updateActionHover(_ isHovering: Bool) {
        actionRevealWorkItem?.cancel()
        if isHovering {
            let workItem = DispatchWorkItem {
                withAnimation(SeqraMotion.reveal) {
                    areActionsRevealed = true
                }
            }
            actionRevealWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + SeqraMotion.actionRevealDelay, execute: workItem)
        } else {
            withAnimation(SeqraMotion.reveal) {
                areActionsRevealed = false
            }
            actionRevealWorkItem = nil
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
            finishInlineEditingIfNeeded()
            dismissTextInputFocus()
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
            PriorityQuickPopover(selectedPriority: task.priority) { priority in
                finishInlineEditingIfNeeded()
                dismissTextInputFocus()
                task.priority = priority
                persist()
                isPriorityPickerPresented = false
            }
            .padding(12)
            .presentationBackground(.regularMaterial)
        }
    }
}

struct PriorityQuickPopover: View {
    let selectedPriority: TaskPriority
    let onSelect: (TaskPriority) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(TaskPriority.allCases) { priority in
                Button {
                    onSelect(priority)
                } label: {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(priority.stripColor.opacity(selectedPriority == priority ? 1 : 0.90))
                        .frame(width: 168, height: 34)
                        .shadow(color: priority.stripColor.opacity(selectedPriority == priority ? 0.24 : 0.10), radius: 4, y: 2)
                        .contentShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 168)
    }
}

struct TaskCardActionReveal: View {
    let isDeleted: Bool
    let isRevealed: Bool
    let onHoverChanged: (Bool) -> Void
    let onEdit: () -> Void
    let onMoveToTrash: () -> Void
    let onRestore: () -> Void
    let onPermanentDelete: () -> Void

    var body: some View {
        ZStack(alignment: .trailing) {
            tapeTab
                .opacity(isRevealed ? 0 : 1)
                .scaleEffect(isRevealed ? 0.94 : 1, anchor: .trailing)
                .allowsHitTesting(!isRevealed)

            actionButtons
                .opacity(isRevealed ? 1 : 0)
                .scaleEffect(isRevealed ? 1 : 0.96, anchor: .trailing)
                .allowsHitTesting(isRevealed)
        }
        .frame(width: 72, height: 34, alignment: .trailing)
        .contentShape(Rectangle())
        .onHover(perform: onHoverChanged)
        .animation(SeqraMotion.reveal, value: isRevealed)
    }

    private var tapeTab: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.50),
                        Color.white.opacity(0.28)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 18, height: 30)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(Color.black.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .offset(x: 7)
            .help(isDeleted ? "悬停显示恢复/删除" : "悬停显示编辑/回收")
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            if isDeleted {
                iconButton(systemName: "arrow.uturn.backward", help: "恢复任务", action: onRestore)
                iconButton(systemName: "trash", help: "彻底删除", action: onPermanentDelete)
            } else {
                iconButton(systemName: "square.and.pencil", help: "编辑任务", action: onEdit)
                iconButton(systemName: "delete.left", help: "移入回收站", action: onMoveToTrash)
            }
        }
        .padding(.trailing, 8)
    }

    private func iconButton(systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.headline)
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
        .help(help)
    }
}

struct PlainNoteTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let font: NSFont
    let lineSpacing: CGFloat
    let onBlur: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text

        scrollView.documentView = textView
        applyTextStyle(to: textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }

        let selectedRanges = textView.selectedRanges
        if textView.string != text {
            textView.string = text
            textView.selectedRanges = selectedRanges.filter { rangeValue in
                let range = rangeValue.rangeValue
                return range.location + range.length <= (text as NSString).length
            }
        }
        applyTextStyle(to: textView)

        if isFocused, scrollView.window?.firstResponder !== textView {
            DispatchQueue.main.async {
                scrollView.window?.makeFirstResponder(textView)
            }
        } else if !isFocused, scrollView.window?.firstResponder === textView {
            DispatchQueue.main.async {
                scrollView.window?.makeFirstResponder(nil)
            }
        }
    }

    private func applyTextStyle(to textView: NSTextView) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        textView.font = font
        textView.textColor = .labelColor
        textView.defaultParagraphStyle = paragraphStyle
        textView.typingAttributes = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle
        ]

        let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
        guard fullRange.length > 0 else { return }
        textView.textStorage?.addAttributes(textView.typingAttributes, range: fullRange)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainNoteTextView

        init(_ parent: PlainNoteTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.isFocused = true
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.isFocused = false
            DispatchQueue.main.async {
                self.parent.onBlur()
            }
        }
    }
}

struct CompactTaskCardView: View {
    @EnvironmentObject private var store: PlannerStore
    let sourceTask: PlannerTask
    @State private var task: PlannerTask
    let onEdit: (PlannerTask) -> Void
    let onOpenCanvas: (PlannerTask) -> Void
    @State private var isConfirmingPermanentDelete = false
    @State private var areActionsRevealed = false
    @State private var actionRevealWorkItem: DispatchWorkItem?

    init(
        task: PlannerTask,
        onEdit: @escaping (PlannerTask) -> Void = { _ in },
        onOpenCanvas: @escaping (PlannerTask) -> Void = { _ in }
    ) {
        self.sourceTask = task
        _task = State(initialValue: task)
        self.onEdit = onEdit
        self.onOpenCanvas = onOpenCanvas
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    onOpenCanvas(task)
                }

            Rectangle()
                .fill(task.priority.stripColor)
                .frame(width: 8)
                .frame(maxHeight: .infinity)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8))

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(.callout.weight(.bold))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34, alignment: .topLeading)
                    Text("\(store.dateLabel(task.start)) / \(store.dateLabel(task.end))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 54, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    onOpenCanvas(task)
                }
                .padding(.trailing, 34)

                HStack(spacing: 6) {
                    compactPill(task.module)
                    compactPill(task.owner)
                    compactPill(task.status.rawValue)
                }

                Text(task.note.isEmpty ? "暂无便签" : task.note)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(task.note.isEmpty ? .secondary : .primary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.black.opacity(0.10)))
            }
            .padding(.vertical, 10)
            .padding(.leading, 18)
            .padding(.trailing, 10)
        }
        .overlay(alignment: .topTrailing) {
            TaskCardActionReveal(
                isDeleted: task.isDeleted,
                isRevealed: areActionsRevealed,
                onHoverChanged: updateActionHover,
                onEdit: {
                    onEdit(task)
                },
                onMoveToTrash: {
                    store.moveToTrash(task)
                    task.deletedAt = Date().startOfDay
                },
                onRestore: {
                    store.restore(task)
                    task.deletedAt = nil
                },
                onPermanentDelete: {
                    isConfirmingPermanentDelete = true
                }
            )
            .padding(.top, 8)
        }
        .onChange(of: sourceTask) { _, newValue in
            task = newValue
        }
        .frame(minHeight: 142, alignment: .topLeading)
        .background(task.noteColor.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.10)))
        .contextMenu {
            if task.isDeleted {
                Button {
                    store.restore(task)
                    task.deletedAt = nil
                } label: {
                    Label("恢复任务", systemImage: "arrow.uturn.backward")
                }
                Button(role: .destructive) {
                    isConfirmingPermanentDelete = true
                } label: {
                    Label("彻底删除", systemImage: "trash")
                }
            } else {
                Button {
                    onEdit(task)
                } label: {
                    Label("编辑任务", systemImage: "square.and.pencil")
                }
                Button {
                    store.moveToTrash(task)
                    task.deletedAt = Date().startOfDay
                } label: {
                    Label("移入回收站", systemImage: "delete.left")
                }
            }
        }
        .alert("彻底删除任务？", isPresented: $isConfirmingPermanentDelete) {
            Button("取消", role: .cancel) {}
            Button("彻底删除", role: .destructive) {
                store.permanentlyDelete(task)
            }
        } message: {
            Text("此操作会永久删除“\(task.title)”，无法从回收站恢复。")
        }
    }

    private func compactPill(_ value: String) -> some View {
        Text(value.isEmpty ? "-" : value)
            .font(.caption.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .center)
            .padding(.horizontal, 6)
            .background(Color.black.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.black.opacity(0.075)))
    }

    private func updateActionHover(_ isHovering: Bool) {
        actionRevealWorkItem?.cancel()
        if isHovering {
            let workItem = DispatchWorkItem {
                withAnimation(SeqraMotion.reveal) {
                    areActionsRevealed = true
                }
            }
            actionRevealWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + SeqraMotion.actionRevealDelay, execute: workItem)
        } else {
            withAnimation(SeqraMotion.reveal) {
                areActionsRevealed = false
            }
            actionRevealWorkItem = nil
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
    var onOpen: () -> Void = {}
    let onSelect: (SelectOption) -> Void
    @State private var isPresented = false

    var body: some View {
        FieldColumn(title: title, width: width) {
            Button {
                onOpen()
                dismissTextInputFocus()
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
                VStack(alignment: .center, spacing: 6) {
                    ForEach(options) { option in
                        Button {
                            dismissTextInputFocus()
                            onSelect(option)
                            isPresented = false
                        } label: {
                            SelectOptionRow(option: option)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .frame(width: popoverWidth)
            }
        }
    }

    private var popoverWidth: CGFloat {
        if options.contains(where: { $0.isRail }) {
            return 144
        }
        if options.contains(where: { $0.swatch != nil }) {
            return 240
        }
        return 160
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
        HStack(spacing: 10) {
            if let swatch = option.swatch {
                RoundedRectangle(cornerRadius: option.isRail ? 4 : 5)
                    .fill(swatch)
                    .frame(width: option.isRail ? 36 : 78, height: option.isRail ? 16 : 20)
                    .overlay(
                        RoundedRectangle(cornerRadius: option.isRail ? 4 : 5)
                            .strokeBorder(option.stroke ?? Color.black.opacity(0.12), lineWidth: option.isRail ? 1 : 1.5)
                    )
                    .shadow(color: (option.stroke ?? Color.black).opacity(option.isRail ? 0.10 : 0.14), radius: 2, x: 0, y: 1)
            }

            Text(option.title)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: option.isRail || option.swatch == nil ? .center : .leading)
        }
        .padding(.horizontal, 12)
        .frame(width: rowWidth, height: 38)
        .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.52), lineWidth: 1))
        .shadow(color: .black.opacity(0.026), radius: 2, x: 0, y: 1)
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }

    private var rowWidth: CGFloat {
        if option.isRail {
            return 124
        }
        return option.swatch == nil ? 140 : 220
    }
}

struct SelectFieldLabel: View {
    let value: String
    let railColor: Color?
    let width: CGFloat?

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.58))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.52), lineWidth: 1))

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
    func fieldPill(height: CGFloat = .plannerFieldHeight, width: CGFloat? = nil, background: Color = .clear, stroke: Color = .clear) -> some View {
        self
            .padding(.horizontal, 12)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .center)
            .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).fill(background.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.52), lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(stroke, lineWidth: 1))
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
