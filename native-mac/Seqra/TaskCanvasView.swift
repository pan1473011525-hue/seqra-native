import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct TaskCanvasView: View {
    let task: PlannerTask
    let repository: TaskCanvasRepository
    let onClose: () -> Void

    @State private var items: [TaskCanvasItem] = []
    @State private var selectedItemID: UUID?
    @State private var editingItemID: UUID?
    @State private var statusMessage = ""
    @FocusState private var isCanvasFocused: Bool

    private let assetService = CanvasAssetService()

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            canvas
        }
        .background(Color(red: 0.95, green: 0.95, blue: 0.93))
        .task(id: task.id) {
            loadItems()
            isCanvasFocused = true
        }
        .focusable()
        .focused($isCanvasFocused)
        .onDeleteCommand {
            deleteSelectedItem()
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button {
                editingItemID = nil
                onClose()
            } label: {
                Label("返回排期", systemImage: "chevron.left")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text("任务画布")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Text(task.title)
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
            }

            Spacer()

            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Button {
                addTextItem()
            } label: {
                Label("添加文字", systemImage: "textformat")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))

            Button {
                addImageItem()
            } label: {
                Label("添加图片", systemImage: "photo")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
    }

    private var canvas: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.96, green: 0.96, blue: 0.94)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedItemID = nil
                    editingItemID = nil
                    isCanvasFocused = true
                }

            ForEach(items.sorted { lhs, rhs in
                lhs.zIndex == rhs.zIndex ? lhs.createdAt < rhs.createdAt : lhs.zIndex < rhs.zIndex
            }) { item in
                CanvasItemView(
                    item: item,
                    isSelected: selectedItemID == item.id,
                    isEditing: editingItemID == item.id,
                    onSelect: {
                        selectItem(item.id)
                    },
                    onBeginEditing: {
                        selectItem(item.id)
                        editingItemID = item.id
                    },
                    onTextChanged: { text in
                        mutateItem(id: item.id, save: false) { canvasItem in
                            canvasItem.textContent = text
                        }
                    },
                    onFinishEditing: {
                        finishTextEditing(item.id)
                    },
                    onDragEnded: { translation in
                        moveItem(id: item.id, translation: translation)
                    },
                    onResizeEnded: { delta in
                        resizeItem(id: item.id, delta: delta)
                    }
                )
            }
        }
        .clipped()
    }

    private func loadItems() {
        do {
            items = try repository.loadItems(taskId: task.id)
            selectedItemID = nil
            editingItemID = nil
            statusMessage = items.isEmpty ? "这个任务还没有画布内容" : ""
        } catch {
            statusMessage = "画布读取失败：\(error.localizedDescription)"
        }
    }

    private func addTextItem() {
        var item = TaskCanvasItem.text(taskId: task.id, zIndex: nextZIndex())
        item.x += Double(items.count * 16)
        item.y += Double(items.count * 14)
        saveNewItem(item, editing: true)
    }

    private func addImageItem() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }

        do {
            let copiedPath = try assetService.copyImage(from: sourceURL)
            var item = TaskCanvasItem.image(
                taskId: task.id,
                imagePath: copiedPath,
                size: assetService.fittedSize(for: copiedPath),
                zIndex: nextZIndex()
            )
            item.x += Double(items.count * 16)
            item.y += Double(items.count * 14)
            saveNewItem(item, editing: false)
        } catch {
            statusMessage = "图片添加失败：\(error.localizedDescription)"
        }
    }

    private func saveNewItem(_ item: TaskCanvasItem, editing: Bool) {
        do {
            try repository.saveItem(item)
            items.append(item)
            selectedItemID = item.id
            editingItemID = editing ? item.id : nil
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "画布保存失败：\(error.localizedDescription)"
        }
    }

    private func selectItem(_ id: UUID) {
        if let editingItemID, editingItemID != id {
            finishTextEditing(editingItemID)
        }

        selectedItemID = id
        isCanvasFocused = true

        guard editingItemID == nil else { return }
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }

        let currentTopZIndex = items.map(\.zIndex).max() ?? 0
        guard items[index].zIndex < currentTopZIndex else { return }

        items[index].zIndex = currentTopZIndex + 1
        items[index].updatedAt = Date()

        do {
            try repository.saveItem(items[index])
            statusMessage = ""
        } catch {
            statusMessage = "画布保存失败：\(error.localizedDescription)"
        }
    }

    private func moveItem(id: UUID, translation: CGSize) {
        mutateItem(id: id) { item in
            item.x = max(0, item.x + Double(translation.width))
            item.y = max(0, item.y + Double(translation.height))
        }
    }

    private func resizeItem(id: UUID, delta: CGSize) {
        mutateItem(id: id) { item in
            item.width = max(80, item.width + Double(delta.width))
            item.height = max(60, item.height + Double(delta.height))
        }
    }

    private func finishTextEditing(_ id: UUID) {
        mutateItem(id: id) { item in
            item.textContent = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true ? "双击编辑文字" : item.textContent
        }
        if editingItemID == id {
            editingItemID = nil
        }
        isCanvasFocused = true
    }

    private func deleteSelectedItem() {
        guard let selectedItemID else { return }

        do {
            try repository.deleteItem(id: selectedItemID)
            items.removeAll { $0.id == selectedItemID }
            self.selectedItemID = nil
            editingItemID = nil
            statusMessage = items.isEmpty ? "这个任务还没有画布内容" : ""
        } catch {
            statusMessage = "删除失败：\(error.localizedDescription)"
        }
    }

    private func mutateItem(id: UUID, save: Bool = true, _ mutation: (inout TaskCanvasItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        mutation(&items[index])
        items[index].updatedAt = Date()

        guard save else { return }
        do {
            try repository.saveItem(items[index])
            statusMessage = ""
        } catch {
            statusMessage = "画布保存失败：\(error.localizedDescription)"
        }
    }

    private func nextZIndex() -> Int {
        (items.map(\.zIndex).max() ?? 0) + 1
    }
}

private struct CanvasItemView: View {
    let item: TaskCanvasItem
    let isSelected: Bool
    let isEditing: Bool
    let onSelect: () -> Void
    let onBeginEditing: () -> Void
    let onTextChanged: (String) -> Void
    let onFinishEditing: () -> Void
    let onDragEnded: (CGSize) -> Void
    let onResizeEnded: (CGSize) -> Void

    @GestureState private var dragTranslation = CGSize.zero
    @GestureState private var resizeTranslation = CGSize.zero

    var body: some View {
        let isResizing = resizeTranslation != .zero
        let baseSize = itemBaseSize
        let displayWidth = max(44, baseSize.width + Double(resizeTranslation.width))
        let displayHeight = max(32, baseSize.height + Double(resizeTranslation.height))
        let displayX = item.x + Double(dragTranslation.width)
        let displayY = item.y + Double(dragTranslation.height)

        ZStack(alignment: .bottomTrailing) {
            itemContent(width: displayWidth, height: displayHeight)
                .frame(width: displayWidth, height: displayHeight)
                .background(itemBackground)

            if isSelected && !isEditing && item.itemType == .image {
                resizeHandle
                    .offset(x: 8, y: 8)
            }
        }
        .frame(width: displayWidth, height: displayHeight)
        .position(x: displayX + displayWidth / 2, y: displayY + displayHeight / 2)
        .rotationEffect(.degrees(item.rotation))
        .shadow(color: itemShadowColor(isResizing: isResizing), radius: itemShadowRadius(isResizing: isResizing), y: 3)
        .contentShape(Rectangle())
        .zIndex(Double(item.zIndex))
        .simultaneousGesture(
            TapGesture(count: 1)
                .onEnded {
                    onSelect()
                }
        )
        .simultaneousGesture(dragGesture(enabled: !isEditing))
    }

    @ViewBuilder
    private func itemContent(width: Double, height: Double) -> some View {
        switch item.itemType {
        case .text:
            textContent
                .frame(width: width, height: height, alignment: .topLeading)
        case .image:
            if let imagePath = item.imagePath, let image = NSImage(contentsOfFile: imagePath) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width, height: height)
            } else {
                Label("图片已丢失", systemImage: "exclamationmark.triangle")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: width, height: height)
            }
        }
    }

    private var textContent: some View {
        Group {
            if isEditing {
                CanvasTextEditor(
                    text: item.textContent ?? "",
                    onChange: onTextChanged,
                    onCommit: onFinishEditing
                )
                .padding(8)
                .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(PlannerGlass.accent.opacity(0.55), lineWidth: 1.5)
                }
            } else {
                Text(item.textContent ?? "")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        onSelect()
                        onBeginEditing()
                    }
            }
        }
    }

    private var itemBaseSize: CGSize {
        switch item.itemType {
        case .image:
            return CGSize(width: max(80, item.width), height: max(60, item.height))
        case .text:
            return adaptiveTextSize(for: item.textContent ?? "")
        }
    }

    @ViewBuilder
    private var itemBackground: some View {
        if item.itemType == .text && isEditing {
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.white.opacity(0.0001))
        } else {
            Color.clear
        }
    }

    private func adaptiveTextSize(for text: String) -> CGSize {
        let fallback = text.isEmpty ? "双击编辑文字" : text
        let lines = fallback.components(separatedBy: .newlines)
        let longestLine = lines.map(\.count).max() ?? 0
        let width = min(max(CGFloat(longestLine) * 13 + 34, 72), 460)
        let height = min(max(CGFloat(max(lines.count, 1)) * 24 + 26, 42), 260)
        return CGSize(width: width, height: height)
    }

    private func itemShadowColor(isResizing: Bool) -> Color {
        guard item.itemType == .text && isEditing else { return .clear }
        return .black.opacity(isResizing ? 0.12 : 0.08)
    }

    private func itemShadowRadius(isResizing: Bool) -> CGFloat {
        guard item.itemType == .text && isEditing else { return 0 }
        return isResizing ? 8 : 5
    }

    private var resizeHandle: some View {
        Circle()
            .fill(PlannerGlass.accent)
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 2))
            .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .updating($resizeTranslation) { value, state, _ in
                        state = value.translation
                    }
                    .onEnded { value in
                        onResizeEnded(value.translation)
                    }
            )
    }

    private func dragGesture(enabled: Bool) -> some Gesture {
        DragGesture(minimumDistance: enabled ? 2 : 1_000_000)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation
            }
            .onChanged { _ in
                guard enabled else { return }
                onSelect()
            }
            .onEnded { value in
                guard enabled else { return }
                onDragEnded(value.translation)
            }
    }
}

private struct CanvasTextEditor: View {
    @State private var draft: String
    let onChange: (String) -> Void
    let onCommit: () -> Void
    @FocusState private var isFocused: Bool

    init(text: String, onChange: @escaping (String) -> Void, onCommit: @escaping () -> Void) {
        _draft = State(initialValue: text)
        self.onChange = onChange
        self.onCommit = onCommit
    }

    var body: some View {
        TextEditor(text: $draft)
            .font(.body.weight(.semibold))
            .scrollContentBackground(.hidden)
            .background(.clear)
            .focused($isFocused)
            .onAppear {
                isFocused = true
            }
            .onChange(of: draft) { _, newValue in
                onChange(newValue)
            }
            .onChange(of: isFocused) { _, focused in
                if !focused {
                    onCommit()
                }
            }
            .onDisappear {
                onCommit()
            }
    }
}
