import AppKit
import SwiftUI

/// Coordinates belong to the entire application content area, never to a column.
@MainActor
struct TaskSourceAnchor {
    let bounds: Anchor<CGRect>
    // Keep the original card's layout and appearance. Only the selected face is mounted.
    let face: AnyView
}

struct TaskSourceAnchors: PreferenceKey {
    static let defaultValue: [UUID: TaskSourceAnchor] = [:]
    static func reduce(value: inout [UUID: TaskSourceAnchor], nextValue: () -> [UUID: TaskSourceAnchor]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

extension View {
    @MainActor func taskPresentationSource(_ id: UUID) -> some View {
        anchorPreference(key: TaskSourceAnchors.self, value: .bounds) { [id: TaskSourceAnchor(bounds: $0, face: AnyView(self))] }
    }
    func glassSurface(radius: CGFloat = 24) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(SeqraTheme.cardBackground.opacity(0.82))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(SeqraTheme.isDarkTheme ? .clear : SeqraTheme.cardBorder, lineWidth: 0.8))
                .shadow(color: Color.black.opacity(SeqraTheme.isDarkTheme ? 0.12 : 0.055), radius: 16, y: 6)
        }
    }
}

struct GlassStatusPill: View {
    let status: TaskStatus
    private var color: Color { status == .active ? SeqraTheme.accentDeep : SeqraTheme.statusColor(status) }
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(status == .active ? SeqraTheme.accent : color).frame(width: 7, height: 7)
            Text(status.rawValue).font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 12).frame(height: 26)
        .background(color.opacity(0.09), in: Capsule())
    }
}

struct GlassFocusCard: View {
    static let height: CGFloat = 216
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var appState: AppState
    let task: PlannerTask
    let onSelect: () -> Void
    let onToggle: () -> Void
    var overdueText: String? = nil
    @State private var hovered = false
    var body: some View {
        let progress = store.stepProgress(for: task)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                GlassStatusPill(status: task.status)
                if let overdueText {
                    Text(overdueText)
                        .font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.danger)
                        .lineLimit(1)
                }
                Spacer()
                Menu {
                    Button("查看详情", action: onSelect)
                    Button(store.isFocus(task.id) ? "移出今日重点" : "设为今日重点") {
                        appState.toggleFocusOnViewedDate(taskID: task.id, store: store)
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 14)).foregroundStyle(SeqraTheme.textSecondary)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("任务更多操作")
            }
            .padding(.bottom, 19)
            HStack(spacing: 12) {
                Text(task.title).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
                if progress.total == 0 {
                    TaskCheckbox(isDone: task.status == .done, onToggle: onToggle, size: 20, priority: task.priority)
                }
            }
            Text(task.note.isEmpty ? "点击查看详情，添加子任务或备注" : task.note)
                .font(.system(size: 12)).foregroundStyle(SeqraTheme.textSecondary)
                .lineLimit(1).padding(.top, 8)
            if progress.total > 0 {
                HStack(spacing: 12) {
                    ProgressBar(value: Double(progress.completed) / Double(progress.total), height: 3)
                        .frame(maxWidth: 224)
                    Text("\(progress.completed) / \(progress.total)").font(.system(size: 11))
                        .foregroundStyle(SeqraTheme.textSecondary)
                }.padding(.top, 20)
            }
            Spacer(minLength: 12)
            HStack(spacing: 22) {
                LucideLabel(spacePath, symbol: "folder", iconSize: 14).lineLimit(1)
                LucideLabel(TaskRow<EmptyView>.monthDay(task.end), symbol: "calendar", iconSize: 14)
                Spacer(minLength: 0)
                LucideLabel("查看详情", symbol: "chevron.right", iconSize: 12)
                    .foregroundStyle(SeqraTheme.accentDeep)
            }
            .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
        }
        .padding(24).frame(maxWidth: .infinity).frame(height: Self.height)
        .glassSurface()
        .brightness(hovered ? 0.008 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(task.title)
        .accessibilityAction(named: "查看详情", onSelect)
        .accessibilityAddTraits(.isButton)
        .focusable(interactions: .activate)
        .focusEffectDisabled()
        .onKeyPress(.return) { onSelect(); return .handled }
        .onHover { hovered = $0 }
        .animation(SeqraMotion.hover, value: hovered)
    }
    private var spacePath: String {
        let space = store.spaces.first { $0.id == task.spaceID }?.name ?? "暂不分类"
        let branch = store.spaceModules.first { $0.id == task.spaceModuleID }?.name
        return branch.map { space + " / " + $0 } ?? space
    }
}

/// An animatable face hides exactly at 90°, so no mirrored text is ever visible.
private struct CardFace: AnimatableModifier {
    nonisolated var angle: Double
    nonisolated let front: Bool
    nonisolated var animatableData: Double { get { angle } set { angle = newValue } }
    func body(content: Content) -> some View {
        content
            #if DEBUG
            .background(FlipAngleProbe(angle: angle, front: front))
            #endif
            .opacity(front ? (angle < 90 ? 1 : 0) : (angle >= 90 ? 1 : 0))
            .rotation3DEffect(.degrees(front ? angle : angle - 180), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

struct GlassTaskPresentation: ViewModifier {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: PlannerStore
    @State private var presented: PlannerTask?
    @State private var source = CGRect.zero
    @State private var sourceFace: AnyView?
    @State private var expanded = false
    @State private var turn: Double = 0
    @State private var closing = false
    @State private var sheetDepth = 0

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            ZStack {
                content
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .transaction { $0.animation = nil }
                    .blur(radius: expanded || sheetDepth > 0 ? 28 : 0)
                    .allowsHitTesting(presented == nil)
                    .accessibilityHidden(presented != nil)
                if sheetDepth > 0 && presented == nil {
                    SeqraTheme.appBackground.opacity(0.65).allowsHitTesting(false)
                }
                if let presented {
                    SeqraTheme.appBackground.opacity(expanded ? 0.70 : 0)
                        .contentShape(Rectangle()).onTapGesture {
                            if appState.editingTask == nil { close() }
                        }
                    let width = min(720, proxy.size.width - 48)
                    let isEditing = appState.editingTask?.id == presented.id
                    let height = min(isEditing ? 680 : 400, proxy.size.height - 48)
                    let cardWidth = expanded || SeqraMotion.isReduced ? width : source.width
                    let cardHeight = expanded || SeqraMotion.isReduced ? height : source.height
                    let sourceSize = source.size
                    let live = store.tasks.first { $0.id == presented.id } ?? presented
                    ZStack {
                        if !SeqraMotion.isReduced {
                            Group {
                                if let sourceFace { sourceFace }
                                else { GlassFocusCard(task: live, onSelect: {}, onToggle: {}) }
                            }
                                // The anchor includes ancestor transforms; a fixed-height source may still lay out at its local size.
                                .visualEffect { face, geometry in
                                    face.scaleEffect(x: sourceSize.width / max(1, geometry.size.width),
                                                     y: sourceSize.height / max(1, geometry.size.height))
                                }
                                .frame(width: source.width, height: source.height)
                                .scaleEffect(x: cardWidth / source.width, y: cardHeight / source.height)
                                .disabled(true)
                                .allowsHitTesting(false)
                                .modifier(CardFace(angle: turn, front: true))
                                .accessibilityHidden(true)
                        }
                        ZStack {
                            if let editingTask = appState.editingTask, isEditing {
                                TaskEditSheet(task: editingTask) {
                                    NSApp.keyWindow?.makeFirstResponder(nil)
                                    appState.editingTask = nil
                                }
                                .id(editingTask.id)
                                .transition(.opacity)
                            } else {
                                ContextPanelView(selectedTask: live)
                                    .transition(.opacity)
                            }
                        }
                            .glassSurface()
                            .shadow(color: Color.black.opacity(0.18), radius: 28, y: 18)
                            // Lay out detail once at its readable size; animate the surface, not every text row.
                            .frame(width: width, height: height)
                            .scaleEffect(x: cardWidth / width, y: cardHeight / height)
                            .modifier(CardFace(angle: SeqraMotion.isReduced ? 180 : turn, front: false))
                            .allowsHitTesting(expanded && !closing)
                    }
                    .frame(width: cardWidth, height: cardHeight)
                    .background(CardFocusRestoration())
                    .position(x: expanded || SeqraMotion.isReduced ? proxy.size.width / 2 : source.midX,
                              y: expanded || SeqraMotion.isReduced ? proxy.size.height / 2 : source.midY)
                    .animation(SeqraMotion.isReduced ? nil : .easeInOut(duration: 0.22), value: isEditing)
                    .opacity(SeqraMotion.isReduced && !expanded ? 0 : 1)
                    .accessibilityAddTraits(.isModal)
                    .focusSection()
                    .onExitCommand {
                        if isEditing { appState.editingTask = nil }
                        else if store.noteDrafts[live.id] == nil { close() }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .coordinateSpace(name: "glass-window")
            .onReceive(NotificationCenter.default.publisher(for: .glassSheetVisibility)) { notification in
                withAnimation(.easeOut(duration: 0.16)) { sheetDepth = max(0, sheetDepth + (notification.object as? Int ?? 0)) }
            }
            // Resolve just the selected bounds when opening. Anchors follow layout,
            // panning and scaling without publishing every card's CGRect into State.
            .overlayPreferenceValue(TaskSourceAnchors.self) { anchors in
                Color.clear
                    .allowsHitTesting(false)
                    .onChange(of: appState.selectedTask?.id, initial: true) { _, id in
                        if let id, let task = store.tasks.first(where: { $0.id == id }) {
                            closing = false
                            presented = task
                            let fallback = CGRect(x: proxy.size.width / 2 - 240, y: proxy.size.height / 2 - 108, width: 480, height: 216)
                            source = anchors[id].map { proxy[$0.bounds] } ?? fallback
                            sourceFace = anchors[id]?.face
                            if !source.width.isFinite || !source.height.isFinite || source.width <= 0 || source.height <= 0 {
                                source = fallback; sourceFace = nil
                            }
                            expanded = false; turn = 0
                            DispatchQueue.main.async {
                                withAnimation(SeqraMotion.isReduced ? .easeOut(duration: 0.12) : .spring(duration: 0.42, bounce: 0.04)) {
                                    expanded = true; turn = 180
                                }
                            }
                        } else {
                            if let presented, let face = anchors[presented.id]?.face { sourceFace = face }
                            close()
                        }
                    }
                    .onChange(of: store.tasks) { _, tasks in
                        if let presented {
                            if !tasks.contains(where: { $0.id == presented.id && !$0.isDeleted }) { close() }
                            else if let face = anchors[presented.id]?.face { sourceFace = face }
                        }
                    }
            }
        }
    }
    private func close() {
        guard presented != nil, !closing else { return }
        if let id = presented?.id, let draft = store.noteDrafts[id],
           store.tasks.contains(where: { $0.id == id && !$0.isDeleted }) {
            guard store.updateNote(taskID: id, note: draft) else { return }
            store.noteDrafts.removeValue(forKey: id)
        }
        closing = true
        NSApp.keyWindow?.makeFirstResponder(nil)
        withAnimation(SeqraMotion.isReduced ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.28), completionCriteria: .removed) {
            expanded = false; turn = 0
        } completion: {
            presented = nil; sourceFace = nil; closing = false
            appState.clearTaskSelection()
        }
    }
}

/// Store the existing responder and restore it after the temporary detail surface closes.
private struct CardFocusRestoration: NSViewRepresentable {
    var identifier = "seqra-task-detail-card"
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.identifier = NSUserInterfaceItemIdentifier(identifier)
        DispatchQueue.main.async {
            context.coordinator.window = view.window
            context.coordinator.responder = view.window?.firstResponder
            view.window?.makeFirstResponder(nil)
        }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let responder = coordinator.responder { coordinator.window?.makeFirstResponder(responder) }
    }
    final class Coordinator {
        weak var window: NSWindow?
        weak var responder: NSResponder?
    }
}

struct GlassWorkspaceBackground: View {
    var body: some View {
        LinearGradient(colors: [SeqraTheme.cardBackground, SeqraTheme.appBackground], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .trailing) {
                Ellipse().fill(SeqraTheme.accent.opacity(0.025)).frame(width: 360, height: 440).blur(radius: 80)
            }.allowsHitTesting(false)
    }
}

#if DEBUG
extension PlannerStore {
    func seedGlassFixture() {
        guard let work = addSpace(name: "工作", description: "设计、协作与日常推进"),
              let life = addSpace(name: "生活", description: "给日常留一点从容") else { return }
        let design = addSpaceModule(name: "设计", to: work.id)
        let plan = addSpaceModule(name: "规划", to: work.id)
        let today = Date().startOfDay
        let titles = ["完成新一轮界面设计", "准备下周计划", "整理参考资料", "确认沟通提纲", "归档本周文件", "整理下周素材"]
        for (index, title) in titles.enumerated() {
            let task = PlannerTask(id: UUID(), title: title, owner: "我", start: today,
                end: Calendar.planner.date(byAdding: .day, value: index % 3, to: today)!, order: Double(index * 10),
                priority: index == 0 ? .high : .medium, status: index == 0 ? .active : .todo,
                noteColor: .paper, note: index == 0 ? "先确定方向，再打磨细节。\n\n减少首屏字段，保留操作入口。\n重点扩展卡片翻面与背景虚化。\n详情统一在窗口中心展开。\n长内容在卡片内部独立滚动。\n\n后续补充动效与异常状态处理。" : "确认重点与时间安排。", deletedAt: nil,
                spaceID: index == 4 ? life.id : work.id, spaceModuleID: index == 4 ? nil : index == 1 ? plan?.id : design?.id, cycleID: nil)
            _ = addTask(task)
            if index < 2 { toggleFocus(taskID: task.id, date: today) }
            if index == 0 {
                for i in 0..<12 {
                    let names = ["确定配色与材质", "整理交互方向", "确认界面预览", "补充交互细节"]
                    let step = PlannerTask(id: UUID(), title: names[i % 4] + (i > 3 ? " · \(i + 1)" : ""), owner: "我", start: today, end: task.end, order: 0, priority: .medium, status: i < 2 ? .done : .todo, noteColor: .paper, note: "", deletedAt: nil, spaceID: work.id, spaceModuleID: design?.id, cycleID: nil, parentTaskID: task.id, stepOrder: Double(i * 10))
                    _ = addTask(step)
                }
            }
        }
        loadTodayFocus(date: today)
    }
}
#endif

extension Notification.Name { static let glassSheetVisibility = Notification.Name("seqra.glass.sheet-visibility") }
struct GlassSheetSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(SeqraTheme.cardBackground.opacity(0.9))
            .background(.ultraThinMaterial)
            .onAppear { NotificationCenter.default.post(name: .glassSheetVisibility, object: 1) }
            .onDisappear { NotificationCenter.default.post(name: .glassSheetVisibility, object: -1) }
    }
}


struct PairingPresentation: Identifiable {
    let id = UUID()
    let image: NSImage
    let expiresAt: Date?

    static func expirationDate(_ value: String) -> Date? {
        do { return try SyncTimestamp.date(from: value, field: "pairing.expiresAt") }
        catch { return nil } // Invalid expirations are shown as unavailable, never as a valid date.
    }

    func remainingSeconds(at date: Date) -> Int? {
        expiresAt.map { max(0, Int(ceil($0.timeIntervalSince(date)))) }
    }
}

/// Penpot board 31: a 500 × 530 card centered in the whole application window.
struct GlassPairingPresentation: ViewModifier {
    @EnvironmentObject private var appState: AppState

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            ZStack {
                content
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .blur(radius: appState.pairingPresentation == nil ? 0 : 28)
                    .allowsHitTesting(appState.pairingPresentation == nil)
                    .accessibilityHidden(appState.pairingPresentation != nil)
                if let presentation = appState.pairingPresentation {
                    SeqraTheme.appBackground.opacity(0.70)
                        .contentShape(Rectangle()).onTapGesture { dismiss() }
                    pairingCard(presentation)
                        .background(CardFocusRestoration(identifier: "seqra-pairing-card"))
                        .accessibilityAddTraits(.isModal)
                        .focusSection()
                        .onExitCommand { dismiss() }
                        .transition(.opacity.combined(with: .scale(scale: SeqraMotion.isReduced ? 1 : 0.97)))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .animation(.easeOut(duration: SeqraMotion.isReduced ? 0.1 : 0.2), value: appState.pairingPresentation != nil)
        }
    }

    private func dismiss() {
        appState.pairingPresentation = nil
        appState.pairingError = ""
    }

    private func pairingCard(_ presentation: PairingPresentation) -> some View {
        ZStack(alignment: .top) {
            HStack {
                Text("连接手机").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Spacer()
                Button(action: dismiss) {
                    LucideIcon(symbol: "xmark", size: 13)
                        .foregroundStyle(SeqraTheme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭连接手机")
                .keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 28).padding(.top, 20)

            Text("用手机端扫描配对码")
                .font(.system(size: 13)).foregroundStyle(SeqraTheme.textSecondary)
                .padding(.top, 76)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = presentation.remainingSeconds(at: context.date)
                VStack(spacing: 24) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18).fill(Color.white)
                        if remaining == 0 {
                            VStack(spacing: 12) {
                                LucideIcon(symbol: "arrow.clockwise", size: 28)
                                Text("配对码已过期").font(.system(size: 13, weight: .medium))
                            }.foregroundStyle(Color(white: 0.4))
                        } else {
                            Image(nsImage: presentation.image).resizable().interpolation(.none)
                                .scaledToFit().padding(10)
                                .accessibilityLabel("手机配对二维码")
                        }
                    }.frame(width: 208, height: 208)
                    Text(expiryText(remaining)).font(.system(size: 11)).monospacedDigit()
                        .foregroundStyle(SeqraTheme.textTertiary)
                }
            }.padding(.top, 132)

            Text("保持手机与 Mac 连接同一局域网")
                .font(.system(size: 13)).foregroundStyle(SeqraTheme.textSecondary)
                .padding(.top, 402)

            if !appState.pairingError.isEmpty {
                Text(appState.pairingError).font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.danger).lineLimit(2)
                    .frame(width: 440).padding(.top, 426)
            }
            Button {
                appState.pairingRegenerationRequest += 1
            } label: {
                Text(appState.pairingIsGenerating ? "正在生成…" : "重新生成")
                    .frame(width: 128)
            }.buttonStyle(PrimaryButtonStyle())
                .disabled(appState.pairingIsGenerating)
                .padding(.top, 458)
        }
        .frame(width: 500, height: 530, alignment: .top)
        .glassSurface(radius: 28)
        .compositingGroup()
        .shadow(color: .black.opacity(SeqraTheme.isDarkTheme ? 0.22 : 0.12), radius: 32, y: 16)
    }

    private func expiryText(_ remaining: Int?) -> String {
        guard let remaining else { return "配对码有有效期；到期后可重新生成" }
        if remaining == 0 { return "请重新生成配对码后扫描" }
        return String(format: "有效期剩余 %d:%02d · 到期后可重新生成", remaining / 60, remaining % 60)
    }
}

#if DEBUG
/// Exposes the interpolated presentation angle to the native animation regression.
private struct FlipAngleProbe: NSViewRepresentable {
    let angle: Double
    let front: Bool
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.identifier = NSUserInterfaceItemIdentifier(front ? "seqra-flip-front-angle" : "seqra-flip-back-angle")
        view.setAccessibilityValue(angle)
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { view.setAccessibilityValue(angle) }
}
#endif
