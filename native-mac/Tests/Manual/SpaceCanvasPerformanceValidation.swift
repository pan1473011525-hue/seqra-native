#if DEBUG
import AppKit
import CryptoKit
import SwiftUI

@MainActor
enum SpaceCanvasPerformanceProbe {
    static var active = false
    static var bodies = 0
    static var metrics = 0
    static var metricsNanos: UInt64 = 0
    static var queries = 0
    static var cards = 0
    static var rowBuilds = 0
    static var worldReads = 0
    static var lastMeasuredCount = 0
    static var freezeEvents = 0
    static var measurementsActive = true
    static func worldFrame(_ proxy: GeometryProxy) -> CGRect {
        if active { worldReads += 1 }
        return proxy.frame(in: .named("space-canvas-world"))
    }
    static var mounted: Set<UUID> = []
    static var nativeDropTarget: UUID?
    static var observedDragSource: UUID?
    static var dragSourceReachedOutside = false
    static var dragSourceUnmountedWhilePressed = false
    static var dragModuleByID: [UUID: UUID] = [:]
    static weak var dragWindow: NSWindow?
    static weak var dragHost: NSView?
    static var dragFeedbackURL: URL?
    static var frames: [UUID: CGRect] = [:] {
        didSet {
            guard let id = observedDragSource, NSEvent.pressedMouseButtons & 1 != 0, let frame = frames[id],
                let window = dragWindow, let host = dragHost, let feedback = dragFeedbackURL else { return }
            // Compare the actual rendered source with the camera's viewport and 160-point overscan.
            let viewport = CGRect(x: 0, y: 53, width: host.bounds.width, height: host.bounds.height - 53)
            let outside = !frame.intersects(viewport.insetBy(dx: -160, dy: -160))
            if outside {
                dragSourceReachedOutside = true
                if !mounted.contains(id) { dragSourceUnmountedWhilePressed = true }
            }
            let candidates = frames.filter { entry in
                entry.key != id && dragModuleByID[entry.key] != nil && dragModuleByID[entry.key] != dragModuleByID[id] &&
                    mounted.contains(entry.key) && viewport.insetBy(dx: 30, dy: 30).contains(CGPoint(x: entry.value.midX, y: entry.value.midY))
            }.sorted { $0.key.uuidString < $1.key.uuidString }
            var result: [String: Any] = ["source": id.uuidString, "outside": outside, "mounted": mounted.contains(id), "sourceX": frame.minX, "sourceY": frame.minY]
            if let target = candidates.first {
                let screen = window.convertPoint(toScreen: host.convert(CGPoint(x: target.value.midX, y: target.value.midY), to: nil))
                result["target"] = target.key.uuidString
                result["targetModule"] = dragModuleByID[target.key]?.uuidString
                result["targetedModule"] = nativeDropTarget?.uuidString
                result["x"] = screen.x
                result["y"] = (NSScreen.screens.first?.frame.maxY ?? 0) - screen.y
            }
            do { try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]).write(to: feedback, options: .atomic) }
            catch { print("NATIVE_DRAG_FEEDBACK_WRITE_FAILED: \(error)") }
        }
    }
    static var pan: ((CGSize) -> Void)?
    static var zoomIn: (() -> Void)?
    static var zoomOut: (() -> Void)?
    static var resetZoom: (() -> Void)?
    static var setMode: ((Bool) -> Void)?
    static var nativeOffset = CGSize.zero
    static var nativeScale: CGFloat = 1
    static var nativeMapFrame = CGRect.zero
    static var nativeScrollDelta = CGSize.zero
    static var nativeMiddleDelta = CGSize.zero
    static var nativeScrollCount = 0
    static var nativeMiddleCount = 0
    static var camera = ""
    static var connectors = ""
    static func recordBody() { if active { bodies += 1 } }
    static func reset() { bodies = 0; metrics = 0; queries = 0; cards = 0; rowBuilds = 0; metricsNanos = 0; worldReads = 0 }
    static func counts(_ phase: String, nanos: UInt64 = 0) {
        print("SPACE_PERF phase=\(phase) bodies=\(bodies) metrics=\(metrics) queries=\(queries) cards=\(cards) rows=\(rowBuilds) worldReads=\(worldReads) mounted=\(mounted.count) measured=\(lastMeasuredCount) freezes=\(freezeEvents) metric_ns=\(metricsNanos) elapsed_ns=\(nanos)")
    }
}

@MainActor
struct SpaceCanvasPerformanceCardProbe: ViewModifier {
    let id: UUID
    func body(content: Content) -> some View {
        content.onAppear { if SpaceCanvasPerformanceProbe.active { SpaceCanvasPerformanceProbe.mounted.insert(id) } }
            .onDisappear {
                if SpaceCanvasPerformanceProbe.observedDragSource == id && NSEvent.pressedMouseButtons & 1 != 0 {
                    SpaceCanvasPerformanceProbe.dragSourceUnmountedWhilePressed = true
                }
                SpaceCanvasPerformanceProbe.mounted.remove(id)
            }
    }
}

@MainActor
enum SpaceCanvasPerformanceValidation {
    static func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw NSError(domain: "SpaceCanvasPerformance: " + message, code: 1) }
        print("PASS " + message)
    }

    static func run() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seqra-space-performance-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { print("Fixture cleanup failed: \(error)") } }
        let database = SQLiteDatabase(databaseURL: root.appendingPathComponent("fixture.sqlite"))
        let repository = try SQLitePlannerRepository(database: database)
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID.hasPrefix("com.seqra.audit.") else {
            throw NSError(domain: "Performance fixture requires an isolated audit bundle ID", code: 1)
        }
        let domain = bundleID + ".status"
        guard let defaults = UserDefaults(suiteName: domain) else { throw NSError(domain: "Cannot open fixture preferences", code: 1) }
        defer { defaults.removePersistentDomain(forName: domain); UserDefaults.standard.removePersistentDomain(forName: bundleID) }
        print("SPACE_ISOLATION bundle_id=\(bundleID) database=\(database.databaseURL.path)")
        let store = PlannerStore(repository: repository, writeFailureReporter: { message in print("WRITE_FAILURE \(message)") }, statusPreferences: defaults)
        func id(_ value: Int) throws -> UUID {
            guard let result = UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", value)) else {
                throw NSError(domain: "Invalid deterministic fixture ID", code: 1)
            }
            return result
        }
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let space = ProjectRecord(id: try id(1), name: "画布稳定性工作区", description: "固定 600 任务 / 12 分支 / 6 未分配任务", createdAt: date, updatedAt: date, deletedAt: nil)
        let modules = try (0..<12).map { index in
            SpaceModuleRecord(id: try id(index + 10), spaceID: space.id, name: "分支 \(index + 1)", sortOrder: Double(index), createdAt: date, updatedAt: date, deletedAt: nil)
        }
        let tasks = try (0..<600).map { index -> PlannerTask in
            var task = PlannerTask(id: try id(index + 100), title: index % 3 == 0 ? "中英文任务 \(index) / Verify wrapped title preserves canvas coordinates" : "任务 \(index)", owner: "我", start: date, end: date.addingTimeInterval(Double(index % 17) * 86400), order: Double(index), priority: .medium, status: index % 7 == 0 ? .done : .todo, noteColor: .paper, note: "固定隔离基准正文", deletedAt: nil)
            task.createdAt = date; task.updatedAt = date
            task.spaceID = space.id
            task.spaceModuleID = index < 594 ? modules[index % modules.count].id : nil
            return task
        }
        store.spaces = [space]; store.spaceModules = modules; store.tasks = tasks
        let canonical = tasks.map { "\($0.id)|\($0.title)|\($0.order)|\($0.spaceModuleID?.uuidString ?? "nil")|\($0.status.rawValue)" }.joined(separator: "\n")
        let hash = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        print("SPACE_FIXTURE count=600 branches=12 unassigned=6 sha256=\(hash)")
        let state = AppState(); state.selectSpace(space.id)
        SpaceCanvasPerformanceProbe.active = true
        defer { SpaceCanvasPerformanceProbe.active = false; SpaceCanvasPerformanceProbe.pan = nil; SpaceCanvasPerformanceProbe.setMode = nil }
        let host = NSHostingView(rootView: SpacePage().environmentObject(store).environmentObject(state)
            .coordinateSpace(name: "glass-window")
            .onPreferenceChange(TaskSourceFrames.self) { SpaceCanvasPerformanceProbe.frames = $0 })
        let window = NSWindow(contentRect: NSRect(x: 120, y: 100, width: 1100, height: 800), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        let start = DispatchTime.now().uptimeNanoseconds
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        try await settle(host)
        SpaceCanvasPerformanceProbe.counts("initial", nanos: DispatchTime.now().uptimeNanoseconds - start)
        try require(SpaceCanvasPerformanceProbe.frames.count == 600, "all task sources have layout frames")
        if ProcessInfo.processInfo.arguments.contains("--expect-virtualized-canvas") {
            try require(SpaceCanvasPerformanceProbe.lastMeasuredCount == 600, "all 600 current-generation layouts are cached before measuring views detach")
        }
        guard let pan = SpaceCanvasPerformanceProbe.pan, let zoomIn = SpaceCanvasPerformanceProbe.zoomIn,
              let zoomOut = SpaceCanvasPerformanceProbe.zoomOut, let reset = SpaceCanvasPerformanceProbe.resetZoom else {
            throw NSError(domain: "Canvas input monitor missing", code: 1)
        }
        let initialFrames = SpaceCanvasPerformanceProbe.frames
        try dumpFrames("initial", root: root)
        SpaceCanvasPerformanceProbe.reset()
        let panStart = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<30 {
            pan(CGSize(width: -4, height: -3))
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(16))
        }
        try await settle(host)
        SpaceCanvasPerformanceProbe.counts("pan30", nanos: DispatchTime.now().uptimeNanoseconds - panStart)
        if ProcessInfo.processInfo.arguments.contains("--expect-camera-isolation") {
            try require(SpaceCanvasPerformanceProbe.bodies == 0 && SpaceCanvasPerformanceProbe.metrics == 0 && SpaceCanvasPerformanceProbe.queries == 0,
                "panning does not rebuild the data page or derive task layout")
            try require(SpaceCanvasPerformanceProbe.worldReads == 0, "panning does not remeasure world layout geometry")
        }
        for (id, frame) in initialFrames {
            guard let after = SpaceCanvasPerformanceProbe.frames[id] else { throw NSError(domain: "Missing panned source", code: 1) }
            try requireClose(after, frame.offsetBy(dx: -120, dy: -90), "panned task \(id)")
        }
        print("PASS 600 task frames translate by exactly (-120,-90)")
        try dumpFrames("pan30", root: root)
        if ProcessInfo.processInfo.arguments.contains("--expect-virtualized-canvas") {
            try require(SpaceCanvasPerformanceProbe.mounted.count < 600, "offscreen heavy cards are dormant while all source slots remain")
        }
        // Move the root and connector layer into the actual viewport before comparing draw inputs.
        pan(CGSize(width: 120, height: 2300))
        try await settle(host); try dumpFrames("root_visible", root: root)
        for _ in 0..<3 { zoomIn() }
        try await settle(host); try dumpFrames("zoom130", root: root)
        for _ in 0..<8 { zoomOut() }
        try await settle(host); try dumpFrames("zoom50", root: root)
        reset(); try await settle(host); try dumpFrames("reset100", root: root)
        let restoredFrames = SpaceCanvasPerformanceProbe.frames
        for (id, frame) in restoredFrames {
            guard let before = initialFrames[id] else { throw NSError(domain: "Unexpected reset source", code: 1) }
            try requireClose(frame, before.offsetBy(dx: 0, dy: 2210), "reset task \(id)")
        }
        print("PASS zoom reset preserves panned world origin and all task sizes")
        SpaceCanvasPerformanceProbe.counts("zoom_reflow")
        if ProcessInfo.processInfo.arguments.contains("--expect-camera-isolation") {
            try require(SpaceCanvasPerformanceProbe.bodies == 0 && SpaceCanvasPerformanceProbe.metrics == 0 && SpaceCanvasPerformanceProbe.queries == 0,
                "zoom reflows text without recomputing the data snapshot")
        }
        SpaceCanvasPerformanceProbe.reset()
        var updated = tasks[257]; updated.title = "修改后的布局标题 / changed title remains wrapped and selectable"
        store.tasks[257] = updated
        try await settle(host)
        SpaceCanvasPerformanceProbe.counts("single_title_update")
        try dumpFrames("title_update", root: root)
        var changedOffscreen = store.tasks[500]
        changedOffscreen.title = "离屏任务的更长标题 / offscreen title wraps after cache invalidation"
        changedOffscreen.status = .done
        changedOffscreen.order = -10
        store.tasks[500] = changedOffscreen
        try await settle(host); try dumpFrames("offscreen_reflow", root: root)
        let offscreenSource = SpaceCanvasPerformanceProbe.frames[changedOffscreen.id]
        state.selectTask(changedOffscreen); try await settle(host)
        try require(SpaceCanvasPerformanceProbe.frames[changedOffscreen.id] == offscreenSource,
            "selection of a formerly offscreen task preserves its source slot")
        state.clearTaskSelection(); try await settle(host)
        UserDefaults.standard.set(false, forKey: "SpacePage.canvasShowsCompleted")
        try await settle(host)
        try require(SpaceCanvasPerformanceProbe.frames.count == store.tasks.filter { $0.status != .done }.count,
            "completed filtering invalidates and remeasures exactly the visible task set")
        try dumpFrames("hide_completed", root: root)
        UserDefaults.standard.set(true, forKey: "SpacePage.canvasShowsCompleted")
        try await settle(host); try dumpFrames("show_completed", root: root)
        try require(SpaceCanvasPerformanceProbe.frames.count == 600, "restoring completed tasks restores all source slots")
        // Actual context selection must continue to preserve the originating frame.
        guard let visible = store.tasks.first(where: { task in
            guard let frame = SpaceCanvasPerformanceProbe.frames[task.id] else { return false }
            return frame.intersects(CGRect(x: 0, y: 60, width: 1100, height: 600))
        }) else { throw NSError(domain: "No visible task to select", code: 1) }
        let source = SpaceCanvasPerformanceProbe.frames[visible.id]
        state.selectTask(visible); try await settle(host)
        try require(state.selectedTask?.id == visible.id && SpaceCanvasPerformanceProbe.frames[visible.id] == source, "selection preserves the task source frame")
        state.clearTaskSelection(); try await settle(host)
        for _ in 0..<3 { SpaceCanvasPerformanceProbe.zoomIn?() }
        try await settle(host)
        let frameBeforeList = SpaceCanvasPerformanceProbe.frames[tasks[0].id]
        SpaceCanvasPerformanceProbe.reset()
        SpaceCanvasPerformanceProbe.setMode?(true); try await settle(host)
        SpaceCanvasPerformanceProbe.counts("list_initial")
        try require(SpaceCanvasPerformanceProbe.rowBuilds > 0, "list mode renders actual task rows")
        SpaceCanvasPerformanceProbe.setMode?(false); try await settle(host)
        try dumpFrames("canvas_return", root: root)
        try require(SpaceCanvasPerformanceProbe.frames[tasks[0].id]?.width == frameBeforeList?.width,
            "canvas/list navigation preserves the current zoom")
        if ProcessInfo.processInfo.arguments.contains("--exercise-native-canvas-input") {
            try repository.saveWorkspaceChanges(spaces: store.spaces, spaceModules: store.spaceModules, tasks: store.tasks)
            try await NativeCanvasInputValidation.run(window: window, host: host, store: store, repository: repository)
        }
        print("SEQRA_SPACE_PERFORMANCE_TESTS_PASSED")
    }

    private static func settle(_ host: NSView) async throws {
        // Let pending SwiftUI layout and the 220 ms task-layout animation finish.
        try await Task.sleep(for: .milliseconds(350))
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        host.layoutSubtreeIfNeeded()
        if ProcessInfo.processInfo.arguments.contains("--expect-virtualized-canvas") {
            let deadline = ContinuousClock.now + .seconds(3)
            while SpaceCanvasPerformanceProbe.measurementsActive && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
                host.layoutSubtreeIfNeeded()
            }
            try require(!SpaceCanvasPerformanceProbe.measurementsActive, "layout measurement reaches a complete stable generation")
            // Apply the state change that physically removes the measuring backgrounds.
            try await Task.sleep(for: .milliseconds(40))
            host.layoutSubtreeIfNeeded()
        }
    }
    private static func requireClose(_ actual: CGRect, _ expected: CGRect, _ message: String) throws {
        guard abs(actual.minX - expected.minX) < 0.01, abs(actual.minY - expected.minY) < 0.01,
              abs(actual.width - expected.width) < 0.01, abs(actual.height - expected.height) < 0.01 else {
            throw NSError(domain: "\(message): actual=\(actual) expected=\(expected)", code: 1)
        }
    }
    private static func dumpFrames(_ phase: String, root: URL) throws {
        let output = ProcessInfo.processInfo.environment["SEQRA_PERF_OUTPUT"].map { URL(fileURLWithPath: $0) } ?? root
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let lines = SpaceCanvasPerformanceProbe.frames.sorted { $0.key.uuidString < $1.key.uuidString }.map {
            "\($0.key.uuidString) \($0.value.minX) \($0.value.minY) \($0.value.width) \($0.value.height)"
        }
        try (lines.joined(separator: "\n") + "\n").write(to: output.appendingPathComponent(phase + ".frames"), atomically: true, encoding: .utf8)
        print("SPACE_GEOMETRY phase=\(phase) camera=\(SpaceCanvasPerformanceProbe.camera) connectors=\(SpaceCanvasPerformanceProbe.connectors)")
    }
}
#endif
