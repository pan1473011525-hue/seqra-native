import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum TodayReorderGroup: Equatable {
    case focus, regular, overdue, completed
}

/// Hit testing uses stationary layout slots, never an animating card's frame.
/// The source's slot travels with the draft order, so pausing over it is stable.
struct TodayReorderLayout {
    let width: CGFloat
    let columns: Int
    let itemHeight: CGFloat
    let spacing: CGFloat
    let count: Int

    var itemWidth: CGFloat { (width - CGFloat(columns - 1) * spacing) / CGFloat(columns) }
    var height: CGFloat {
        let rows = (count + columns - 1) / columns
        return CGFloat(rows) * itemHeight + CGFloat(max(0, rows - 1)) * spacing
    }

    func destination(at point: CGPoint, sourceIndex: Int) -> Int? {
        guard count > 1, columns > 0, itemWidth > 0, itemHeight > 0,
              (0..<count).contains(sourceIndex), point.x.isFinite, point.y.isFinite,
              point.x >= 0, point.x <= width, point.y >= 0, point.y <= height else { return nil }
        let row = max(0, Int((point.y + spacing / 2) / (itemHeight + spacing)))
        let column = min(columns - 1, max(0, Int((point.x + spacing / 2) / (itemWidth + spacing))))
        let slot = row * columns + column
        // The empty cell in an odd final grid row represents the final position.
        if slot >= count { return count - 1 }
        if slot == sourceIndex { return sourceIndex }
        let local = columns == 1 ? point.y - CGFloat(row) * (itemHeight + spacing)
                                : point.x - CGFloat(column) * (itemWidth + spacing)
        let midpoint = (columns == 1 ? itemHeight : itemWidth) / 2
        let hysteresis = min(8, midpoint / 4)
        guard abs(local - midpoint) > hysteresis else { return nil }
        let after = local > midpoint
        return slot + (after ? 1 : 0) - (sourceIndex < slot ? 1 : 0)
    }
}

@MainActor
final class TodayReorderSession: ObservableObject {
    @Published private(set) var taskID: UUID?
    @Published private(set) var group: TodayReorderGroup?
    @Published private(set) var previewIDs: [UUID] = []
    private(set) var originalIDs: [UUID] = []
    private var token = UUID()
    private var escapeMonitor: Any?

    func displayedIDs(for group: TodayReorderGroup, ids: [UUID]) -> [UUID] {
        self.group == group && originalIDs == ids ? previewIDs : ids
    }

    func begin(taskID: UUID, group: TodayReorderGroup, ids: [UUID]) {
        end()
        guard ids.contains(taskID), Set(ids).count == ids.count else { return }
        token = UUID()
        originalIDs = ids
        previewIDs = ids
        self.group = group
        self.taskID = taskID
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.end() }
            return event
        }
    }

    func itemProvider(for taskID: UUID, group: TodayReorderGroup, ids: [UUID]) -> NSItemProvider {
        begin(taskID: taskID, group: group, ids: ids)
        let currentToken = token
        let provider = TodayDragItemProvider(object: taskID.uuidString as NSString)
        provider.onEnd = { [weak self] in
            guard let self, self.token == currentToken else { return }
            self.end()
        }
        return provider
    }

    func move(at point: CGPoint, in layout: TodayReorderLayout, group: TodayReorderGroup) {
        guard self.group == group, let taskID,
              let sourceIndex = previewIDs.firstIndex(of: taskID),
              let destination = layout.destination(at: point, sourceIndex: sourceIndex),
              destination != sourceIndex, previewIDs.indices.contains(destination) else { return }
        var next = previewIDs
        next.remove(at: sourceIndex)
        next.insert(taskID, at: destination)
        previewIDs = next
    }

    func restorePreview(group: TodayReorderGroup) {
        guard self.group == group, previewIDs != originalIDs else { return }
        previewIDs = originalIDs
    }

    func end() {
        token = UUID()
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        taskID = nil
        group = nil
        previewIDs = []
        originalIDs = []
    }
}

private final class TodayDragItemProvider: NSItemProvider, @unchecked Sendable {
    var onEnd: (@MainActor () -> Void)?
    deinit {
        let onEnd = onEnd
        DispatchQueue.main.async { onEnd?() }
    }
}

struct TodayReorderDropDelegate: DropDelegate {
    let group: TodayReorderGroup
    let layout: TodayReorderLayout
    let session: TodayReorderSession
    let onCommit: (UUID, [UUID]) -> Void

    func validateDrop(info: DropInfo) -> Bool { session.group == group && session.taskID != nil }
    func dropEntered(info: DropInfo) { session.move(at: info.location, in: layout, group: group) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard validateDrop(info: info) else { return DropProposal(operation: .forbidden) }
        session.move(at: info.location, in: layout, group: group)
        return DropProposal(operation: .move)
    }
    func dropExited(info: DropInfo) { session.restorePreview(group: group) }
    func performDrop(info: DropInfo) -> Bool {
        guard validateDrop(info: info), let taskID = session.taskID else { return false }
        session.move(at: info.location, in: layout, group: group)
        let ids = session.previewIDs
        let changed = ids != session.originalIDs
        // Accept the moving source slot as well as other cards and grid gaps.
        if changed { onCommit(taskID, ids) }
        session.end()
        return true
    }
}

/// Shared live layout for Today focus cards and ordinary task rows. Keeping a
/// source-shaped opening in the draft preserves geometry and card identities.
struct TodayReorderCollection<Card: View>: View {
    let tasks: [PlannerTask]
    let group: TodayReorderGroup
    let columns: Int
    let itemHeight: CGFloat
    let spacing: CGFloat
    @ObservedObject var session: TodayReorderSession
    let onCommit: (UUID, [UUID]) -> Void
    @ViewBuilder let card: (PlannerTask) -> Card

    private var ids: [UUID] { tasks.map(\.id) }
    private var displayIDs: [UUID] { session.displayedIDs(for: group, ids: ids) }
    private var height: CGFloat {
        TodayReorderLayout(width: 1, columns: columns, itemHeight: itemHeight, spacing: spacing, count: tasks.count).height
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = TodayReorderLayout(width: geometry.size.width, columns: columns,
                                           itemHeight: itemHeight, spacing: spacing, count: tasks.count)
            let byID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns), spacing: spacing) {
                ForEach(displayIDs, id: \.self) { id in
                    if let task = byID[id] {
                        let isSource = session.group == group && session.taskID == id
                        card(task)
                            .frame(height: itemHeight)
                            .opacity(isSource ? 0 : 1)
                            .background {
                                if isSource {
                                    RoundedRectangle(cornerRadius: group == .focus ? 24 : 11)
                                        .fill(SeqraTheme.accent.opacity(0.07))
                                        .overlay(RoundedRectangle(cornerRadius: group == .focus ? 24 : 11)
                                            .strokeBorder(SeqraTheme.accent.opacity(0.25), lineWidth: 1))
                                }
                            }
                            .modifier(TodayReorderWiggle(active: session.group == group && !isSource,
                                                       phase: id.uuid.0.isMultiple(of: 2) ? 1 : -1))
                            .onDrag {
                                session.itemProvider(for: id, group: group, ids: ids)
                            } preview: {
                                card(task)
                                    .frame(width: layout.itemWidth, height: itemHeight)
                                    .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: group == .focus ? 24 : 11))
                                    .clipShape(RoundedRectangle(cornerRadius: group == .focus ? 24 : 11))
                            }
                    }
                }
            }
            // This inner animation deliberately restores list motion after the
            // outer card-detail presentation suppresses unrelated transactions.
            .animation(SeqraMotion.listChange, value: displayIDs)
            .contentShape(Rectangle())
            .onDrop(of: [.text], delegate: TodayReorderDropDelegate(group: group, layout: layout,
                session: session, onCommit: onCommit))
        }
        .frame(height: height)
        .onChange(of: ids) { _, value in
            if session.group == group && session.originalIDs != value { session.end() }
        }
        .onDisappear {
            if session.group == group { session.end() }
        }
    }
}

/// A time sample, not a repeating SwiftUI animation. Ending a drag must render
/// the identity transform immediately, even when reordered views keep identity.
struct TodayReorderWigglePose: Equatable {
    let angle: Double
    let offset: CGFloat

    static let idle = Self(angle: 0, offset: 0)

    static func sample(active: Bool, reducedMotion: Bool, time: TimeInterval, phase: Double) -> Self {
        guard active, !reducedMotion else { return .idle }
        let wave = sin(time.truncatingRemainder(dividingBy: 0.38) * 2 * .pi / 0.38)
        return Self(angle: wave * 0.35 * phase, offset: wave * 0.55)
    }
}

struct TodayReorderWiggle: ViewModifier {
    let active: Bool
    let phase: Double

    func body(content: Content) -> some View {
        let moving = active && !SeqraMotion.isReduced
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { timeline in
            let pose = TodayReorderWigglePose.sample(active: moving, reducedMotion: false,
                time: timeline.date.timeIntervalSinceReferenceDate, phase: phase)
            content
                .rotationEffect(.degrees(pose.angle))
                .offset(y: pose.offset)
                // Do not interpolate time samples or inherit the grid's reorder
                // animation when resetting to zero after drop / cancellation.
                .animation(nil, value: pose)
                .animation(nil, value: moving)
        }
    }
}
