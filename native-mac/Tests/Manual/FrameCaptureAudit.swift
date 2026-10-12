// App-hosted geometry and work-count regression. Run scripts/verify-mac-frame-capture.sh.
// The script compiles this only in an isolated app copy; production resources and
// UI types are used unchanged. Counters observe executed code, never source text.
#if DEBUG
import os

@MainActor
enum GlassFrameAuditMetrics {
    struct Snapshot: Sendable {
        var contentMounts = 0
        var contentUnmounts = 0
        var captureEvents = 0
        var closeEvents = 0
        var geometryReads = 0
        var reduceCalls = 0
        var mergedEntries = 0
        var statePublications = 0
        var publishedEntries = 0
        var anchorResolutions = 0
        var captured: [UUID: CGRect] = [:]
        var closing: [UUID: CGRect] = [:]
    }
    nonisolated private static let storage = OSAllocatedUnfairLock(initialState: Snapshot())
    nonisolated static func reset() { storage.withLock { $0 = Snapshot() } }
    nonisolated static func snapshot() -> Snapshot { storage.withLock { $0 } }
    nonisolated static func mount() { storage.withLock { $0.contentMounts += 1 } }
    nonisolated static func unmount() { storage.withLock { $0.contentUnmounts += 1 } }
    nonisolated static func geometryRead() { storage.withLock { $0.geometryReads += 1 } }
    nonisolated static func reduce(_ count: Int) {
        storage.withLock { $0.reduceCalls += 1; $0.mergedEntries += count }
    }
    nonisolated static func publish(_ count: Int) {
        storage.withLock { $0.statePublications += 1; $0.publishedEntries += count }
    }
    nonisolated static func resolve() { storage.withLock { $0.anchorResolutions += 1 } }
    nonisolated static func captured(_ id: UUID, _ frame: CGRect) { storage.withLock { $0.captureEvents += 1; $0.captured[id] = frame } }
    nonisolated static func closing(_ id: UUID, _ frame: CGRect) { storage.withLock { $0.closeEvents += 1; $0.closing[id] = frame } }
}
#endif

@MainActor
private final class GlassFrameAuditCamera: ObservableObject {
    @Published var offset = CGSize(width: 40, height: 60)
    @Published var scale: CGFloat = 1
}

@MainActor
private struct GlassFrameAuditFixture: View {
    @ObservedObject var camera: GlassFrameAuditCamera
    let tasks: [PlannerTask]
    let select: (PlannerTask) -> Void
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.white
            ZStack(alignment: .topLeading) {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    Color.blue.opacity(0.15)
                        .overlay(Text(task.title))
                        .frame(width: 220, height: 140)
                        .taskPresentationSource(task.id)
                        .contentShape(Rectangle())
                        .onTapGesture { select(task) }
                        .offset(x: CGFloat(index % 8) * 240, y: CGFloat(index / 8) * 160)
                }
            }
            .scaleEffect(camera.scale, anchor: .topLeading)
            .offset(camera.offset)
        }
    }
}

extension CoreReliabilityTests {
    static func verifyFrameCaptureAudit() async throws {
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID.hasPrefix("com.seqra.audit.frames.") else {
            throw NSError(domain: "Frame audit requires its own temporary bundle identifier", code: 1)
        }
        UserDefaults.standard.set("frame-capture:" + bundleID, forKey: "SeqraFrameCaptureAudit")
        try check(UserDefaults.standard.synchronize(), "E5 unique audit preference domain is persisted")
        print("E5_AUDIT_BUNDLE \(bundleID)")
        guard let dataPath = ProcessInfo.processInfo.environment["SEQRA_DATA_DIR"],
              dataPath.hasPrefix("/tmp/") || dataPath.hasPrefix("/private/tmp/") else {
            throw NSError(domain: "Frame audit requires an isolated data directory", code: 1)
        }
        let root = URL(fileURLWithPath: dataPath)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let database = SQLiteDatabase(databaseURL: root.appendingPathComponent("frames.sqlite"))
        let repository = try SQLitePlannerRepository(database: database)
        var tasks: [PlannerTask] = []
        let day = Date(timeIntervalSince1970: 1787529600)
        for index in 0..<65 {
            guard let id = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1)) else {
                throw NSError(domain: "Invalid fixed audit UUID", code: 1)
            }
            tasks.append(PlannerTask(id: id, title: "Frame fixture \(index)", owner: "测试", start: day, end: day,
                order: Double(index), priority: .medium, status: .todo, noteColor: .paper, note: "", deletedAt: nil))
        }
        try repository.saveTasks(tasks)
        var writeErrors: [String] = []
        let store = PlannerStore(repository: repository, writeFailureReporter: { writeErrors.append($0) })
        let state = AppState()
        let camera = GlassFrameAuditCamera()
        let host = NSHostingView(rootView: GlassFrameAuditFixture(camera: camera, tasks: Array(tasks.prefix(64)), select: { state.selectTask($0) })
            .background(GlassFrameAuditLifetimeProbe())
            .modifier(GlassTaskPresentation()).environmentObject(store).environmentObject(state).environmentObject(ThemeManager.shared))
        let window = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 1248, height: 800), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.title = "Seqra isolated frame capture audit"
        NSApp.activate(ignoringOtherApps: true)
        try await Task.sleep(for: .milliseconds(300))
        for other in NSApp.windows where other !== window { other.orderOut(nil) }
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(400))
        try check(window.isKeyWindow, "E5 actual audit window owns keyboard focus")
        GlassFrameAuditMetrics.reset()
        for step in 1...60 {
            camera.offset = CGSize(width: 40 + step * 2, height: 60 + step)
            camera.scale = 1 + CGFloat(step) / 200
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
        try await Task.sleep(for: .milliseconds(100))
        let movement = GlassFrameAuditMetrics.snapshot()
        let mode = ProcessInfo.processInfo.environment["SEQRA_FRAME_AUDIT_MODE"] ?? "unknown"
        print("E5_METRIC mode=\(mode) cards=64 camera_steps=60 geometry_reads=\(movement.geometryReads) reduce_calls=\(movement.reduceCalls) merged_entries=\(movement.mergedEntries) state_publications=\(movement.statePublications) published_entries=\(movement.publishedEntries) anchor_resolutions=\(movement.anchorResolutions)")
        try check(movement.captured.isEmpty && movement.anchorResolutions == 0, "E5 movement alone does not open a card or resolve a selected anchor")
        if mode != "before" {
            try check(movement.geometryReads == 0 && movement.statePublications == 0,
                "E5 camera changes do not read per-card CGRects or publish a frame dictionary")
        }
        func closeEnough(_ actual: CGRect?, _ expected: CGRect, label: String) throws {
            guard let actual else { throw NSError(domain: label + " missing source", code: 1) }
            let differences = [actual.minX - expected.minX, actual.minY - expected.minY, actual.width - expected.width, actual.height - expected.height]
            print("E5_RECT \(label) actual=\(actual) expected=\(expected)")
            try check(differences.allSatisfy { abs($0) < 0.1 }, label)
        }
        func detailProbe(in view: NSView) -> NSView? {
            if view.identifier?.rawValue == "seqra-task-detail-card" { return view }
            return view.subviews.lazy.compactMap { detailProbe(in: $0) }.first
        }
        func clickSource(_ frame: CGRect) throws {
            let location = host.convert(NSPoint(x: frame.midX, y: frame.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let event = NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) else {
                    throw NSError(domain: "Frame audit mouse event unavailable", code: 1)
                }
                NSApp.postEvent(event, atStart: false)
            }
        }
        func assertPresentation(task: PlannerTask, expected: CGRect, click: Bool, label: String) async throws {
            if click { try clickSource(expected) } else { state.selectTask(task) }
            for _ in 0..<100 {
                if GlassFrameAuditMetrics.snapshot().captured[task.id] != nil { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            try closeEnough(GlassFrameAuditMetrics.snapshot().captured[task.id], expected, label: label + " captures current source")
            try await Task.sleep(for: .milliseconds(550))
            guard let panel = detailProbe(in: host) else { throw NSError(domain: "E5 expanded card missing", code: 1) }
            let expandedFrame = panel.convert(panel.bounds, to: host)
            try check(abs(expandedFrame.width - 720) < 1 && abs(expandedFrame.height - 400) < 1,
                label + " opens the production 720 by 400 card")
            camera.offset.width += 7
            camera.offset.height += 11
            try await Task.sleep(for: .milliseconds(120))
            try check(detailProbe(in: host) === panel, label + " retains detail view identity during underlying layout changes")
            try closeEnough(GlassFrameAuditMetrics.snapshot().captured[task.id], expected, label: label + " freezes source while presented")
            state.clearTaskSelection()
            try await Task.sleep(for: .milliseconds(380))
            try closeEnough(GlassFrameAuditMetrics.snapshot().closing[task.id], expected, label: label + " closes to captured source")
            try check(detailProbe(in: host) == nil, label + " removes detail overlay after closing")
        }
        let movedFrame = CGRect(x: camera.offset.width, y: camera.offset.height, width: 220 * camera.scale, height: 140 * camera.scale)
        try await assertPresentation(task: tasks[0], expected: movedFrame, click: true, label: "E5 panned and zoomed card")
        camera.offset = CGSize(width: 70, height: 90)
        camera.scale = 1.1
        try await Task.sleep(for: .milliseconds(150))
        let secondFrame = CGRect(x: camera.offset.width + 240 * camera.scale, y: camera.offset.height, width: 220 * camera.scale, height: 140 * camera.scale)
        try await assertPresentation(task: tasks[1], expected: secondFrame, click: true, label: "E5 next card after camera change")
        let fallback = CGRect(x: host.bounds.width / 2 - 240, y: host.bounds.height / 2 - 108, width: 480, height: 216)
        try await assertPresentation(task: tasks[64], expected: fallback, click: false, label: "E5 missing-source fallback")
        let complete = GlassFrameAuditMetrics.snapshot()
        print("E5_CAPTURE_METRIC mode=\(mode) source_captures=\(complete.captured.count) anchor_resolutions=\(complete.anchorResolutions) closes=\(complete.closing.count)")
        print("E5_IDENTITY_METRIC mode=\(mode) content_mounts=\(complete.contentMounts) content_unmounts=\(complete.contentUnmounts) capture_events=\(complete.captureEvents) close_events=\(complete.closeEvents)")
        try check(complete.contentMounts == 0 && complete.contentUnmounts == 0, "E5 existing content never remounts during camera movement or card transitions")
        try check(complete.captureEvents == 3 && complete.closeEvents == 3, "E5 source resolves once per presentation and remains frozen until close")
        if mode != "before" {
            try check(complete.anchorResolutions == 2, "E5 only the two selected cards resolve anchors; missing source uses fallback")
        }
        try check(writeErrors.isEmpty, "E5 isolated fixture produced no write errors")
    }
}

@MainActor
private struct GlassFrameAuditLifetimeProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        GlassFrameAuditMetrics.mount()
        return NSView()
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
    static func dismantleNSView(_ nsView: NSView, coordinator: ()) { GlassFrameAuditMetrics.unmount() }
}
