from pathlib import Path
import sys
root=Path(sys.argv[1]); p=root/'native-mac/Seqra/SpacePage.swift'; s=p.read_text()
s=s.replace('        }, isTargeted: { isTargeted in\n', '        }, isTargeted: { isTargeted in\n            if isTargeted { SpaceCanvasPerformanceProbe.nativeDropTarget = module.id }\n            else if SpaceCanvasPerformanceProbe.nativeDropTarget == module.id { SpaceCanvasPerformanceProbe.nativeDropTarget = nil }\n', 1)
s=s.replace('    private var viewMode: SpacePageViewMode {', '    #if DEBUG\n    @State private var performanceListMode: Bool?\n    #endif\n\n    private var viewMode: SpacePageViewMode {\n        #if DEBUG\n        if let performanceListMode { return performanceListMode ? .list : .canvas }\n        #endif',1)
s=s.replace('        SpacePageViewMode(rawValue: viewModeRaw)', '        return SpacePageViewMode(rawValue: viewModeRaw)',1)
s=s.replace('    var body: some View {\n        Group {','    var body: some View {\n        #if DEBUG\n        let _ = SpaceCanvasPerformanceProbe.recordBody()\n        #endif\n        Group {',1)
s=s.replace('            let arguments = ProcessInfo.processInfo.arguments','            if SpaceCanvasPerformanceProbe.active {\n                SpaceCanvasPerformanceProbe.setMode = { performanceListMode = $0 }\n            }\n            let arguments = ProcessInfo.processInfo.arguments',1)
s=s.replace('''    private func tasksFor(_ module: SpaceModuleRecord) -> [PlannerTask] {
        presentationSorted''','''    private func tasksFor(_ module: SpaceModuleRecord) -> [PlannerTask] {
        #if DEBUG
        if SpaceCanvasPerformanceProbe.active { SpaceCanvasPerformanceProbe.queries += 1 }
        #endif
        return presentationSorted''',1)
a=s.index('    private func canvasMetrics('); b=s.index('\n',a)
s=s[:b+1]+'''        #if DEBUG
        let perfStart = DispatchTime.now().uptimeNanoseconds
        defer {
            if SpaceCanvasPerformanceProbe.active {
                SpaceCanvasPerformanceProbe.metrics += 1
                SpaceCanvasPerformanceProbe.metricsNanos += DispatchTime.now().uptimeNanoseconds - perfStart
            }
        }
        #endif
'''+s[b+1:]
a=s.index('    private func taskCard(');b=s.index('\n',a)
s=s[:b+1]+'''        #if DEBUG
        if SpaceCanvasPerformanceProbe.active { SpaceCanvasPerformanceProbe.cards += 1 }
        #endif
'''+s[b+1:]
s=s.replace('        .contextMenu { taskContextMenu(task) }\n','        .contextMenu { taskContextMenu(task) }\n        #if DEBUG\n        .modifier(SpaceCanvasPerformanceCardProbe(id: task.id))\n        #endif\n',1)
s=s.replace('''    private func listTaskRow(_ task: PlannerTask) -> some View {
        TaskRow(''','''    private func listTaskRow(_ task: PlannerTask) -> some View {
        #if DEBUG
        if SpaceCanvasPerformanceProbe.active { SpaceCanvasPerformanceProbe.rowBuilds += 1 }
        #endif
        return TaskRow(''',1)
s=s.replace('''    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.isEnabled = isEnabled''','''    func updateNSView(_ nsView: NSView, context: Context) {
        #if DEBUG
        if SpaceCanvasPerformanceProbe.active {
            SpaceCanvasPerformanceProbe.pan = onPan
            SpaceCanvasPerformanceProbe.zoomIn = onZoomIn
            SpaceCanvasPerformanceProbe.zoomOut = onZoomOut
            SpaceCanvasPerformanceProbe.resetZoom = onResetZoom
        }
        #endif
        context.coordinator.isEnabled = isEnabled''',1)
if 'CanvasVisibilityController' in s:
 assert s.count('proxy.frame(in: .named("space-canvas-world"))') == 1, "Expected one actual world-frame lookup"
 s=s.replace('proxy.frame(in: .named("space-canvas-world"))','SpaceCanvasPerformanceProbe.worldFrame(proxy)',1)
 s=s.replace('        isMeasuring = true', '        isMeasuring = true\n        SpaceCanvasPerformanceProbe.measurementsActive = true',1)
 s=s.replace('        let expectedGeneration = generation', '        SpaceCanvasPerformanceProbe.measurementCompleted(count: measured.count)\n        let expectedGeneration = generation',1)
 s=s.replace('            self.isMeasuring = false','            SpaceCanvasPerformanceProbe.lastMeasuredCount = measured.count\n            SpaceCanvasPerformanceProbe.freezeEvents += 1\n            SpaceCanvasPerformanceProbe.measurementsActive = false\n            SpaceCanvasPerformanceProbe.measurementFreeze(count: measured.count)\n            self.isMeasuring = false',1)
 reader_end='''                            frame: SpaceCanvasPerformanceProbe.worldFrame(proxy), size: proxy.size)])
                }'''
 assert s.count(reader_end) == 1, "Expected one measuring background"
 s=s.replace(reader_end,reader_end+'''
                .onAppear { SpaceCanvasPerformanceProbe.measurementReaderAppeared(id) }
                .onDisappear { SpaceCanvasPerformanceProbe.measurementReaderDisappeared(id) }''',1)
# Snapshot the drawing inputs, not independently reconstructed expected coordinates.
s=s.replace('''            let midY = size.height / 2
            for index''','''            let midY = size.height / 2
            #if DEBUG
            if SpaceCanvasPerformanceProbe.active {
                SpaceCanvasPerformanceProbe.connectors = "count=\\(columnCount),size=\\(size),offset=\\(stackOffset),width=\\(columnWidth),gap=\\(columnSpacing)"
            }
            #endif
            for index''',1)
if 'private struct SpaceCanvasViewport' in s:
 a=s.index('private struct SpaceCanvasViewport');b=s.index('        GeometryReader { proxy in\n',a)+len('        GeometryReader { proxy in\n')
 s=s[:b]+'''            #if DEBUG
            let _ = { if SpaceCanvasPerformanceProbe.active { SpaceCanvasPerformanceProbe.camera = "offset=\\(offset),scale=\\(scale),viewport=\\(proxy.size),content=\\(metrics.contentSize)" }
                if SpaceCanvasPerformanceProbe.isInitialLayoutRecording { SpaceCanvasPerformanceProbe.recordInitialViewport(proxy.frame(in: .named("glass-window"))) }
            }()
            #endif
'''+s[b:]
else:
 a=s.index('        return ZStack(alignment: .topLeading) {',s.index('    private func canvasView('))
 s=s[:a]+'''        #if DEBUG
        if SpaceCanvasPerformanceProbe.active { SpaceCanvasPerformanceProbe.camera = "offset=\\(canvasOffset),scale=\\(canvasScale),viewport=\\(viewportSize),content=\\(CGSize(width: contentWidth / canvasScale, height: contentHeight / canvasScale))" }
        #endif
'''+s[a:]
if 'CanvasVisibilityController' in s:
 s += r"""
#if DEBUG
@MainActor
enum SpaceCanvasControllerValidation {
    static func run() async throws {
        let controller = CanvasVisibilityController()
        let first = UUID(), second = UUID()
        var firstGeneration: UInt64?, secondGeneration: UInt64?
        controller.observe(first) { _, _, generation in firstGeneration = generation }
        guard let initial = firstGeneration else { throw NSError(domain: "Initial measurement not active", code: 1) }
        func geometry(_ generation: UInt64) -> CanvasItemGeometry {
            CanvasItemGeometry(generation: generation, frame: CGRect(x: 0, y: 0, width: 240, height: 60), size: CGSize(width: 240, height: 60))
        }
        controller.update([first: geometry(initial)])
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(firstGeneration == nil, "complete layout detaches its measuring view")
        controller.observe(second) { _, _, generation in secondGeneration = generation }
        guard let reopened = secondGeneration else { throw NSError(domain: "New observer failed to reopen measurement", code: 1) }
        try SpaceCanvasPerformanceValidation.require(reopened != initial, "new observer after freeze opens a fresh generation")
        controller.update([first: geometry(initial), second: geometry(initial)])
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(secondGeneration == reopened, "stale generation preferences cannot freeze a new layout")
        controller.update([first: geometry(reopened)])
        controller.remove(second)
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(firstGeneration == nil, "removing an unmeasured observer allows the complete remainder to freeze")
        let interrupted = CanvasVisibilityController()
        let item = UUID()
        var currentGeneration: UInt64?
        var detachCount = 0
        interrupted.observe(item) { _, _, generation in
            currentGeneration = generation
            if generation == nil { detachCount += 1 }
        }
        guard let coldGeneration = currentGeneration else { throw NSError(domain: "Cold generation missing", code: 1) }
        interrupted.update([item: geometry(coldGeneration)])
        interrupted.update([item: CanvasItemGeometry(generation: coldGeneration,
            frame: CGRect(x: 0, y: 0, width: 240, height: 80), size: CGSize(width: 240, height: 80))])
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(detachCount == 1,
            "superseded same-generation freeze tasks detach only once")
        let registering = CanvasVisibilityController()
        var registeringGeneration: UInt64?
        registering.observe(first) { _, _, generation in registeringGeneration = generation }
        guard let registeringInitial = registeringGeneration else { throw NSError(domain: "Registration generation missing", code: 1) }
        registering.update([first: geometry(registeringInitial)])
        registering.observe(second) { _, _, _ in }
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(registeringGeneration == registeringInitial,
            "late unmeasured observer cancels a pending initial freeze")
        registering.update([second: geometry(registeringInitial)])
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(registeringGeneration == nil,
            "initial freeze waits for every registered observer")
        interrupted.invalidate()
        guard let animatedGeneration = currentGeneration else { throw NSError(domain: "Invalidated generation missing", code: 1) }
        interrupted.update([item: geometry(coldGeneration)])
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(currentGeneration == animatedGeneration,
            "stale initial geometry cannot complete an invalidated layout")
        interrupted.update([item: geometry(animatedGeneration)])
        try await Task.sleep(for: .milliseconds(80))
        try SpaceCanvasPerformanceValidation.require(currentGeneration == animatedGeneration,
            "subsequent layout keeps measuring during its animation")
        try await Task.sleep(for: .milliseconds(300))
        try SpaceCanvasPerformanceValidation.require(currentGeneration == nil,
            "subsequent layout detaches after the animation settlement window")
    }
}
#endif
"""
s=s.replace('                onPan?(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))', '                SpaceCanvasPerformanceProbe.nativeScrollCount += 1\n                SpaceCanvasPerformanceProbe.nativeScrollDelta.width += event.scrollingDeltaX\n                SpaceCanvasPerformanceProbe.nativeScrollDelta.height += event.scrollingDeltaY\n                onPan?(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))',1)
s=s.replace('                onPan?(CGSize(width: event.deltaX, height: event.deltaY))', '                SpaceCanvasPerformanceProbe.nativeMiddleCount += 1\n                SpaceCanvasPerformanceProbe.nativeMiddleDelta.width += event.deltaX\n                SpaceCanvasPerformanceProbe.nativeMiddleDelta.height += event.deltaY\n                onPan?(CGSize(width: event.deltaX, height: event.deltaY))',1)
# Native input instrumentation is separate from the measured callback benchmark.
s=s.replace('SpaceCanvasPerformanceProbe.camera = "offset=\\(offset)', 'SpaceCanvasPerformanceProbe.nativeOffset = offset; SpaceCanvasPerformanceProbe.nativeScale = scale; SpaceCanvasPerformanceProbe.camera = "offset=\\(offset)')
s=s.replace('SpaceCanvasPerformanceProbe.camera = "offset=\\(canvasOffset)', 'SpaceCanvasPerformanceProbe.nativeOffset = canvasOffset; SpaceCanvasPerformanceProbe.nativeScale = canvasScale; SpaceCanvasPerformanceProbe.camera = "offset=\\(canvasOffset)')
a=s.index('private struct CanvasOverviewMap:'); b=s.index('            let size = proxy.size',a)
s=s[:b]+'''            let _ = { if ProcessInfo.processInfo.arguments.contains("--exercise-native-canvas-input") { SpaceCanvasPerformanceProbe.nativeMapFrame = proxy.frame(in: .named("glass-window")) } }()
'''+s[b:]
p.write_text(s)
# This file is appended only to the temporary app target; no project/resource changes are needed.
p=root/'native-mac/Seqra/CoreReliabilityTests.swift';s=p.read_text()
anchor='    static func run() async {\n'
assert s.count(anchor)==1, "Cannot find the Core test entry point"
s=s.replace(anchor,anchor+r"""        if ProcessInfo.processInfo.arguments.contains("--seqra-space-performance-tests") {
            do { try await SpaceCanvasPerformanceValidation.run(); exit(0) }
            catch { print("SEQRA_SPACE_PERFORMANCE_TESTS_FAILED: \(error)"); exit(1) }
        }
""",1)
fixture=(root/'native-mac/Tests/Manual/SpaceCanvasPerformanceValidation.swift').read_text() + '\n' + (root/'native-mac/Tests/Manual/NativeCanvasInputValidation.swift').read_text()
if 'CanvasVisibilityController' in (root/'native-mac/Seqra/SpacePage.swift').read_text():
 fixture=fixture.replace('        print("SEQRA_SPACE_PERFORMANCE_TESTS_PASSED")', '        try await SpaceCanvasControllerValidation.run()\n        print("SEQRA_SPACE_PERFORMANCE_TESTS_PASSED")')
# Read both pre-E5 CGRect sources and E5 anchors for the same geometry comparison.
if 'struct TaskSourceAnchors:' in (root/'native-mac/Seqra/GlassWorkspace.swift').read_text():
 fixture=fixture.replace('.onPreferenceChange(TaskSourceFrames.self) { SpaceCanvasPerformanceProbe.frames = $0 })',""".overlayPreferenceValue(TaskSourceAnchors.self) { anchors in
                GeometryReader { proxy in
                    let _ = { SpaceCanvasPerformanceProbe.frames = anchors.mapValues { proxy[$0] } }()
                    Color.clear.allowsHitTesting(false)
                }
            })""",1)
 if 'struct TaskSourceAnchor {' in (root/'native-mac/Seqra/GlassWorkspace.swift').read_text():
  fixture=fixture.replace('anchors.mapValues { proxy[$0] }', 'anchors.mapValues { proxy[$0.bounds] }', 1)
s+='\n'+fixture
p.write_text(s)
