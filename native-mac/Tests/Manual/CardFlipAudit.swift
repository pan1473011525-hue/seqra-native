// Compiled only in the disposable app created by verify-mac-card-flip.sh.
import AppKit
import SwiftUI
import CryptoKit

@MainActor
private final class CardFlipWeakView {
    weak var view: NSView?
    init(_ view: NSView) { self.view = view }
}

@MainActor
enum CardFlipAuditTrace {
    struct Geometry: Codable {
        let bounds: CGRect
        let inHost: CGRect?
        let isDescendantOfHost: Bool
        let sameWindow: Bool
        let windowNumber: Int?
        let ancestry: [String]
    }
    struct FaceLayout: Codable {
        let angle: Double
        let localSize: CGSize
        let inGlassWindow: CGRect
    }
    struct Sample: Codable {
        let milliseconds: Double
        let phase: String
        let reason: String
        let angle: Double?
        let source: Geometry?
        let front: Geometry?
        let back: Geometry?
        let container: Geometry?
        let frontLayout: FaceLayout?
        let backLayout: FaceLayout?
    }
    static weak var host: NSView?
    private static var sources: [UUID: CardFlipWeakView] = [:]
    static weak var front: NSView?
    static weak var back: NSView?
    static weak var container: NSView?
    static var angle: Double?
    static var frontLayout: FaceLayout?
    static var backLayout: FaceLayout?
    static var activeID: UUID?
    static var phase = "idle"
    static var samples: [Sample] = []
    static var captures: [CGRect] = []
    static var failures: [String] = []
    static var started = ProcessInfo.processInfo.systemUptime
    static var caseName = ""
    static var output: URL?

    static func geometry(_ view: NSView?) -> Geometry? {
        guard let view, let host,
              view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let descendant = view.isDescendant(of: host)
        let sameWindow = view.window != nil && view.window === host.window
        var ancestry: [String] = []
        var ancestor: NSView? = view
        while let current = ancestor, ancestry.count < 12 {
            ancestry.append(String(describing: type(of: current)))
            if current === host { break }
            ancestor = current.superview
        }
        // SwiftUI can move a representable into a separate rendering tree for 3D.
        // NSView.convert across that boundary is not a valid on-screen position.
        return Geometry(bounds: view.bounds, inHost: descendant && sameWindow ? view.convert(view.bounds, to: host) : nil,
                        isDescendantOfHost: descendant, sameWindow: sameWindow,
                        windowNumber: view.window?.windowNumber, ancestry: ancestry)
    }
    static func source(_ id: UUID) -> Geometry? { geometry(sources[id]?.view) }
    static func registerSource(_ id: UUID, view: NSView) { sources[id] = CardFlipWeakView(view) }
    static func unregisterSource(_ id: UUID, view: NSView) {
        if sources[id]?.view === view { sources.removeValue(forKey: id) }
    }
    static func captured(_ frame: CGRect) { captures.append(frame) }
    static func record(_ reason: String) {
        guard activeID != nil else { return }
        let sample = Sample(milliseconds: (ProcessInfo.processInfo.systemUptime - started) * 1000,
            phase: phase, reason: reason, angle: angle,
            source: activeID.flatMap { source($0) }, front: geometry(front), back: geometry(back), container: geometry(container),
            frontLayout: frontLayout, backLayout: backLayout)
        samples.append(sample)
    }
    static func faceLayout(angle: Double, front: Bool, localSize: CGSize, frame: CGRect) {
        let layout = FaceLayout(angle: angle, localSize: localSize, inGlassWindow: frame)
        if front { frontLayout = layout } else { backLayout = layout }
        record(front ? "front.swiftuiLayout" : "back.swiftuiLayout")
    }
    static func check(_ condition: Bool, _ message: String) {
        let label = caseName + ": " + message
        if condition { print("PASS_CARD_FLIP " + label) }
        else { failures.append(label); print("FAIL_CARD_FLIP " + label) }
    }
    static func close(_ actual: CGRect, _ expected: CGRect, tolerance: CGFloat = 1) -> Bool {
        [actual.minX - expected.minX, actual.minY - expected.minY,
         actual.width - expected.width, actual.height - expected.height].allSatisfy { abs($0) <= tolerance }
    }
    static func screenshot(_ suffix: String) {
        guard let host, let output else { return }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            check(false, "cannot allocate endpoint screenshot " + suffix); return
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            check(false, "cannot encode endpoint screenshot " + suffix); return
        }
        do { try data.write(to: output.appendingPathComponent(caseName + "-" + suffix + ".png")) }
        catch { check(false, "cannot write endpoint screenshot: " + error.localizedDescription) }
    }
    static func begin(_ name: String, id: UUID) {
        caseName = name; activeID = id; phase = "before"
        started = ProcessInfo.processInfo.systemUptime
        samples = []; captures = []
        angle = nil; frontLayout = nil; backLayout = nil
    }
    static func save() throws {
        guard let output else { throw NSError(domain: "Missing card flip output directory", code: 1) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(samples).write(to: output.appendingPathComponent(caseName + "-geometry.json"))
    }
}

@MainActor
private final class CardFlipObservedView: NSView {
    var role = ""
    override func layout() {
        super.layout()
        CardFlipAuditTrace.record(role + ".layout")
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        CardFlipAuditTrace.record(role + (window == nil ? ".detached" : ".attached"))
    }
}

@MainActor
struct CardFlipSourceProbe: NSViewRepresentable {
    let id: UUID
    func makeNSView(context: Context) -> NSView {
        let view = CardFlipObservedView(); view.role = "source"
        CardFlipAuditTrace.registerSource(id, view: view)
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { CardFlipAuditTrace.registerSource(id, view: view) }
    func makeCoordinator() -> UUID { id }
    static func dismantleNSView(_ view: NSView, coordinator: UUID) {
        CardFlipAuditTrace.record("source.dismantle")
        CardFlipAuditTrace.unregisterSource(coordinator, view: view)
    }
}

@MainActor
struct CardFlipFaceProbe: NSViewRepresentable {
    let angle: Double
    let front: Bool
    func makeNSView(context: Context) -> NSView {
        let view = CardFlipObservedView(); view.role = front ? "front" : "back"
        updateNSView(view, context: context)
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        if front { CardFlipAuditTrace.front = view; CardFlipAuditTrace.angle = angle }
        else { CardFlipAuditTrace.back = view }
        CardFlipAuditTrace.record(front ? "front.angle" : "back.angle")
    }
    func makeCoordinator() -> Bool { front }
    static func dismantleNSView(_ view: NSView, coordinator: Bool) {
        CardFlipAuditTrace.record(coordinator ? "front.dismantle" : "back.dismantle")
        if coordinator, CardFlipAuditTrace.front === view { CardFlipAuditTrace.front = nil }
        if !coordinator, CardFlipAuditTrace.back === view { CardFlipAuditTrace.back = nil }
    }
}

@MainActor
struct CardFlipLayoutProbe: View {
    let angle: Double
    let front: Bool
    var body: some View {
        GeometryReader { proxy in
            // The test trace is not observable State and cannot request layout.
            // Read actual SwiftUI layout, independently of the captured source variable.
            let _ = CardFlipAuditTrace.faceLayout(angle: angle, front: front, localSize: proxy.size,
                                                 frame: proxy.frame(in: .named("glass-window")))
            Color.clear
        }
    }
}

@MainActor
struct CardFlipContainerProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = CardFlipObservedView(); view.role = "container"
        CardFlipAuditTrace.container = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { CardFlipAuditTrace.container = view }
    static func dismantleNSView(_ view: NSView, coordinator: ()) {
        CardFlipAuditTrace.record("container.dismantle")
        if CardFlipAuditTrace.container === view { CardFlipAuditTrace.container = nil }
    }
}

@MainActor
enum CardFlipAudit {
    private static func wait(_ milliseconds: Int) async throws {
        let end = ProcessInfo.processInfo.systemUptime + Double(milliseconds) / 1000
        while ProcessInfo.processInfo.systemUptime < end {
            CardFlipAuditTrace.record("sample")
            try await Task.sleep(for: .milliseconds(8))
        }
    }
    private static func waitUntilOpen(_ expected: CGRect) async throws -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + 3
        var stable = 0
        var previousFrame: CGRect?
        var previousAngle: Double?
        while ProcessInfo.processInfo.systemUptime < end {
            CardFlipAuditTrace.record("sample")
            let frame = CardFlipAuditTrace.geometry(CardFlipAuditTrace.container)?.inHost
            let angle = SeqraMotion.isReduced ? 180 : CardFlipAuditTrace.angle
            if let frame, let angle, let previousFrame, let previousAngle,
               CardFlipAuditTrace.close(frame, expected), abs(angle - 180) <= 1,
               CardFlipAuditTrace.close(frame, previousFrame, tolerance: 0.01), abs(angle - previousAngle) <= 0.01 {
                stable += 1
            } else { stable = 0 }
            previousFrame = frame; previousAngle = angle
            if stable >= 3 { return true }
            try await Task.sleep(for: .milliseconds(16))
        }
        return false
    }
    private static func uuid(_ number: Int) throws -> UUID {
        guard let value = UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", number)) else {
            throw NSError(domain: "Invalid card flip fixture ID", code: 1)
        }
        return value
    }
    private static func checkFront(_ sample: CardFlipAuditTrace.Sample, expected: CGRect, label: String) {
        if let front = sample.front {
            CardFlipAuditTrace.check(abs(front.bounds.width - expected.width) <= 1 && abs(front.bounds.height - expected.height) <= 1,
                                     label + " front local size matches the source")
            if let frame = front.inHost {
                CardFlipAuditTrace.check(CardFlipAuditTrace.close(frame, expected), label + " attached front matches source coordinates")
            } else {
                print("CARD_FLIP_APPKIT_COORDINATES_UNAVAILABLE case=\(CardFlipAuditTrace.caseName) endpoint=\(label) descendant=\(front.isDescendantOfHost) sameWindow=\(front.sameWindow) ancestry=\(front.ancestry)")
            }
        } else { CardFlipAuditTrace.check(false, label + " front probe is missing") }
        if let layout = sample.frontLayout {
            CardFlipAuditTrace.check(abs(layout.angle) <= 1, label + " SwiftUI layout belongs to the zero-degree endpoint")
            CardFlipAuditTrace.check(CardFlipAuditTrace.close(layout.inGlassWindow, expected), label + " SwiftUI front frame matches source coordinates")
        } else { CardFlipAuditTrace.check(false, label + " SwiftUI front layout is missing") }
    }
    private static func exercise(name: String, content: AnyView, task: PlannerTask,
                                 store: PlannerStore, state: AppState, fallback: Bool = false,
                                 expectedSourceHeight: CGFloat? = nil) async throws {
        let host = NSHostingView(rootView: content.modifier(GlassTaskPresentation()).modifier(GlassPairingPresentation())
            .environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 1248, height: 800),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        window.title = "Seqra isolated card flip — " + name
        CardFlipAuditTrace.host = host
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        defer { CardFlipAuditTrace.activeID = nil; window.close(); CardFlipAuditTrace.host = nil }
        // Settle the real renderer before measuring the independent source probe.
        try await Task.sleep(for: .milliseconds(550))
        for _ in 0..<20 {
            for other in NSApp.windows where other !== window { other.orderOut(nil) }
            if window.isKeyWindow && NSApp.isActive { break }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(50))
        }
        var previous: CGRect?
        var stable = 0
        for _ in 0..<125 {
            host.layoutSubtreeIfNeeded()
            let current = CardFlipAuditTrace.source(task.id)?.inHost
            if current != nil && current == previous { stable += 1 } else { stable = 0 }
            previous = current
            if fallback || stable >= 3 { break }
            try await Task.sleep(for: .milliseconds(16))
        }
        CardFlipAuditTrace.begin(name, id: task.id)
        CardFlipAuditTrace.check(window.isKeyWindow, "audit window is key")
        let expected: CGRect
        if fallback {
            expected = CGRect(x: host.bounds.midX - 240, y: host.bounds.midY - 108, width: 480, height: 216)
            CardFlipAuditTrace.check(CardFlipAuditTrace.source(task.id) == nil, "fallback really has no mounted source")
        } else if let measured = CardFlipAuditTrace.source(task.id)?.inHost {
            expected = measured
            CardFlipAuditTrace.check(stable >= 3, "real source bounds settled")
            if let expectedSourceHeight {
                CardFlipAuditTrace.check(abs(expected.height - expectedSourceHeight) <= 1, "production source height is \(expectedSourceHeight)")
            }
        } else {
            CardFlipAuditTrace.check(false, "real production source is missing")
            try CardFlipAuditTrace.save(); return
        }
        CardFlipAuditTrace.record("source.before")
        CardFlipAuditTrace.screenshot("before")
        CardFlipAuditTrace.phase = "opening"
        if fallback { state.selectTask(task) }
        else {
            let point = host.convert(NSPoint(x: expected.midX, y: expected.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) else {
                    throw NSError(domain: "Card flip mouse event unavailable", code: 1)
                }
                NSApp.postEvent(event, atStart: false)
                try await Task.sleep(for: .milliseconds(30))
            }
            CardFlipAuditTrace.check(state.selectedTask?.id == task.id, "native source click selects the intended task")
        }
        let expanded = CGRect(x: host.bounds.midX - 360, y: host.bounds.midY - 200, width: 720, height: 400)
        let openingSettled = try await waitUntilOpen(expanded)
        CardFlipAuditTrace.check(openingSettled, "opening reaches actual stable angle and bounds for three samples before the 3s deadline")
        CardFlipAuditTrace.check(CardFlipAuditTrace.captures.count == 1, "source captured exactly once")
        CardFlipAuditTrace.check(CardFlipAuditTrace.captures.first.map { CardFlipAuditTrace.close($0, expected) } == true,
                                 "captured source equals independent renderer bounds")
        let opened = CardFlipAuditTrace.geometry(CardFlipAuditTrace.container)?.inHost
        CardFlipAuditTrace.check(opened.map { CardFlipAuditTrace.close($0, expanded) } == true, "expanded detail is centered 720 by 400")
        if SeqraMotion.isReduced {
            CardFlipAuditTrace.check(CardFlipAuditTrace.samples.allSatisfy { $0.front == nil }, "reduced motion does not mount the rotating front")
        } else {
            CardFlipAuditTrace.check(CardFlipAuditTrace.samples.contains { ($0.angle ?? 0) > 1 && ($0.angle ?? 180) < 179 }, "opening has actual interpolated angles")
            let zero = CardFlipAuditTrace.samples.first {
                $0.phase == "opening" && abs($0.angle ?? 180) <= 1 && $0.front != nil && $0.container?.inHost != nil && $0.frontLayout != nil
            }
            CardFlipAuditTrace.check(zero != nil, "opening captures a valid near-zero endpoint")
            if let zero, let container = zero.container?.inHost {
                checkFront(zero, expected: expected, label: "opening")
                CardFlipAuditTrace.check(CardFlipAuditTrace.close(container, expected), "opening container bounds match the real source")
            }
        }
        CardFlipAuditTrace.phase = "closing"
        state.clearTaskSelection()
        try await wait(500)
        if !SeqraMotion.isReduced {
            let closing = CardFlipAuditTrace.samples.filter { $0.phase == "closing" && $0.front != nil && $0.container != nil }
            CardFlipAuditTrace.check(closing.contains { ($0.angle ?? 0) > 1 && ($0.angle ?? 180) < 179 }, "closing has actual interpolated angles")
            // Keep teardown and angle-update observations in the JSON, but do not
            // combine a new animation value with the previous layout's stale bounds.
            let last = closing.last { $0.reason == "container.layout" || $0.reason == "front.swiftuiLayout" }
            CardFlipAuditTrace.check(last.map { abs($0.angle ?? 180) <= 1 } == true, "last completed closing layout reaches zero degrees")
            if let last, let container = last.container?.inHost {
                print("CARD_FLIP_LAST_LAYOUT case=\(name) reason=\(last.reason) ms=\(last.milliseconds) container=\(container)")
                checkFront(last, expected: expected, label: "last completed closing layout")
                CardFlipAuditTrace.check(CardFlipAuditTrace.close(container, expected), "last completed container layout returns to exact source bounds")
            } else {
                CardFlipAuditTrace.check(false, "last completed closing container has no valid host coordinates")
            }
        }
        CardFlipAuditTrace.check(CardFlipAuditTrace.samples.contains { $0.reason == "container.dismantle" }, "overlay dismantle is observed")
        CardFlipAuditTrace.check(CardFlipAuditTrace.container == nil && state.selectedTask == nil, "overlay and selection clear after close")
        CardFlipAuditTrace.phase = "after"
        CardFlipAuditTrace.record("source.after")
        if !fallback {
            CardFlipAuditTrace.check(CardFlipAuditTrace.source(task.id)?.inHost.map { CardFlipAuditTrace.close($0, expected) } == true,
                                     "revealed source retains its original bounds")
        }
        CardFlipAuditTrace.screenshot("after")
        print("CARD_FLIP_METRIC case=\(name) source=\(expected) samples=\(CardFlipAuditTrace.samples.count) reduced=\(SeqraMotion.isReduced)")
        try CardFlipAuditTrace.save()
    }

    static func run() async throws {
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID.hasPrefix("com.seqra.audit.flip."),
              let dataPath = ProcessInfo.processInfo.environment["SEQRA_DATA_DIR"],
              let outputPath = ProcessInfo.processInfo.environment["SEQRA_FLIP_OUTPUT"],
              dataPath.hasPrefix("/tmp/seqra-card-flip."), outputPath.hasPrefix("/tmp/seqra-card-flip.") else {
            throw NSError(domain: "Card flip audit requires isolated paths and bundle ID", code: 1)
        }
        let reduced = ProcessInfo.processInfo.arguments.contains("--seqra-flip-reduced")
        UserDefaults.standard.set(reduced, forKey: "seqra.settings.reduceMotion")
        UserDefaults.standard.set(true, forKey: "SpacePage.canvasShowsCompleted")
        ThemeManager.shared.applyTheme(.seqraPurple)
        CardFlipAuditTrace.output = URL(fileURLWithPath: outputPath)
        try FileManager.default.createDirectory(atPath: outputPath, withIntermediateDirectories: true)
        print("CARD_FLIP_ENV bundle=\(bundleID) requestedReduced=\(reduced) effectiveReduced=\(SeqraMotion.isReduced) systemReduced=\(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)")
        guard SeqraMotion.isReduced == reduced else {
            throw NSError(domain: "System Reduce Motion prevents the requested normal-animation test; system settings were not changed", code: 1)
        }
        let database = SQLiteDatabase(databaseURL: URL(fileURLWithPath: dataPath).appendingPathComponent("flip.sqlite"))
        let repository = try SQLitePlannerRepository(database: database)
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        let space = ProjectRecord(id: try uuid(1), name: "动画隔离空间", description: "两张真实画布任务卡", createdAt: day, updatedAt: day, deletedAt: nil)
        let module = SpaceModuleRecord(id: try uuid(2), spaceID: space.id, name: "动画分支", sortOrder: 0, createdAt: day, updatedAt: day, deletedAt: nil)
        let titles = ["短任务卡", "长标题换行 / Verify the actual small canvas card without replacing its renderer", "列表任务", "今日重点大卡", "缺少来源的任务"]
        let tasks = try titles.enumerated().map { index, title -> PlannerTask in
            var task = PlannerTask(id: try uuid(index + 100), title: title, owner: "测试", start: day, end: day, order: Double(index),
                                   priority: .medium, status: .todo, noteColor: .paper, note: "相同数据用于修复前后动画几何对照", deletedAt: nil)
            task.createdAt = day; task.updatedAt = day
            if index < 2 { task.spaceID = space.id; task.spaceModuleID = module.id }
            return task
        }
        let canonical = tasks.map { "\($0.id)|\($0.title)|\($0.order)|\($0.spaceModuleID?.uuidString ?? "nil")|\($0.note)" }.joined(separator: "\n")
        let hash = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        print("CARD_FLIP_FIXTURE tasks=5 canvasTasks=2 sha256=\(hash)")
        let store = PlannerStore(repository: repository, writeFailureReporter: { CardFlipAuditTrace.failures.append("write failure: " + $0) })
        store.spaces = [space]; store.spaceModules = [module]; store.tasks = tasks
        let zoom50 = ProcessInfo.processInfo.arguments.contains("--seqra-space-zoom=50")
        for index in 0..<2 {
            let state = AppState(); state.selectSpace(space.id)
            do {
                try await exercise(name: "canvas-\(zoom50 ? 50 : 100)-\(index == 0 ? "short" : "wrapped")", content: AnyView(SpacePage()),
                                   task: tasks[index], store: store, state: state)
            } catch { CardFlipAuditTrace.failures.append("canvas case threw: " + error.localizedDescription) }
        }
        if !zoom50 {
            let rowState = AppState()
            let row = TaskRow(task: tasks[2], onSelect: { rowState.selectTask(tasks[2]) }, contextMenu: { EmptyView() })
                .frame(width: 860).frame(maxWidth: .infinity, maxHeight: .infinity)
            do { try await exercise(name: "row-44", content: AnyView(row), task: tasks[2], store: store, state: rowState, expectedSourceHeight: 44) }
            catch { CardFlipAuditTrace.failures.append("row case threw: " + error.localizedDescription) }
            let largeState = AppState()
            let large = GlassFocusCard(task: tasks[3], onSelect: { largeState.selectTask(tasks[3]) }, onToggle: {})
                .frame(width: 480).taskPresentationSource(tasks[3].id).frame(maxWidth: .infinity, maxHeight: .infinity)
            do { try await exercise(name: "focus-216", content: AnyView(large), task: tasks[3], store: store, state: largeState, expectedSourceHeight: 216) }
            catch { CardFlipAuditTrace.failures.append("large case threw: " + error.localizedDescription) }
            let fallbackState = AppState()
            do { try await exercise(name: "fallback", content: AnyView(SeqraTheme.appBackground), task: tasks[4], store: store, state: fallbackState, fallback: true) }
            catch { CardFlipAuditTrace.failures.append("fallback case threw: " + error.localizedDescription) }
        }
        let failures = CardFlipAuditTrace.failures
        try JSONEncoder().encode(failures).write(to: URL(fileURLWithPath: outputPath).appendingPathComponent("failures.json"))
        print("CARD_FLIP_SUMMARY failures=\(failures.count) zoom=\(zoom50 ? 50 : 100) reduced=\(reduced)")
        guard failures.isEmpty else { throw NSError(domain: failures.joined(separator: "\n"), code: failures.count) }
    }
}
