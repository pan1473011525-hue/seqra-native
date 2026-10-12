#if DEBUG
import AppKit
import SwiftUI

/// AppKit event delivery coverage, separate from the callback-only performance counters.
@MainActor
enum NativeCanvasInputValidation {
    static func run(window: NSWindow, host: NSView, store: PlannerStore, repository: SQLitePlannerRepository) async throws {
        let sampleID = SpaceCanvasPerformanceProbe.frames.keys.sorted { $0.uuidString < $1.uuidString }.first
        guard let sampleID else { throw NSError(domain: "Native canvas input: missing source frame", code: 1) }
        func source() throws -> CGRect {
            guard let frame = SpaceCanvasPerformanceProbe.frames[sampleID] else { throw NSError(domain: "Native canvas input: source disappeared", code: 1) }
            return frame
        }
        func require(_ condition: Bool, _ message: String) throws {
            guard condition else { throw NSError(domain: "Native canvas input: " + message, code: 1) }
            print("PASS_NATIVE_INPUT " + message)
        }
        let local = host.convert(CGPoint(x: 500, y: 300), to: nil)
        func key(_ code: UInt16, _ text: String) throws {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: local, modifierFlags: .command,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) else {
                throw NSError(domain: "Cannot create native key event", code: 1)
            }
            NSApp.sendEvent(event)
        }
        let initial = try source()
        try key(24, "+"); try await settle(host)
        try require(try source().width > initial.width, "NSApp.sendEvent Command-plus reaches CanvasInputMonitor")
        try key(27, "-"); try await settle(host)
        try require(abs(try source().width - initial.width) < 0.01, "NSApp.sendEvent Command-minus restores zoom")
        try key(29, "0"); try await settle(host)
        try require(abs(SpaceCanvasPerformanceProbe.nativeScale - 1) < 0.0001, "NSApp.sendEvent Command-zero resets zoom")

        guard let relayPath = ProcessInfo.processInfo.environment["SEQRA_NATIVE_EVENT_RELAY"], let bundleID = Bundle.main.bundleIdentifier else {
            throw NSError(domain: "Native inputs require the guarded external event relay", code: 1)
        }
        let relay = URL(fileURLWithPath: relayPath)
        func screenPoint(_ point: CGPoint) -> CGPoint {
            let screen = window.convertPoint(toScreen: host.convert(point, to: nil))
            return CGPoint(x: screen.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - screen.y)
        }
        func action(_ kind: String, _ point: CGPoint, dx: Int = 0, dy: Int = 0, delay: Double = 0.07) -> [String: Any] {
            ["kind": kind, "x": point.x, "y": point.y, "dx": dx, "dy": dy, "delay": delay]
        }
        func post(_ actions: [[String: Any]]) async throws {
            let response = relay.appendingPathComponent("response.json")
            if FileManager.default.fileExists(atPath: response.path) { try FileManager.default.removeItem(at: response) }
            let request: [String: Any] = ["bundle": bundleID, "pid": Int(ProcessInfo.processInfo.processIdentifier), "window": window.windowNumber, "actions": actions]
            try JSONSerialization.data(withJSONObject: request).write(to: relay.appendingPathComponent("request.json"), options: .atomic)
            let deadline = ContinuousClock.now + .seconds(8)
            while !FileManager.default.fileExists(atPath: response.path) && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
            let responseValue = try JSONSerialization.jsonObject(with: Data(contentsOf: response))
            guard let result = responseValue as? [String: Any], result["ok"] as? Bool == true else { throw NSError(domain: "External native event relay: \(responseValue)", code: 1) }
        }
        let point = screenPoint(CGPoint(x: 500, y: 300))
        let scrollBefore = try source()
        try await post([action("scroll", point, dx: 9, dy: 7)])
        try await settle(host)
        let scrollAfter = try source(), scrollDelta = SpaceCanvasPerformanceProbe.nativeScrollDelta
        try require(SpaceCanvasPerformanceProbe.nativeScrollCount > 0 && scrollDelta != .zero,
            "WindowServer scrollWheel reaches CanvasInputMonitor through NSApp")
        try require(abs(scrollAfter.minX - scrollBefore.minX - scrollDelta.width) < 0.01 && abs(scrollAfter.minY - scrollBefore.minY - scrollDelta.height) < 0.01,
            "posted scrollWheel translates actual source frames by received event deltas")
        let middleBefore = try source()
        let dragged = CGPoint(x: point.x + 11, y: point.y - 13)
        try await post([action("middleDown", point), action("middleDrag", dragged, dx: 11, dy: -13), action("middleUp", dragged)])
        try await settle(host)
        let middleAfter = try source(), middleDelta = SpaceCanvasPerformanceProbe.nativeMiddleDelta
        try require(SpaceCanvasPerformanceProbe.nativeMiddleCount > 0 && middleDelta != .zero,
            "WindowServer middle-button down-drag-up reaches CanvasInputMonitor")
        try require(abs(middleAfter.minX - middleBefore.minX - middleDelta.width) < 0.01 && abs(middleAfter.minY - middleBefore.minY - middleDelta.height) < 0.01,
            "middle-button session pans actual source frames by received event deltas")

        let map = SpaceCanvasPerformanceProbe.nativeMapFrame
        try require(map.width > 0 && map.height > 0, "actual minimap frame is present")
        let click = screenPoint(CGPoint(x: map.minX + 40, y: map.minY + 35))
        let offsetBeforeMap = SpaceCanvasPerformanceProbe.nativeOffset
        try await post([action("move", click), action("down", click), action("up", click)])
        try await settle(host)
        try require(SpaceCanvasPerformanceProbe.nativeOffset != offsetBeforeMap,
            "posted native mouse down/up reaches the minimap drag gesture and navigates camera")
        let candidates = store.tasks.compactMap { task -> (PlannerTask, CGRect)? in
            guard task.spaceModuleID != nil, let frame = SpaceCanvasPerformanceProbe.frames[task.id],
                CGRect(x: 20, y: 100, width: 1060, height: 500).contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
            return (task, frame)
        }.sorted { $0.1.midX < $1.1.midX }
        guard let from = candidates.first, let to = candidates.last(where: { $0.0.spaceModuleID != from.0.spaceModuleID }) else {
            throw NSError(domain: "No two visible native drag targets", code: 1)
        }
        let start = screenPoint(CGPoint(x: from.1.midX, y: from.1.midY)), end = screenPoint(CGPoint(x: to.1.midX, y: to.1.midY))
        var dragActions = [action("move", start), action("down", start, delay: 0.2)]
        for step in 1...12 {
            let fraction = Double(step) / 12
            dragActions.append(action("drag", CGPoint(x: start.x + (end.x-start.x)*fraction, y: start.y + (end.y-start.y)*fraction), delay: 0.06))
        }
        dragActions.append(action("up", end, delay: 0.3))
        try await post(dragActions); try await settle(host)
        let persisted = try repository.loadTasks().first { $0.id == from.0.id }
        try require(persisted?.spaceModuleID == to.0.spaceModuleID && store.tasks.first(where: { $0.id == from.0.id })?.spaceModuleID == to.0.spaceModuleID,
            "real system drag/drop persists the destination module in isolated SQLite")
        do { try await post([["kind": "capture", "x": 0, "y": 0, "name": "canvas.png"]]) }
        catch { print("SCREENSHOT_UNVERIFIED canvas: \(error)") }
        SpaceCanvasPerformanceProbe.setMode?(true); try await settle(host)
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.documentView != nil { return scroll }
            for child in view.subviews { if let scroll = findScroll(child) { return scroll } }
            return nil
        }
        guard let scroll = findScroll(host), let scroller = scroll.verticalScroller as? SeqraLightScroller else {
            throw NSError(domain: "No actual custom list scroller", code: 1)
        }
        var began = action("scroll", point, dy: -100, delay: 0.06); began["phase"] = 1
        var changed = action("scroll", point, dy: -100, delay: 0.06); changed["phase"] = 2
        try await post([began, changed]); try await Task.sleep(for: .milliseconds(220))
        print("NATIVE_SCROLLER active=\(scroller.isActivityVisible) alpha=\(scroller.alphaValue) style=\(scroll.scrollerStyle.rawValue) origin=\(scroll.contentView.bounds.origin)")
        try require(scroll.contentView.bounds.origin.y > 0 && scroller.isActivityVisible && scroller.alphaValue > 0,
            "posted list live-scroll reveals the custom overlay knob")
        do { try await post([["kind": "capture", "x": 0, "y": 0, "name": "list-scrolling.png"]]) }
        catch { print("SCREENSHOT_UNVERIFIED list scrolling: \(error)") }
        var ended = action("scroll", point, delay: 0.06); ended["phase"] = 4
        try await post([ended]); try await Task.sleep(for: .seconds(2))
        try require(!scroller.isActivityVisible && scroller.alphaValue < 0.01, "custom overlay knob fades after native scrolling ends")
        do { try await post([["kind": "capture", "x": 0, "y": 0, "name": "list-stopped.png"]]) }
        catch { print("SCREENSHOT_UNVERIFIED list stopped: \(error)") }
        print("NATIVE_OFFSCREEN_DRAG_UNVERIFIED: the successful system drag stayed onscreen; source lifetime during simultaneous offscreen camera panning is not proven")
        print("SEQRA_NATIVE_CANVAS_INPUT_TESTS_PASSED")
    }

    private static func settle(_ host: NSView) async throws {
        try await Task.sleep(for: .milliseconds(400)); host.layoutSubtreeIfNeeded()
        let deadline = ContinuousClock.now + .seconds(3)
        while ProcessInfo.processInfo.arguments.contains("--expect-virtualized-canvas") && SpaceCanvasPerformanceProbe.measurementsActive && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20)); host.layoutSubtreeIfNeeded()
        }
        try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
    }
}
#endif
