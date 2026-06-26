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
    @State private var canvasClipboard: TaskCanvasItem?
    @State private var canvasScale: CGFloat = 1.0
    @State private var canvasOffset: CGSize = .zero
    @GestureState private var canvasPanDelta: CGSize = .zero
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
        .onKeyPress(KeyEquivalent.escape) {
            if editingItemID != nil {
                finishTextEditing(editingItemID!)
                return .handled
            }
            selectedItemID = nil
            return .handled
        }
        .background(
            Group {
                Button("copy") { copySelectedToClipboard() }
                    .keyboardShortcut("c", modifiers: .command)
                    .opacity(0)
                    .frame(width: 0, height: 0)
                Button("paste") { pasteFromClipboard() }
                    .keyboardShortcut("v", modifiers: .command)
                    .opacity(0)
                    .frame(width: 0, height: 0)
            }
        )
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
                Text(task.title)
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
                if !taskInfo.isEmpty {
                    Text(taskInfo)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Group 1: Add content
            Button { addTextItem() } label: {
                HStack(spacing: 5) {
                    Text("Tt")
                        .font(.system(size: 13, weight: .bold, design: .serif))
                        .italic()
                    Text("添加文字")
                        .font(.body.weight(.semibold))
                }
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
            .keyboardShortcut("t", modifiers: [])

            Button { addImageItem() } label: {
                Label("添加图片", systemImage: "photo")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))

            Divider().frame(height: 20)

            // Group 2: Zoom
            Button { zoomOut() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "minus.magnifyingglass")
                    Text("缩小")
                }
                .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
            .disabled(canvasScale <= 0.4)

            Text("\(Int(canvasScale * 100))%")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 38, alignment: .center)

            Button { zoomIn() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus.magnifyingglass")
                    Text("放大")
                }
                .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
            .disabled(canvasScale >= 2.0)

            Button { resetZoom() } label: {
                Text("100%")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
            .help("回到 100%")

            Button { resetView() } label: {
                Label("回到中心", systemImage: "scope")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
            .help("回到中心并重置缩放")

            Button { fitToView() } label: {
                Label("适配视图", systemImage: "arrow.down.left.and.arrow.up.right")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
            .help("缩放到适合所有内容")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private var taskInfo: String {
        var parts: [String] = []
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy/M/d"
        if task.start != task.end {
            parts.append("\(fmt.string(from: task.start)) – \(fmt.string(from: task.end))")
        } else {
            parts.append(fmt.string(from: task.start))
        }
        if !task.module.isEmpty, task.module != "全部" {
            parts.append(task.module)
        }
        if !task.owner.isEmpty {
            parts.append(task.owner)
        }
        return parts.joined(separator: " · ")
    }

    private var canvas: some View {
        let effectiveOffset = CGSize(
            width: canvasOffset.width + canvasPanDelta.width,
            height: canvasOffset.height + canvasPanDelta.height
        )

        return ZStack(alignment: .topLeading) {
            // Background — fills entire canvas, never scaled
            Color(red: 0.96, green: 0.96, blue: 0.94)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 5)
                        .updating($canvasPanDelta) { value, state, _ in
                            state = value.translation
                        }
                        .onEnded { value in
                            canvasOffset.width += value.translation.width
                            canvasOffset.height += value.translation.height
                        }
                )
                .onTapGesture {
                    selectedItemID = nil
                    editingItemID = nil
                    isCanvasFocused = true
                }

            // Content — each item computes its own scaled position/size
            ZStack(alignment: .topLeading) {
                ForEach(items.sorted { lhs, rhs in
                    lhs.zIndex == rhs.zIndex ? lhs.createdAt < rhs.createdAt : lhs.zIndex < rhs.zIndex
                }) { item in
                    CanvasItemView(
                        item: item,
                        isSelected: selectedItemID == item.id,
                        isEditing: editingItemID == item.id,
                        canvasScale: canvasScale,
                        canvasOffset: effectiveOffset,
                        onSelect: { selectItem(item.id) },
                        onBeginEditing: {
                            selectItem(item.id)
                            editingItemID = item.id
                        },
                        onTextChanged: { text in
                            mutateItem(id: item.id, save: false) { canvasItem in
                                canvasItem.textContent = text
                            }
                        },
                        onFinishEditing: { finishTextEditing(item.id) },
                        onDragEnded: { worldTranslation in
                            moveItem(id: item.id, translation: worldTranslation)
                        },
                        onResizeEnded: { worldDelta in
                            resizeItem(id: item.id, delta: worldDelta)
                        },
                        onCopy: { copySingleItem(item.id) },
                        onBringToFront: { bringToFront(item.id) },
                        onSendToBack: { sendToBack(item.id) },
                        onDelete: { deleteItem(item.id) }
                    )
                }

                if items.isEmpty {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipped()
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Text("添加文字或图片，整理这个任务的资料与灵感")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button {
                    addTextItem()
                } label: {
                    Label("添加文字", systemImage: "textformat")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true, cornerRadius: 8))

                Button {
                    addImageItem()
                } label: {
                    Label("添加图片", systemImage: "photo")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(FlatGlassTextButtonStyle(isActive: true, cornerRadius: 8))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func zoomIn() {
        canvasScale = min(2.0, canvasScale + 0.1)
    }

    private func zoomOut() {
        canvasScale = max(0.4, canvasScale - 0.1)
    }

    private func resetZoom() {
        canvasScale = 1.0
    }

    private func resetView() {
        withAnimation(.easeOut(duration: 0.2)) {
            canvasOffset = .zero
            canvasScale = 1.0
        }
    }

    private func fitToView() {
        guard !items.isEmpty else {
            resetView()
            return
        }

        let xs = items.map { $0.x }
        let ys = items.map { $0.y }
        let widths = items.map { max(80, $0.width) }
        let heights = items.map { max(60, $0.height) }

        guard let minX = xs.min(), let minY = ys.min(),
              let maxW = xs.enumerated().map({ $0.element + widths[$0.offset] }).max(),
              let maxH = ys.enumerated().map({ $0.element + heights[$0.offset] }).max() else {
            resetView()
            return
        }

        let contentWidth = maxW - minX + 80
        let contentHeight = maxH - minY + 80

        // Approximate visible area size (this isn't perfect since we don't have the exact canvas size)
        let estimatedWidth: CGFloat = 800
        let estimatedHeight: CGFloat = 600

        let scaleX = estimatedWidth / max(contentWidth, 1)
        let scaleY = estimatedHeight / max(contentHeight, 1)
        let scale = min(max(0.4, min(scaleX, scaleY)), 1.2)

        let offsetX = -(minX - 40) * scale
        let offsetY = -(minY - 40) * scale

        withAnimation(.easeOut(duration: 0.3)) {
            canvasScale = scale
            canvasOffset = CGSize(width: offsetX, height: offsetY)
        }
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

    private func deleteItem(_ id: UUID) {
        selectItem(id)
        deleteSelectedItem()
    }

    private func copySingleItem(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let source = items[index]
        var copy = source
        copy.id = UUID()
        copy.x += 24
        copy.y += 24
        copy.zIndex = nextZIndex()
        copy.createdAt = Date()
        copy.updatedAt = Date()
        canvasClipboard = copy

        do {
            try repository.saveItem(copy)
            items.append(copy)
            selectedItemID = copy.id
            editingItemID = nil
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "复制失败：\(error.localizedDescription)"
        }
    }

    private func copySelectedToClipboard() {
        guard let selectedItemID,
              let index = items.firstIndex(where: { $0.id == selectedItemID }) else { return }
        canvasClipboard = items[index]
    }

    private func pasteFromClipboard() {
        guard var source = canvasClipboard else { return }
        source.id = UUID()
        source.x += 24
        source.y += 24
        source.zIndex = nextZIndex()
        source.createdAt = Date()
        source.updatedAt = Date()

        do {
            try repository.saveItem(source)
            items.append(source)
            selectedItemID = source.id
            editingItemID = nil
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "粘贴失败：\(error.localizedDescription)"
        }
    }

    private func bringToFront(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].zIndex = nextZIndex()
        items[index].updatedAt = Date()
        try? repository.saveItem(items[index])
    }

    private func sendToBack(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let minZ = (items.map(\.zIndex).min() ?? 0) - 1
        items[index].zIndex = minZ
        items[index].updatedAt = Date()
        try? repository.saveItem(items[index])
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
    let canvasScale: CGFloat
    let canvasOffset: CGSize
    let onSelect: () -> Void
    let onBeginEditing: () -> Void
    let onTextChanged: (String) -> Void
    let onFinishEditing: () -> Void
    let onDragEnded: (CGSize) -> Void
    let onResizeEnded: (CGSize) -> Void
    let onCopy: () -> Void
    let onBringToFront: () -> Void
    let onSendToBack: () -> Void
    let onDelete: () -> Void

    @GestureState private var dragTranslation = CGSize.zero
    @GestureState private var resizeTranslation = CGSize.zero
    @State private var dragStart: CGPoint?
    @State private var cachedImage: NSImage?
    @State private var cachedImagePath: String?
    @State private var imageLoadFailed: Bool = false

    var body: some View {
        let baseSize = itemBaseSize
        let scaledBaseW = max(44, baseSize.width * canvasScale)
        let scaledBaseH = max(32, baseSize.height * canvasScale)
        let displayWidth = scaledBaseW + Double(resizeTranslation.width)
        let displayHeight = scaledBaseH + Double(resizeTranslation.height)
        let displayX = item.x * canvasScale + canvasOffset.width + Double(dragTranslation.width)
        let displayY = item.y * canvasScale + canvasOffset.height + Double(dragTranslation.height)

        ZStack(alignment: .bottomTrailing) {
            itemContent(
                width: displayWidth,
                height: displayHeight,
                worldWidth: baseSize.width,
                worldHeight: baseSize.height
            )
                .frame(width: displayWidth, height: displayHeight)
                .background(itemBackground)

            if isSelected && !isEditing && item.itemType == .image {
                resizeHandle
                    .offset(x: 8, y: 8)
            }
        }
        .frame(width: displayWidth, height: displayHeight)
        .compositingGroup()
        .position(x: displayX + displayWidth / 2, y: displayY + displayHeight / 2)
        .rotationEffect(.degrees(item.rotation))
        .shadow(color: itemShadowColor(isResizing: resizeTranslation != .zero), radius: itemShadowRadius(isResizing: resizeTranslation != .zero), y: 3)
        .zIndex(Double(item.zIndex))
        .gesture(
            TapGesture()
                .onEnded { onSelect() }
                .simultaneously(with: dragGesture(enabled: !isEditing))
        )
        .animation(.none, value: dragTranslation)
        .animation(.none, value: resizeTranslation)
        .contextMenu {
            Button("复制") { onCopy() }
            Button("置于顶层") { onBringToFront() }
            Button("置于底层") { onSendToBack() }
            Divider()
            Button("删除") { onDelete() }
        }
    }

    @ViewBuilder
    private func itemContent(width: Double, height: Double, worldWidth: Double, worldHeight: Double) -> some View {
        switch item.itemType {
        case .text:
            textContent
                .frame(width: max(44, worldWidth), height: max(32, worldHeight), alignment: .topLeading)
                .scaleEffect(canvasScale, anchor: .topLeading)
        case .image:
            imageContent
                .frame(width: width, height: height)
                .onAppear { ensureImageLoaded() }
                .onChange(of: item.imagePath ?? "") { _, _ in ensureImageLoaded() }
        }
    }

    private var imageContent: some View {
        Group {
            if let image = cachedImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .transaction { $0.animation = nil }
            } else if imageLoadFailed {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.gray.opacity(0.15))
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text("图片文件不存在")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.gray.opacity(0.08))
            }
        }
    }

    private func ensureImageLoaded() {
        guard item.itemType == .image else { return }
        let path = item.imagePath ?? ""

        if path.isEmpty {
            cachedImage = nil
            imageLoadFailed = true
            return
        }

        guard cachedImagePath != path else { return }

        cachedImagePath = path

        if FileManager.default.fileExists(atPath: path),
           let image = NSImage(contentsOfFile: path) {
            cachedImage = image
            imageLoadFailed = false
        } else {
            cachedImage = nil
            imageLoadFailed = true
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
                    .font(.system(size: 17, weight: .semibold))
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
                        let worldDelta = CGSize(
                            width: value.translation.width / canvasScale,
                            height: value.translation.height / canvasScale
                        )
                        onResizeEnded(worldDelta)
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
                let worldTranslation = CGSize(
                    width: value.translation.width / canvasScale,
                    height: value.translation.height / canvasScale
                )
                onDragEnded(worldTranslation)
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
            .onKeyPress(KeyEquivalent.escape) {
                onCommit()
                return .handled
            }
            .background(
                Button("commit") { onCommit() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .opacity(0)
                    .frame(width: 0, height: 0)
            )
    }
}
