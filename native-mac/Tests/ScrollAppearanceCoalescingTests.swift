import AppKit
import XCTest

@MainActor
final class ScrollAppearanceCoalescingTests: XCTestCase {
    func testBurstScansAndLateScrollView() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        for _ in 0..<20 {
            let column = NSView()
            for _ in 0..<25 { column.addSubview(NSView()) }
            root.addSubview(column)
        }
        window.contentView = root
        SeqraScrollAppearance.apply(to: window)
        try await Task.sleep(for: .milliseconds(150))
        var scans = 0
        var visits = 0
        SeqraScrollAppearance.viewVisitObserverForTesting = { view in
            if view === root { scans += 1 }
            if view.window === window { visits += 1 }
        }
        defer {
            SeqraScrollAppearance.viewVisitObserverForTesting = nil
            window.close()
        }
        for _ in 0..<120 {
            NotificationCenter.default.post(name: NSWindow.didUpdateNotification, object: window)
        }
        // Add a native scroll view after the burst, while a coalesced scan is pending.
        try await Task.sleep(for: .milliseconds(40))
        let lateScroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        lateScroll.hasVerticalScroller = true
        lateScroll.hasHorizontalScroller = true
        root.addSubview(lateScroll)
        NotificationCenter.default.post(name: NSWindow.didUpdateNotification, object: window)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(lateScroll.verticalScroller is SeqraLightScroller)
        XCTAssertTrue(lateScroll.horizontalScroller is SeqraLightScroller)
        let baseline = ProcessInfo.processInfo.environment["SEQRA_SCAN_BASELINE"] == "1"
        if baseline { XCTAssertGreaterThanOrEqual(scans, 121) }
        else { XCTAssertLessThanOrEqual(scans, 3) }
        XCTAssertGreaterThan(scans, 0)
        print("E6_METRIC mode=\(baseline ? "before" : "after") updates=121 initial_fixture_nodes=521 scans=\(scans) visited_nodes=\(visits) late_scroll_configured=true")
    }
}
