import AppKit
import XCTest

@MainActor
final class ScrollOverlayMetricsTests: XCTestCase {
    func testCustomScrollersKeepOverlayContentWidth() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 320), styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 360, height: 320))
        scroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 960))
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.scrollerStyle = .overlay
        window.contentView = scroll
        scroll.tile()
        let originalSize = scroll.contentSize
        SeqraScrollAppearance.apply(to: window)
        scroll.tile()
        print("SCROLLER_METRICS before=\(originalSize) after=\(scroll.contentSize) overlay=\(scroll.scrollerStyle == .overlay)")
        XCTAssertTrue(scroll.verticalScroller is SeqraLightScroller)
        XCTAssertTrue(scroll.horizontalScroller is SeqraLightScroller)
        XCTAssertEqual(scroll.scrollerStyle, .overlay)
        XCTAssertEqual(scroll.contentSize, originalSize, "Custom scrollers must not reserve a legacy 17-point gutter")
    }
}
