import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct TaskCanvasView: View {
    let task: PlannerTask
    let repository: TaskCanvasRepository
    let onClose: () -> Void

    @State private var items: [TaskCanvasItem] = []
    @State private var selectedItemIDs: Set<UUID> = []
    @State private var editingItemID: UUID?
    @State private var statusMessage = ""
    @State private var canvasClipboard: [TaskCanvasItem] = []
    @State private var canvasScale: CGFloat = 1.0
    @State private var canvasOffset: CGSize = .zero
    @State private var dragStartPositions: [UUID: CGPoint] = [:]
    @State private var dragItemID: UUID?
    @State private var activeAlignmentGuides: [CanvasAlignmentGuide] = []
    @State private var resizeStartX: Double = 0
    @State private var resizeStartY: Double = 0
    @State private var resizeStartW: Double = 0
    @State private var resizeStartH: Double = 0
    @State private var resizeStartAspect: Double = 1.0
    @State private var resizeItemID: UUID?
    @GestureState private var canvasPanDelta: CGSize = .zero
    @FocusState private var isCanvasFocused: Bool

    private let assetService = CanvasAssetService()

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            canvas
        }
        .background(SeqraTheme.canvasToolbarBackground)
        .task(id: task.id) {
            loadItems()
            isCanvasFocused = true
        }
        .focusable()
        .focused($isCanvasFocused)
        .onDeleteCommand {
            deleteSelectedItems()
        }
        .onKeyPress(KeyEquivalent.escape) {
            if editingItemID != nil {
                finishTextEditing(editingItemID!)
                return .handled
            }
            selectedItemIDs.removeAll()
            activeAlignmentGuides.removeAll()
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
                Button("group") { groupSelectedItems() }
                    .keyboardShortcut("g", modifiers: .command)
                    .opacity(0)
                    .frame(width: 0, height: 0)
                Button("ungroup") { ungroupSelectedItems() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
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
                        .foregroundStyle(SeqraTheme.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Group 1: Add content
            Button {
                addTextItem()
            } label: {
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

            Button {
                addImageItem()
            } label: {
                Label("添加图片", systemImage: "photo")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))

            if let selectedItemID = singleSelectedItemID,
               let selectedIndex = items.firstIndex(where: { $0.id == selectedItemID }),
               items[selectedIndex].itemType == .text {
                Divider().frame(height: 20)
                textFormatControls(for: selectedIndex)
            } else if selectedItemIDs.count > 1 {
                Divider().frame(height: 20)
                Label(selectionSummaryText, systemImage: "checkmark.square")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                    .lineLimit(1)

                if canGroupSelection {
                    Button {
                        groupSelectedItems()
                    } label: {
                        Label("成组", systemImage: "link")
                            .font(.body.weight(.semibold))
                    }
                    .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
                    .help("成组")
                }

                if canUngroupSelection {
                    Button {
                        ungroupSelectedItems()
                    } label: {
                        Label("取消成组", systemImage: "link.slash")
                            .font(.body.weight(.semibold))
                    }
                    .buttonStyle(FlatGlassTextButtonStyle(isActive: false, cornerRadius: 8))
                    .help("取消成组")
                }
            }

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
        .background(SeqraTheme.canvasToolbarBackground)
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
            SeqraTheme.canvasBackground
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 5)
                        .updating($canvasPanDelta) { value, state, _ in
                            guard !items.isEmpty else { return }
                            state = value.translation
                        }
                        .onEnded { value in
                            guard !items.isEmpty else { return }
                            canvasOffset.width += value.translation.width
                            canvasOffset.height += value.translation.height
                        }
                )
                .onTapGesture {
                    guard !items.isEmpty else { return }
                    selectedItemIDs.removeAll()
                    activeAlignmentGuides.removeAll()
                    editingItemID = nil
                    isCanvasFocused = true
                }

            // World layer — all items in world coordinates, scaled & offset once
            ZStack(alignment: .topLeading) {
                ForEach(items.sorted { lhs, rhs in
                    lhs.zIndex == rhs.zIndex ? lhs.createdAt < rhs.createdAt : lhs.zIndex < rhs.zIndex
                }) { item in
                    CanvasItemView(
                        item: item,
                        isSelected: selectedItemIDs.contains(item.id),
                        isEditing: editingItemID == item.id,
                        canvasScale: canvasScale,
                        canvasOffset: effectiveOffset,
                        isMultiSelected: selectedItemIDs.count > 1 && selectedItemIDs.contains(item.id),
                        canGroup: canGroupSelection,
                        canUngroup: canUngroupSelection,
                        onSelect: { selectItem(item.id) },
                        onBeginEditing: {
                            selectItem(item.id, additive: false, preserveExistingIfSelected: false)
                            editingItemID = item.id
                        },
                        onTextChanged: { text in
                            mutateItem(id: item.id, save: false) { canvasItem in
                                canvasItem.textContent = text
                            }
                        },
                        onFinishEditing: { finishTextEditing(item.id) },
                        onDragEnded: { _ in
                            finishDrag()
                        },
                        onResizeEnded: { _ in
                            resizeItemID = nil
                            guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
                            do { try repository.saveItem(items[idx]); statusMessage = "" }
                            catch { statusMessage = "保存失败：\(error.localizedDescription)" }
                        },
                        onGroup: { groupSelectedItems() },
                        onUngroup: { ungroupSelectedItems() },
                        onCopy: { copySingleItem(item.id) },
                        onBringToFront: { bringToFront(item.id) },
                        onSendToBack: { sendToBack(item.id) },
                        onDelete: { deleteItem(item.id) },
                        onRotate: { angle in
                            rotateItem(id: item.id, angle: angle, save: false)
                        },
                        onRotateEnd: {
                            saveRotation(id: item.id)
                        },
                        onDragLive: { delta in
                            handleDragLive(itemID: item.id, delta: delta)
                        },
                        onResizeLive: { delta in
                            handleResizeLive(itemID: item.id, delta: delta)
                        }
                    )
                }

                ForEach(activeAlignmentGuides) { guide in
                    alignmentGuideView(guide)
                }
            }
            .scaleEffect(canvasScale, anchor: .topLeading)
            .offset(effectiveOffset)

            if items.isEmpty {
                emptyState
                    .contentShape(Rectangle())
                    .zIndex(10000)
            }
        }
        .clipped()
    }

    @ViewBuilder
    private func alignmentGuideView(_ guide: CanvasAlignmentGuide) -> some View {
        let lineWidth = 1 / max(canvasScale, 0.1)
        let guideColor = SeqraTheme.accent.opacity(0.78)

        switch guide.axis {
        case .vertical:
            Rectangle()
                .fill(guideColor)
                .frame(width: lineWidth, height: max(1, guide.end - guide.start))
                .position(x: guide.position, y: (guide.start + guide.end) / 2)
                .shadow(color: SeqraTheme.accent.opacity(0.22), radius: 3 / max(canvasScale, 0.1))
                .allowsHitTesting(false)
                .zIndex(1_000_000)
        case .horizontal:
            Rectangle()
                .fill(guideColor)
                .frame(width: max(1, guide.end - guide.start), height: lineWidth)
                .position(x: (guide.start + guide.end) / 2, y: guide.position)
                .shadow(color: SeqraTheme.accent.opacity(0.22), radius: 3 / max(canvasScale, 0.1))
                .allowsHitTesting(false)
                .zIndex(1_000_000)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Text("添加文字或图片，整理这个任务的资料与灵感")
                .font(.body.weight(.semibold))
                .foregroundStyle(SeqraTheme.secondaryText)

            HStack(spacing: 12) {
                Button {
                    addTextItem()
                } label: {
                    HStack(spacing: 5) {
                        Text("Tt")
                            .font(.system(size: 13, weight: .bold, design: .serif))
                            .italic()
                        Text("添加文字")
                            .font(.body.weight(.semibold))
                    }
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

    // MARK: - Text formatting

    private func textFormatControls(for index: Int) -> some View {
        let item = items[index]
        let colors: [(String, Color)] = [
            ("#1F1F1F", Color(hex: "#1F1F1F")),
            ("#F2F6FA", Color(hex: "#F2F6FA")),
            ("#666666", Color(hex: "#666666")),
            ("#D94A4A", Color(hex: "#D94A4A")),
            ("#E59A2F", Color(hex: "#E59A2F")),
            ("#2F80ED", Color(hex: "#2F80ED")),
            ("#27AE60", Color(hex: "#27AE60")),
        ]

        return HStack(spacing: 6) {
            // Font size
            Button {
                let oldSize = item.textFontSize
                mutateItem(id: item.id, save: false) { $0.textFontSize = max(10, $0.textFontSize - 2) }
                if let idx = items.firstIndex(where: { $0.id == item.id }) {
                    autoResizeTextItem(index: idx, oldFontSize: oldSize)
                }
            } label: {
                Image(systemName: "textformat.size.smaller")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .disabled(item.textFontSize <= 10)

            Text("\(Int(item.textFontSize))")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 22, alignment: .center)

            Button {
                let oldSize = item.textFontSize
                mutateItem(id: item.id, save: false) { $0.textFontSize = min(72, $0.textFontSize + 2) }
                if let idx = items.firstIndex(where: { $0.id == item.id }) {
                    autoResizeTextItem(index: idx, oldFontSize: oldSize)
                }
            } label: {
                Image(systemName: "textformat.size.larger")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: false, cornerRadius: 7))
            .disabled(item.textFontSize >= 72)

            // Bold
            Button {
                mutateItem(id: item.id) { $0.textBold.toggle() }
            } label: {
                Text("B")
                    .font(.system(size: 15, weight: .bold))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: item.textBold, cornerRadius: 7))

            // Italic
            Button {
                mutateItem(id: item.id) { $0.textItalic.toggle() }
            } label: {
                Text("I")
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .italic()
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: item.textItalic, cornerRadius: 7))

            // Color palette
            ForEach(colors, id: \.0) { hex, color in
                Button {
                    mutateItem(id: item.id) { $0.textColor = hex }
                } label: {
                    Circle()
                        .fill(color)
                        .frame(width: 16, height: 16)
                        .overlay(
                            Circle()
                                .stroke(item.textColor.uppercased() == hex.uppercased()
                                    ? PlannerGlass.accent : .clear,
                                    lineWidth: 2)
                        )
                }
                .buttonStyle(.borderless)
            }

            // Alignment
            Button {
                mutateItem(id: item.id) { $0.textAlignment = "left" }
            } label: {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: item.textAlignment == "left", cornerRadius: 7))

            Button {
                mutateItem(id: item.id) { $0.textAlignment = "center" }
            } label: {
                Image(systemName: "text.aligncenter")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: item.textAlignment == "center", cornerRadius: 7))

            Button {
                mutateItem(id: item.id) { $0.textAlignment = "right" }
            } label: {
                Image(systemName: "text.alignright")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(FlatGlassIconButtonStyle(isActive: item.textAlignment == "right", cornerRadius: 7))
        }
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
        withAnimation(SeqraMotion.selection) {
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

        withAnimation(SeqraMotion.selection) {
            canvasScale = scale
            canvasOffset = CGSize(width: offsetX, height: offsetY)
        }
    }

    private func loadItems() {
        do {
            items = try repository.loadItems(taskId: task.id)
            selectedItemIDs.removeAll()
            activeAlignmentGuides.removeAll()
            editingItemID = nil
            statusMessage = items.isEmpty ? "这个任务还没有画布内容" : ""
        } catch {
            statusMessage = "画布读取失败：\(error.localizedDescription)"
        }
    }

    private func addTextItem() {
        var item = TaskCanvasItem.text(taskId: task.id, zIndex: nextZIndex())
        if AppSettings.currentEffectiveAppearanceMode == .dark {
            item.textColor = "#F2F6FA"
        }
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

        guard panel.runModal() == .OK, let sourceURL = panel.url else {
            return
        }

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
            selectedItemIDs = [item.id]
            editingItemID = editing ? item.id : nil
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "画布保存失败：\(error.localizedDescription)"
        }
    }

    private var singleSelectedItemID: UUID? {
        selectedItemIDs.count == 1 ? selectedItemIDs.first : nil
    }

    private var selectedGroupIDs: Set<UUID> {
        Set(items.compactMap { item in
            selectedItemIDs.contains(item.id) ? item.groupId : nil
        })
    }

    private var isSingleCompleteGroupSelection: Bool {
        guard selectedGroupIDs.count == 1,
              let groupID = selectedGroupIDs.first else { return false }
        let groupIDs = Set(items.filter { $0.groupId == groupID }.map(\.id))
        return !groupIDs.isEmpty && groupIDs == selectedItemIDs
    }

    private var canGroupSelection: Bool {
        selectedItemIDs.count > 1 && !isSingleCompleteGroupSelection
    }

    private var canUngroupSelection: Bool {
        !selectedGroupIDs.isEmpty
    }

    private var selectionSummaryText: String {
        if isSingleCompleteGroupSelection {
            return "组内 \(selectedItemIDs.count) 项"
        }
        return "已选择 \(selectedItemIDs.count) 项"
    }

    private var additiveSelectionRequested: Bool {
        let flags = NSEvent.modifierFlags
        return flags.contains(.shift) || flags.contains(.command)
    }

    private func selectItem(_ id: UUID, additive: Bool? = nil, preserveExistingIfSelected: Bool = true) {
        if let editingItemID, editingItemID != id {
            finishTextEditing(editingItemID)
        }
        activeAlignmentGuides.removeAll()
        let shouldExtendSelection = additive ?? additiveSelectionRequested
        let targetIDs = selectionIDs(for: id)
        if shouldExtendSelection {
            if targetIDs.isSubset(of: selectedItemIDs) {
                selectedItemIDs.subtract(targetIDs)
            } else {
                selectedItemIDs.formUnion(targetIDs)
            }
        } else if preserveExistingIfSelected, selectedItemIDs.contains(id) {
            // Keep the active group intact so dragging any selected item moves the group.
        } else {
            selectedItemIDs = targetIDs
        }
        isCanvasFocused = true
    }

    private func selectionIDs(for id: UUID) -> Set<UUID> {
        guard let item = items.first(where: { $0.id == id }),
              let groupID = item.groupId else {
            return [id]
        }
        let groupIDs = Set(items.filter { $0.groupId == groupID }.map(\.id))
        return groupIDs.isEmpty ? [id] : groupIDs
    }

    private func handleDragLive(itemID: UUID, delta: CGSize) {
        guard items.contains(where: { $0.id == itemID }) else { return }
        if dragItemID != itemID {
            dragItemID = itemID
            if !selectedItemIDs.contains(itemID) {
                selectedItemIDs = selectionIDs(for: itemID)
            }
            dragStartPositions = Dictionary(uniqueKeysWithValues: selectedItemIDs.compactMap { id in
                guard let item = items.first(where: { $0.id == id }) else { return nil }
                return (id, CGPoint(x: item.x, y: item.y))
            })
        }

        let snapped = snappedDragDelta(delta)
        activeAlignmentGuides = snapped.guides

        withTransaction(Transaction(animation: nil)) {
            for id in selectedItemIDs {
                guard let idx = items.firstIndex(where: { $0.id == id }),
                      let start = dragStartPositions[id] else { continue }
                items[idx].x = max(0, start.x + snapped.delta.width)
                items[idx].y = max(0, start.y + snapped.delta.height)
            }
        }
    }

    private func groupSelectedItems() {
        guard canGroupSelection else { return }
        let groupID = UUID()
        var changedItems: [TaskCanvasItem] = []
        let now = Date()

        for index in items.indices where selectedItemIDs.contains(items[index].id) {
            items[index].groupId = groupID
            items[index].updatedAt = now
            changedItems.append(items[index])
        }

        do {
            try repository.updateItems(changedItems)
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "成组失败：\(error.localizedDescription)"
        }
    }

    private func ungroupSelectedItems() {
        let groupIDs = selectedGroupIDs
        guard !groupIDs.isEmpty else { return }

        var changedItems: [TaskCanvasItem] = []
        let now = Date()

        for index in items.indices {
            guard let groupID = items[index].groupId,
                  groupIDs.contains(groupID) else { continue }
            items[index].groupId = nil
            items[index].updatedAt = now
            changedItems.append(items[index])
        }

        do {
            try repository.updateItems(changedItems)
            selectedItemIDs.formUnion(changedItems.map(\.id))
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "取消成组失败：\(error.localizedDescription)"
        }
    }

    private func finishDrag() {
        let movedIDs = Set(dragStartPositions.keys)
        dragItemID = nil
        dragStartPositions.removeAll()
        activeAlignmentGuides.removeAll()
        guard !movedIDs.isEmpty else { return }

        let movedItems = items.filter { movedIDs.contains($0.id) }
        do {
            try repository.updateItems(movedItems)
            statusMessage = ""
        } catch {
            statusMessage = "保存失败：\(error.localizedDescription)"
        }
    }

    private func handleResizeLive(itemID: UUID, delta: CGSize) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        if resizeItemID != itemID {
            resizeItemID = itemID
            resizeStartX = items[idx].x
            resizeStartY = items[idx].y
            resizeStartW = items[idx].width
            resizeStartH = items[idx].height
            resizeStartAspect = items[idx].height > 0 ? items[idx].width / items[idx].height : 1.0
        }
        let scaleW = resizeStartW > 0 ? (resizeStartW + delta.width) / resizeStartW : 1.0
        let scaleH = resizeStartH > 0 ? (resizeStartH + delta.height) / resizeStartH : 1.0
        let scale = max(scaleW, scaleH)
        let minW: Double = 48
        let minScale = max(minW / max(resizeStartW, 1), 0.2)
        let clamped = max(minScale, scale)
        withTransaction(Transaction(animation: nil)) {
            items[idx].width = resizeStartW * clamped
            items[idx].height = resizeStartH * clamped
            items[idx].x = resizeStartX
            items[idx].y = resizeStartY
        }
    }

    private func snappedDragDelta(_ rawDelta: CGSize) -> CanvasDragSnapResult {
        guard !dragStartPositions.isEmpty else {
            return CanvasDragSnapResult(delta: rawDelta, guides: [])
        }

        let movingIDs = Set(dragStartPositions.keys)
        let movingStartBounds = items.compactMap { item -> CanvasItemBounds? in
            guard movingIDs.contains(item.id),
                  let start = dragStartPositions[item.id] else { return nil }
            return itemBounds(for: item, origin: start)
        }
        let stationaryBounds = items.compactMap { item -> CanvasItemBounds? in
            guard !movingIDs.contains(item.id) else { return nil }
            return itemBounds(for: item)
        }

        guard let movingUnion = CanvasItemBounds.union(movingStartBounds),
              !stationaryBounds.isEmpty else {
            return CanvasDragSnapResult(delta: rawDelta, guides: [])
        }

        let threshold = 6 / max(Double(canvasScale), 0.1)
        let proposed = movingUnion.offsetBy(dx: rawDelta.width, dy: rawDelta.height)
        var adjustedDelta = rawDelta
        var guides: [CanvasAlignmentGuide] = []

        if let horizontalSnap = bestHorizontalSnap(for: proposed, against: stationaryBounds, threshold: threshold) {
            adjustedDelta.width += horizontalSnap.adjustment
            guides.append(.vertical(
                x: horizontalSnap.position,
                startY: min(proposed.minY, horizontalSnap.reference.minY) - 36,
                endY: max(proposed.maxY, horizontalSnap.reference.maxY) + 36
            ))
        }

        let xAdjusted = movingUnion.offsetBy(dx: adjustedDelta.width, dy: rawDelta.height)
        if let verticalSnap = bestVerticalSnap(for: xAdjusted, against: stationaryBounds, threshold: threshold) {
            adjustedDelta.height += verticalSnap.adjustment
            guides.append(.horizontal(
                y: verticalSnap.position,
                startX: min(xAdjusted.minX, verticalSnap.reference.minX) - 36,
                endX: max(xAdjusted.maxX, verticalSnap.reference.maxX) + 36
            ))
        }

        return CanvasDragSnapResult(delta: adjustedDelta, guides: guides)
    }

    private func bestHorizontalSnap(
        for moving: CanvasItemBounds,
        against references: [CanvasItemBounds],
        threshold: Double
    ) -> CanvasAxisSnap? {
        var best: CanvasAxisSnap?
        let movingAnchors = [moving.minX, moving.midX, moving.maxX]

        for reference in references {
            let referenceAnchors = [reference.minX, reference.midX, reference.maxX]
            for movingAnchor in movingAnchors {
                for referenceAnchor in referenceAnchors {
                    let adjustment = referenceAnchor - movingAnchor
                    guard abs(adjustment) <= threshold else { continue }
                    if best == nil || abs(adjustment) < abs(best!.adjustment) {
                        best = CanvasAxisSnap(adjustment: adjustment, position: referenceAnchor, reference: reference)
                    }
                }
            }
        }

        return best
    }

    private func bestVerticalSnap(
        for moving: CanvasItemBounds,
        against references: [CanvasItemBounds],
        threshold: Double
    ) -> CanvasAxisSnap? {
        var best: CanvasAxisSnap?
        let movingAnchors = [moving.minY, moving.midY, moving.maxY]

        for reference in references {
            let referenceAnchors = [reference.minY, reference.midY, reference.maxY]
            for movingAnchor in movingAnchors {
                for referenceAnchor in referenceAnchors {
                    let adjustment = referenceAnchor - movingAnchor
                    guard abs(adjustment) <= threshold else { continue }
                    if best == nil || abs(adjustment) < abs(best!.adjustment) {
                        best = CanvasAxisSnap(adjustment: adjustment, position: referenceAnchor, reference: reference)
                    }
                }
            }
        }

        return best
    }

    private func itemBounds(for item: TaskCanvasItem, origin: CGPoint? = nil) -> CanvasItemBounds {
        let renderSize = canvasRenderSize(for: item)
        let x = origin.map { Double($0.x) } ?? item.x
        let y = origin.map { Double($0.y) } ?? item.y
        return CanvasItemBounds(
            minX: x,
            midX: x + renderSize.width / 2,
            maxX: x + renderSize.width,
            minY: y,
            midY: y + renderSize.height / 2,
            maxY: y + renderSize.height
        )
    }

    private func canvasRenderSize(for item: TaskCanvasItem) -> CGSize {
        switch item.itemType {
        case .image:
            return CGSize(width: max(44, item.width), height: max(32, item.height))
        case .text:
            return measuredCanvasTextSize(for: item)
        }
    }

    private func measuredCanvasTextSize(for item: TaskCanvasItem) -> CGSize {
        let text = (item.textContent ?? "").isEmpty ? "双击编辑文字" : (item.textContent ?? "")
        let fontSize = max(item.textFontSize, 10)
        let baseFont = NSFont.systemFont(
            ofSize: fontSize,
            weight: item.textBold ? .bold : .regular
        )
        let font = item.textItalic
            ? NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
            : baseFont
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = {
            switch item.textAlignment {
            case "center": return .center
            case "right": return .right
            default: return .left
            }
        }()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraphStyle
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let bounds = attributed.boundingRect(
            with: CGSize(width: 800, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let horizontalPadding: CGFloat = 12
        let verticalPadding: CGFloat = 8
        return CGSize(
            width: max(24, ceil(bounds.width) + horizontalPadding),
            height: max(24, ceil(bounds.height) + verticalPadding)
        )
    }

    private func rotateItem(id: UUID, angle: Double, save: Bool) {
        mutateItem(id: id, save: save) { item in
            item.rotation = angle
        }
    }

    private func saveRotation(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        do {
            try repository.saveItem(items[index])
            statusMessage = ""
        } catch {
            statusMessage = "画布保存失败：\(error.localizedDescription)"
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

    private func deleteSelectedItems() {
        guard !selectedItemIDs.isEmpty else { return }
        let ids = selectedItemIDs

        do {
            for id in ids {
                try repository.deleteItem(id: id)
            }
            items.removeAll { ids.contains($0.id) }
            selectedItemIDs.removeAll()
            editingItemID = nil
            statusMessage = items.isEmpty ? "这个任务还没有画布内容" : ""
        } catch {
            statusMessage = "删除失败：\(error.localizedDescription)"
        }
    }

    private func deleteItem(_ id: UUID) {
        if !selectedItemIDs.contains(id) {
            selectedItemIDs = selectionIDs(for: id)
        }
        deleteSelectedItems()
    }

    private func copySingleItem(_ id: UUID) {
        if !selectedItemIDs.contains(id) {
            selectedItemIDs = selectionIDs(for: id)
        }
        let sources = selectedItemsInLayerOrder
        guard !sources.isEmpty else { return }
        let copies = duplicatedItems(from: sources)

        do {
            try repository.updateItems(copies)
            items.append(contentsOf: copies)
            selectedItemIDs = Set(copies.map(\.id))
            editingItemID = nil
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "复制失败：\(error.localizedDescription)"
        }
    }

    private func copySelectedToClipboard() {
        canvasClipboard = selectedItemsInLayerOrder
    }

    private func pasteFromClipboard() {
        guard !canvasClipboard.isEmpty else { return }
        let copies = duplicatedItems(from: canvasClipboard)

        do {
            try repository.updateItems(copies)
            items.append(contentsOf: copies)
            selectedItemIDs = Set(copies.map(\.id))
            editingItemID = nil
            statusMessage = ""
            isCanvasFocused = true
        } catch {
            statusMessage = "粘贴失败：\(error.localizedDescription)"
        }
    }

    private func bringToFront(_ id: UUID) {
        let targetIDs = selectedItemIDs.contains(id) ? selectedItemIDs : selectionIDs(for: id)
        var nextZ = nextZIndex()
        var changedItems: [TaskCanvasItem] = []
        let now = Date()

        for item in items.filter({ targetIDs.contains($0.id) }).sorted(by: layerSort) {
            guard let index = items.firstIndex(where: { $0.id == item.id }) else { continue }
            items[index].zIndex = nextZ
            items[index].updatedAt = now
            nextZ += 1
            changedItems.append(items[index])
        }

        guard !changedItems.isEmpty else { return }
        selectedItemIDs = targetIDs
        do {
            try repository.updateItems(changedItems)
            statusMessage = ""
        } catch {
            statusMessage = "调整图层失败：\(error.localizedDescription)"
        }
    }

    private func sendToBack(_ id: UUID) {
        let targetIDs = selectedItemIDs.contains(id) ? selectedItemIDs : selectionIDs(for: id)
        var nextZ = (items.map(\.zIndex).min() ?? 0) - targetIDs.count
        var changedItems: [TaskCanvasItem] = []
        let now = Date()

        for item in items.filter({ targetIDs.contains($0.id) }).sorted(by: layerSort) {
            guard let index = items.firstIndex(where: { $0.id == item.id }) else { continue }
            items[index].zIndex = nextZ
            items[index].updatedAt = now
            nextZ += 1
            changedItems.append(items[index])
        }

        guard !changedItems.isEmpty else { return }
        selectedItemIDs = targetIDs
        do {
            try repository.updateItems(changedItems)
            statusMessage = ""
        } catch {
            statusMessage = "调整图层失败：\(error.localizedDescription)"
        }
    }

    private var selectedItemsInLayerOrder: [TaskCanvasItem] {
        items
            .filter { selectedItemIDs.contains($0.id) }
            .sorted(by: layerSort)
    }

    private func duplicatedItems(from sources: [TaskCanvasItem]) -> [TaskCanvasItem] {
        var nextZ = nextZIndex()
        var copiedGroupIDs: [UUID: UUID] = [:]
        return sources.map { source in
            var copy = source
            copy.id = UUID()
            copy.x += 24
            copy.y += 24
            copy.zIndex = nextZ
            nextZ += 1
            if let groupID = source.groupId {
                if copiedGroupIDs[groupID] == nil {
                    copiedGroupIDs[groupID] = UUID()
                }
                copy.groupId = copiedGroupIDs[groupID]
            }
            copy.createdAt = Date()
            copy.updatedAt = Date()
            copy.deletedAt = nil
            return copy
        }
    }

    private func layerSort(_ lhs: TaskCanvasItem, _ rhs: TaskCanvasItem) -> Bool {
        lhs.zIndex == rhs.zIndex ? lhs.createdAt < rhs.createdAt : lhs.zIndex < rhs.zIndex
    }

    private func autoResizeTextItem(index: Int, oldFontSize: Double) {
        guard items[index].itemType == .text else { return }
        let text = items[index].textContent ?? "双击编辑文字"
        let fontSize = items[index].textFontSize

        let lines = text.components(separatedBy: .newlines)
        let maxLineLen = lines.map(\.count).max() ?? 0
        let lineCount = max(lines.count, 1)

        let estimatedW = min(max(Double(maxLineLen) * fontSize * 0.62 + 34, 80), 480)
        let estimatedH = min(max(Double(lineCount) * fontSize * 1.55 + 26, 42), 400)

        let oldW = items[index].width
        let oldH = items[index].height
        let oldCX = items[index].x + oldW / 2
        let oldCY = items[index].y + oldH / 2

        items[index].width = max(oldW, estimatedW)
        items[index].height = max(oldH, estimatedH)
        items[index].x = oldCX - items[index].width / 2
        items[index].y = oldCY - items[index].height / 2
        items[index].updatedAt = Date()

        do {
            try repository.saveItem(items[index])
            statusMessage = ""
        } catch {
            statusMessage = "画布保存失败：\(error.localizedDescription)"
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

private struct CanvasDragSnapResult {
    let delta: CGSize
    let guides: [CanvasAlignmentGuide]
}

private struct CanvasAxisSnap {
    let adjustment: Double
    let position: Double
    let reference: CanvasItemBounds
}

private struct CanvasAlignmentGuide: Identifiable {
    enum Axis {
        case vertical
        case horizontal
    }

    let id: String
    let axis: Axis
    let position: Double
    let start: Double
    let end: Double

    static func vertical(x: Double, startY: Double, endY: Double) -> CanvasAlignmentGuide {
        CanvasAlignmentGuide(
            id: "v-\(Int(x.rounded()))-\(Int(startY.rounded()))-\(Int(endY.rounded()))",
            axis: .vertical,
            position: x,
            start: startY,
            end: endY
        )
    }

    static func horizontal(y: Double, startX: Double, endX: Double) -> CanvasAlignmentGuide {
        CanvasAlignmentGuide(
            id: "h-\(Int(y.rounded()))-\(Int(startX.rounded()))-\(Int(endX.rounded()))",
            axis: .horizontal,
            position: y,
            start: startX,
            end: endX
        )
    }
}

private struct CanvasItemBounds {
    let minX: Double
    let midX: Double
    let maxX: Double
    let minY: Double
    let midY: Double
    let maxY: Double

    func offsetBy(dx: Double, dy: Double) -> CanvasItemBounds {
        CanvasItemBounds(
            minX: minX + dx,
            midX: midX + dx,
            maxX: maxX + dx,
            minY: minY + dy,
            midY: midY + dy,
            maxY: maxY + dy
        )
    }

    static func union(_ bounds: [CanvasItemBounds]) -> CanvasItemBounds? {
        guard let first = bounds.first else { return nil }
        let minX = bounds.reduce(first.minX) { min($0, $1.minX) }
        let maxX = bounds.reduce(first.maxX) { max($0, $1.maxX) }
        let minY = bounds.reduce(first.minY) { min($0, $1.minY) }
        let maxY = bounds.reduce(first.maxY) { max($0, $1.maxY) }

        return CanvasItemBounds(
            minX: minX,
            midX: (minX + maxX) / 2,
            maxX: maxX,
            minY: minY,
            midY: (minY + maxY) / 2,
            maxY: maxY
        )
    }
}

private struct CanvasItemView: View {
    let item: TaskCanvasItem
    let isSelected: Bool
    let isEditing: Bool
    let canvasScale: CGFloat
    let canvasOffset: CGSize
    let isMultiSelected: Bool
    let canGroup: Bool
    let canUngroup: Bool
    let onSelect: () -> Void
    let onBeginEditing: () -> Void
    let onTextChanged: (String) -> Void
    let onFinishEditing: () -> Void
    let onDragEnded: (CGSize) -> Void
    let onResizeEnded: (CGSize) -> Void
    let onGroup: () -> Void
    let onUngroup: () -> Void
    let onCopy: () -> Void
    let onBringToFront: () -> Void
    let onSendToBack: () -> Void
    let onDelete: () -> Void
    let onRotate: (Double) -> Void
    let onRotateEnd: () -> Void
    let onDragLive: (CGSize) -> Void
    let onResizeLive: (CGSize) -> Void

    @State private var cachedImage: NSImage?
    @State private var cachedImagePath: String?
    @State private var imageLoadFailed: Bool = false

    var body: some View {
        let renderSize = itemRenderSize
        let worldW = renderSize.width
        let worldH = renderSize.height
        let worldCX = item.x + worldW / 2
        let worldCY = item.y + worldH / 2

        // Item-local geometry container — single source of truth for frame
        if item.itemType == .image {
            ZStack(alignment: .topLeading) {
                itemContent(width: worldW, height: worldH)
                    .frame(width: worldW, height: worldH)
                    .onAppear { ensureImageLoaded() }
                    .onChange(of: item.imagePath ?? "") { _, _ in ensureImageLoaded() }

                if isSelected && !isEditing && !isMultiSelected {
                    let hs: CGFloat = 16
                    resizeHandle
                        .frame(width: hs, height: hs)
                        .position(x: worldW - hs / 2, y: worldH - hs / 2)
                }
            }
            .frame(width: worldW, height: worldH)
            .overlay(selectionOutline)
            .rotationEffect(.degrees(item.rotation), anchor: .center)
            .background(itemBackground)
            .position(x: worldCX, y: worldCY)
            .shadow(color: itemShadowColor(isResizing: false), radius: itemShadowRadius(isResizing: false), y: 3)
            .zIndex(Double(item.zIndex))
            .gesture(
                TapGesture()
                    .onEnded { onSelect() }
                    .simultaneously(with: dragGesture(enabled: !isEditing))
            )
            .animation(.none, value: item.width)
            .animation(.none, value: item.height)
            .contextMenu {
                Button(isMultiSelected ? "复制所选" : "复制") { onCopy() }
                if canGroup || canUngroup {
                    Divider()
                    if canGroup {
                        Button("成组") { onGroup() }
                    }
                    if canUngroup {
                        Button("取消成组") { onUngroup() }
                    }
                }
                Divider()
                Button("置于顶层") { onBringToFront() }
                Button("置于底层") { onSendToBack() }
                Divider()
                Button("向左旋转 15°") { onRotate(item.rotation - 15); onRotateEnd() }
                Button("向右旋转 15°") { onRotate(item.rotation + 15); onRotateEnd() }
                Button("重置旋转") { onRotate(0); onRotateEnd() }
                Divider()
                Button("删除") { onDelete() }
            }
        } else {
            ZStack(alignment: .topLeading) {
                itemContent(width: worldW, height: worldH)
                    .frame(width: worldW, height: worldH)
            }
            .frame(width: worldW, height: worldH)
            .overlay(selectionOutline)
            .rotationEffect(.degrees(item.rotation), anchor: .center)
            .background(itemBackground)
            .position(x: worldCX, y: worldCY)
            .shadow(color: itemShadowColor(isResizing: false), radius: itemShadowRadius(isResizing: false), y: 3)
            .zIndex(Double(item.zIndex))
            .gesture(
                TapGesture()
                    .onEnded { onSelect() }
                    .simultaneously(with: dragGesture(enabled: !isEditing))
            )
            .animation(.none, value: item.width)
            .animation(.none, value: item.height)
            .contextMenu {
                Button(isMultiSelected ? "复制所选" : "复制") { onCopy() }
                if canGroup || canUngroup {
                    Divider()
                    if canGroup {
                        Button("成组") { onGroup() }
                    }
                    if canUngroup {
                        Button("取消成组") { onUngroup() }
                    }
                }
                Divider()
                Button("置于顶层") { onBringToFront() }
                Button("置于底层") { onSendToBack() }
                Divider()
                Button("向左旋转 15°") { onRotate(item.rotation - 15); onRotateEnd() }
                Button("向右旋转 15°") { onRotate(item.rotation + 15); onRotateEnd() }
                Button("重置旋转") { onRotate(0); onRotateEnd() }
                Divider()
                Button("删除") { onDelete() }
            }
        }
    }

    @ViewBuilder
    private func itemContent(width: Double, height: Double) -> some View {
        switch item.itemType {
        case .text:
            textContent
                .frame(width: width, height: height, alignment: .topLeading)
                .clipped()
        case .image:
            imageContent
                .frame(width: width, height: height)
                .clipped()
        }
    }

    private var imageContent: some View {
        Group {
            if let image = cachedImage {
                Image(nsImage: image)
                    .resizable()
                    .clipped()
                    .transaction { $0.animation = nil }
            } else if imageLoadFailed {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(SeqraTheme.metricBackground)
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(SeqraTheme.secondaryText)
                        Text("图片文件不存在")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SeqraTheme.secondaryText)
                    }
                }
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(SeqraTheme.controlFill)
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
                .font(.system(size: item.textFontSize))
                .padding(8)
                .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(PlannerGlass.accent.opacity(0.55), lineWidth: 1.5)
                }
            } else {
                Text(item.textContent ?? "")
                    .font(fontFromItem)
                    .foregroundStyle(renderedTextColor)
                    .multilineTextAlignment(itemAlignment)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: itemFrameAlignment)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        onSelect()
                        onBeginEditing()
                    }
            }
        }
    }

    private var fontFromItem: Font {
        var font: Font = .system(size: item.textFontSize)
        if item.textBold { font = font.bold() }
        if item.textItalic { font = font.italic() }
        return font
    }

    private var renderedTextColor: Color {
        switch item.textColor.uppercased() {
        case "#1F1F1F":
            return SeqraTheme.text
        case "#666666":
            return SeqraTheme.secondaryText
        default:
            return Color(hex: item.textColor)
        }
    }

    private var itemAlignment: TextAlignment {
        switch item.textAlignment {
        case "center": return .center
        case "right": return .trailing
        default: return .leading
        }
    }

    private var itemFrameAlignment: Alignment {
        switch item.textAlignment {
        case "center": return .top
        case "right": return .topTrailing
        default: return .topLeading
        }
    }

    private var itemBaseSize: CGSize {
        switch item.itemType {
        case .image:
            return CGSize(width: max(80, item.width), height: max(60, item.height))
        case .text:
            return CGSize(width: max(80, item.width), height: max(42, item.height))
        }
    }

    private var itemRenderSize: CGSize {
        switch item.itemType {
        case .image:
            return CGSize(width: max(44, item.width), height: max(32, item.height))
        case .text:
            if isEditing {
                return CGSize(width: max(80, item.width), height: max(42, item.height))
            }
            return measuredTextFrameSize()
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

    @ViewBuilder
    private var selectionOutline: some View {
        if isSelected && !isEditing {
            RoundedRectangle(cornerRadius: item.itemType == .image ? 6 : 7, style: .continuous)
                .strokeBorder(PlannerGlass.accent.opacity(isMultiSelected ? 0.86 : 0.68), lineWidth: isMultiSelected ? 2 : 1.5)
                .background(
                    RoundedRectangle(cornerRadius: item.itemType == .image ? 6 : 7, style: .continuous)
                        .fill(PlannerGlass.accent.opacity(isMultiSelected ? 0.035 : 0.02))
                )
                .allowsHitTesting(false)
        }
    }

    private func adaptiveTextSize(for text: String) -> CGSize {
        let fallback = text.isEmpty ? "双击编辑文字" : text
        let lines = fallback.components(separatedBy: .newlines)
        let longestLine = lines.map(\.count).max() ?? 0
        let fs = max(item.textFontSize, 10)
        let width = min(max(CGFloat(longestLine) * fs * 0.62 + 34, 72), 480)
        let height = min(max(CGFloat(max(lines.count, 1)) * fs * 1.55 + 26, 42), 400)
        return CGSize(width: width, height: height)
    }

    private func measuredTextFrameSize() -> CGSize {
        let text = (item.textContent ?? "").isEmpty ? "双击编辑文字" : (item.textContent ?? "")
        let fontSize = max(item.textFontSize, 10)
        let baseFont = NSFont.systemFont(
            ofSize: fontSize,
            weight: item.textBold ? .bold : .regular
        )
        let font = item.textItalic
            ? NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
            : baseFont
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = {
            switch item.textAlignment {
            case "center": return .center
            case "right": return .right
            default: return .left
            }
        }()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraphStyle
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let bounds = attributed.boundingRect(
            with: CGSize(width: 800, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let horizontalPadding: CGFloat = 12
        let verticalPadding: CGFloat = 8
        return CGSize(
            width: max(24, ceil(bounds.width) + horizontalPadding),
            height: max(24, ceil(bounds.height) + verticalPadding)
        )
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
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(SeqraTheme.secondaryText)
            .frame(width: 16, height: 16)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(SeqraTheme.panelBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(SeqraTheme.fieldStroke, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        onResizeLive(value.translation)
                    }
                    .onEnded { _ in
                        onResizeEnded(CGSize.zero)
                    }
            )
    }

    private func dragGesture(enabled: Bool) -> some Gesture {
        DragGesture(minimumDistance: enabled ? 2 : 1_000_000)
            .onChanged { value in
                guard enabled else { return }
                onDragLive(CGSize(width: value.translation.width, height: value.translation.height))
            }
            .onEnded { _ in
                guard enabled else { return }
                onDragEnded(CGSize.zero)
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

private extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
