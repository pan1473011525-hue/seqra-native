#if DEBUG
import AppKit
import SwiftUI

/// AppKit event delivery coverage, separate from the callback-only performance counters.
@MainActor
enum NativeCanvasInputValidation {
    static func run(window: NSWindow, host: NSView, store: PlannerStore, repository: SQLitePlannerRepository) async throws {
        // Match the production window configurator, including late-created scroll views.
        SeqraScrollAppearance.apply(to: window)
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
            let deadline = ContinuousClock.now + .seconds(12)
            while !FileManager.default.fileExists(atPath: response.path) && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
            let responseValue = try JSONSerialization.jsonObject(with: Data(contentsOf: response))
            guard let result = responseValue as? [String: Any], result["ok"] as? Bool == true else { throw NSError(domain: "External native event relay: \(responseValue)", code: 1) }
        }
        let point = screenPoint(CGPoint(x: 500, y: 300))
        let scrollBefore = try source()
        let scrollTotalBefore = SpaceCanvasPerformanceProbe.nativeScrollDelta
        let scrollCountBefore = SpaceCanvasPerformanceProbe.nativeScrollCount
        let offsetBeforeScroll = SpaceCanvasPerformanceProbe.nativeOffset
        try await post([action("scroll", point, dx: 9, dy: 7)])
        try await settleNativeInput(host)
        let scrollAfter = try source()
        // WindowServer may expand one posted scroll into multiple smoothed events.
        // Compare all deltas actually delivered, not just the last event.
        let scrollDelta = CGSize(width: SpaceCanvasPerformanceProbe.nativeScrollDelta.width - scrollTotalBefore.width,
            height: SpaceCanvasPerformanceProbe.nativeScrollDelta.height - scrollTotalBefore.height)
        print("NATIVE_SCROLL events=\(SpaceCanvasPerformanceProbe.nativeScrollCount - scrollCountBefore) received=\(scrollDelta) frameBefore=\(scrollBefore) frameAfter=\(scrollAfter)")
        try require(abs(SpaceCanvasPerformanceProbe.nativeOffset.width - offsetBeforeScroll.width - scrollDelta.width) < 0.01 && abs(SpaceCanvasPerformanceProbe.nativeOffset.height - offsetBeforeScroll.height - scrollDelta.height) < 0.01,
            "canvas offset equals the sum of received scrollWheel deltas")
        try require(SpaceCanvasPerformanceProbe.nativeScrollCount > scrollCountBefore && scrollDelta != .zero,
            "WindowServer scrollWheel reaches CanvasInputMonitor through NSApp")
        try require(abs(scrollAfter.minX - scrollBefore.minX - scrollDelta.width) < 0.01 && abs(scrollAfter.minY - scrollBefore.minY - scrollDelta.height) < 0.01,
            "posted scrollWheel translates actual source frames by received event deltas")
        let middleBefore = try source()
        let middleTotalBefore = SpaceCanvasPerformanceProbe.nativeMiddleDelta
        let middleCountBefore = SpaceCanvasPerformanceProbe.nativeMiddleCount
        let scrollCountBeforeMiddle = SpaceCanvasPerformanceProbe.nativeScrollCount
        let dragged = CGPoint(x: point.x + 11, y: point.y - 13)
        try await post([action("middleDown", point), action("middleDrag", dragged, dx: 11, dy: -13), action("middleUp", dragged)])
        try await settle(host)
        try require(SpaceCanvasPerformanceProbe.nativeScrollCount == scrollCountBeforeMiddle, "scroll tail has ended before the middle-button session")
        let middleAfter = try source()
        let middleDelta = CGSize(width: SpaceCanvasPerformanceProbe.nativeMiddleDelta.width - middleTotalBefore.width,
            height: SpaceCanvasPerformanceProbe.nativeMiddleDelta.height - middleTotalBefore.height)
        try require(SpaceCanvasPerformanceProbe.nativeMiddleCount > middleCountBefore && middleDelta != .zero,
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
        // The system may transform a requested wheel delta into multiple accelerated events.
        // The relay reads fresh rendered frames during dragging instead of guessing a final position.
        guard let offscreenSource = store.tasks.compactMap({ task -> (PlannerTask, CGRect)? in
            guard task.spaceModuleID != nil, let frame = SpaceCanvasPerformanceProbe.frames[task.id],
                CGRect(x: 40, y: 100, width: 1020, height: 500).contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
            return (task, frame)
        }).first else { throw NSError(domain: "No visible source for offscreen drag", code: 1) }
        let feedbackURL = relay.appendingPathComponent("drag-frame.json")
        if FileManager.default.fileExists(atPath: feedbackURL.path) { try FileManager.default.removeItem(at: feedbackURL) }
        SpaceCanvasPerformanceProbe.observedDragSource = offscreenSource.0.id
        SpaceCanvasPerformanceProbe.dragSourceReachedOutside = false
        SpaceCanvasPerformanceProbe.dragSourceUnmountedWhilePressed = false
        SpaceCanvasPerformanceProbe.dragModuleByID = Dictionary(uniqueKeysWithValues: store.tasks.compactMap { task in task.spaceModuleID.map { (task.id, $0) } })
        SpaceCanvasPerformanceProbe.dragWindow = window
        SpaceCanvasPerformanceProbe.dragHost = host
        SpaceCanvasPerformanceProbe.dragFeedbackURL = feedbackURL
        defer {
            SpaceCanvasPerformanceProbe.observedDragSource = nil
            SpaceCanvasPerformanceProbe.dragFeedbackURL = nil
            SpaceCanvasPerformanceProbe.dragWindow = nil
            SpaceCanvasPerformanceProbe.dragHost = nil
        }
        let scrollCountBeforeDrag = SpaceCanvasPerformanceProbe.nativeScrollCount
        var adaptiveDrag = action("dragAndPan", screenPoint(CGPoint(x: offscreenSource.1.midX, y: offscreenSource.1.midY)))
        adaptiveDrag["source"] = offscreenSource.0.id.uuidString
        try await post([adaptiveDrag]); try await settle(host)
        let resultData = try JSONSerialization.jsonObject(with: Data(contentsOf: relay.appendingPathComponent("response.json")))
        guard let result = resultData as? [String: Any], let targetText = result["dropTarget"] as? String,
            let targetID = UUID(uuidString: targetText), let expectedModule = SpaceCanvasPerformanceProbe.dragModuleByID[targetID] else {
            throw NSError(domain: "Adaptive drag did not report a verified destination", code: 1)
        }
        try require(SpaceCanvasPerformanceProbe.nativeScrollCount > scrollCountBeforeDrag && SpaceCanvasPerformanceProbe.dragSourceReachedOutside,
            "real drag receives wheel input and carries its source beyond overscan")
        try require(!SpaceCanvasPerformanceProbe.dragSourceUnmountedWhilePressed, "pressed drag source remains mounted beyond the viewport")
        let offscreenPersisted = try repository.loadTasks().first { $0.id == offscreenSource.0.id }
        print("NATIVE_OFFSCREEN_RESULT source=\(offscreenSource.0.id) priorModule=\(String(describing: offscreenSource.0.spaceModuleID)) target=\(targetID) expectedModule=\(expectedModule) actualDBModule=\(String(describing: offscreenPersisted?.spaceModuleID))")
        try require(offscreenPersisted?.spaceModuleID == expectedModule && expectedModule != offscreenSource.0.spaceModuleID &&
            store.tasks.first(where: { $0.id == offscreenSource.0.id })?.spaceModuleID == expectedModule,
            "offscreen system drag/drop persists its independently verified destination in isolated SQLite")
        try require(store.tasks.first(where: { $0.id == targetID })?.spaceModuleID == expectedModule,
            "offscreen drag preserves the destination task module from the pre-drag snapshot")
        SpaceCanvasPerformanceProbe.observedDragSource = nil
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
        try await post([ended])
        // The inactivity timer starts a 0.18-second fade; two seconds is not its completion.
        let fadeDeadline = ContinuousClock.now + .seconds(3)
        while (scroller.isActivityVisible || scroller.alphaValue >= 0.01) && ContinuousClock.now < fadeDeadline {
            try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
        }
        try require(!scroller.isActivityVisible && scroller.alphaValue < 0.01, "custom overlay knob fades after native scrolling ends")
        do { try await post([["kind": "capture", "x": 0, "y": 0, "name": "list-stopped.png"]]) }
        catch { print("SCREENSHOT_UNVERIFIED list stopped: \(error)") }
        // Focus the real scroll responder without changing the user's global keyboard settings.
        guard let document = scroll.documentView else { throw NSError(domain: "Long list has no native document responder", code: 1) }
        try require(window.makeFirstResponder(document) && window.firstResponder === document,
            "long list document becomes the actual native keyboard responder")
        let scrollFocus = window.firstResponder
        let keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            print("NATIVE_LIST_KEY_DELIVERY code=\(event.keyCode) characters=\(String(describing: event.characters)) modifiers=\(event.modifierFlags.rawValue) window=\(event.windowNumber) auditIsKey=\(window.isKeyWindow) responder=\(String(describing: window.firstResponder))")
            return event
        }
        defer { if let keyMonitor { NSEvent.removeMonitor(keyMonitor) } }
        func nativeKey(_ code: Int) async throws {
            var down = action("keyDown", point); down["keyCode"] = code
            var up = action("keyUp", point); up["keyCode"] = code
            try await post([down, up]); try await settle(host)
        }
        let beforePageDown = scroll.contentView.bounds.origin.y
        try await nativeKey(121)
        print("NATIVE_LIST_KEY PageDown originBefore=\(beforePageDown) originAfter=\(scroll.contentView.bounds.origin.y) responderBefore=\(String(describing: scrollFocus)) responderAfter=\(String(describing: window.firstResponder)) keyWindow=\(String(describing: NSApp.keyWindow?.windowNumber)) auditWindow=\(window.windowNumber)")
        try require(scroll.contentView.bounds.origin.y > beforePageDown && window.firstResponder === scrollFocus,
            "native PageDown scrolls the long lazy list without losing its keyboard responder")
        try await nativeKey(116)
        try require(abs(scroll.contentView.bounds.origin.y - beforePageDown) < 1 && window.firstResponder === scrollFocus,
            "native PageUp returns one page and preserves the document keyboard responder")
        // Both eager and lazy lists ignore bare End in this native responder path.
        // Home is unverified; do not invent shortcut behavior as a regression requirement.
        print("NATIVE_END_HOME_NOT_VERIFIED: eager and lazy document responders do not scroll for bare End; no new shortcut behavior is introduced")
        print("SEQRA_NATIVE_CANVAS_INPUT_TESTS_PASSED")
    }

    private static func settleNativeInput(_ host: NSView) async throws {
        try await settle(host)
        let deadline = ContinuousClock.now + .seconds(3)
        var quietSince = ContinuousClock.now
        var count = SpaceCanvasPerformanceProbe.nativeScrollCount
        var offset = SpaceCanvasPerformanceProbe.nativeOffset
        var frames = SpaceCanvasPerformanceProbe.frames
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
            if count != SpaceCanvasPerformanceProbe.nativeScrollCount || offset != SpaceCanvasPerformanceProbe.nativeOffset || frames != SpaceCanvasPerformanceProbe.frames {
                count = SpaceCanvasPerformanceProbe.nativeScrollCount
                offset = SpaceCanvasPerformanceProbe.nativeOffset
                frames = SpaceCanvasPerformanceProbe.frames
                quietSince = ContinuousClock.now
            } else if ContinuousClock.now - quietSince >= .milliseconds(200) { return }
        }
        throw NSError(domain: "Native scroll did not settle within three seconds", code: 1)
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
