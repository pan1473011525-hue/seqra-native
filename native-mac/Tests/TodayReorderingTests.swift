import Foundation
import AppKit
import SwiftUI
import XCTest

@MainActor
final class TodayReorderingTests: XCTestCase {
    func testRenderedWiggleStopsAfterSessionEndsWhileProviderRemainsAlive() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                      "Active-motion rendering requires system Reduce Motion to be off")
        let previousReducedMotion = UserDefaults.standard.object(forKey: AppSettings.Keys.reduceMotion)
        UserDefaults.standard.set(false, forKey: AppSettings.Keys.reduceMotion)
        defer {
            if let previousReducedMotion {
                UserDefaults.standard.set(previousReducedMotion, forKey: AppSettings.Keys.reduceMotion)
            } else {
                UserDefaults.standard.removeObject(forKey: AppSettings.Keys.reduceMotion)
            }
        }

        _ = NSApplication.shared
        let session = TodayReorderSession()
        let host = NSHostingView(rootView: TodayWiggleRenderFixture(session: session))
        let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 360, height: 180),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Seqra isolated wiggle render test"
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        defer { session.end(); window.orderOut(nil); window.close() }
        try await Task.sleep(for: .milliseconds(250))
        let baseline = try wiggleBitmap(host)
        attachWiggleFrame(baseline.png, name: "wiggle-idle-baseline")
        try await Task.sleep(for: .milliseconds(61))
        XCTAssertEqual(try wiggleBitmap(host).pixels, baseline.pixels,
                       "The capture fixture must be stable before starting the timeline")

        let ids = makeIDs(5)
        let provider = autoreleasepool { session.itemProvider(for: ids[0], group: .focus, ids: ids) }
        session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: .focus)
        XCTAssertNotEqual(session.previewIDs, ids)
        var activeFrames: Set<Data> = []
        for index in 0..<8 {
            try await Task.sleep(for: .milliseconds(61))
            let frame = try wiggleBitmap(host)
            activeFrames.insert(frame.pixels)
            if index == 0 || index == 4 { attachWiggleFrame(frame.png, name: "wiggle-active-\(index)") }
        }
        XCTAssertGreaterThan(activeFrames.count, 1,
                             "The real TimelineView must refresh rendered pixels while the drag is active")
        XCTAssertTrue(activeFrames.contains { $0 != baseline.pixels })

        session.end()
        let endedAt = ProcessInfo.processInfo.systemUptime
        for offset in [0.35, 0.51, 0.79, 1.14] {
            let remaining = offset - (ProcessInfo.processInfo.systemUptime - endedAt)
            if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
            let frame = try wiggleBitmap(host)
            attachWiggleFrame(frame.png, name: "wiggle-ended-\(offset)")
            XCTAssertEqual(frame.pixels, baseline.pixels,
                           "At \(offset)s after ending, pixels must match the horizontal idle card with no residual motion")
        }
        withExtendedLifetime(provider) {
            XCTAssertNil(session.taskID, "The provider remains retained throughout all post-end frames")
        }
    }

    func testGridPlacementUsesActualCardWidthsAndBothSides() async {
        for width in [CGFloat(264), 600, 1_100] {
            let layout = TodayReorderLayout(width: width, columns: 2, itemHeight: 216, spacing: 24, count: 5)
            let cardWidth = (width - 24) / 2
            XCTAssertEqual(layout.itemWidth, cardWidth)
            for y in [CGFloat(1), 108, 215] {
                XCTAssertEqual(layout.destination(at: CGPoint(x: 16, y: y), sourceIndex: 4), 0)
                XCTAssertEqual(layout.destination(at: CGPoint(x: cardWidth - 16, y: y), sourceIndex: 4), 1)
                XCTAssertEqual(layout.destination(at: CGPoint(x: cardWidth + 40, y: y), sourceIndex: 4), 1)
                XCTAssertEqual(layout.destination(at: CGPoint(x: width - 16, y: y), sourceIndex: 4), 2)
            }
        }
    }

    func testGridCrossesRowsAndUsesOddTrailingCellAsLastPosition() async {
        let layout = focusLayout()
        XCTAssertEqual(layout.height, 696)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 24, y: 260), sourceIndex: 4), 2)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 280, y: 260), sourceIndex: 4), 3)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 330, y: 260), sourceIndex: 0), 2)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 580, y: 260), sourceIndex: 0), 3)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 580, y: 500), sourceIndex: 0), 4)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 24, y: 20), sourceIndex: 4), 0)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 24, y: 500), sourceIndex: 4), 4,
                       "The source opening remains a valid drop position")
    }

    func testFocusCardMidpointHasEightPointDeadBand() async {
        let layout = focusLayout()
        // At width 600 the second card spans x 312...600; its center is 456.
        for x in [CGFloat(448), 452, 456, 460, 464] {
            XCTAssertNil(layout.destination(at: CGPoint(x: x, y: 108), sourceIndex: 4))
        }
        XCTAssertEqual(layout.destination(at: CGPoint(x: 447, y: 108), sourceIndex: 4), 1)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 465, y: 108), sourceIndex: 4), 2)
        XCTAssertEqual(layout.destination(at: CGPoint(x: 456, y: 108), sourceIndex: 1), 1,
                       "Hovering over the moving source opening must not invalidate the preview")
    }

    func testStationaryPointerDoesNotRepeatedlyExchangeMovingCards() async {
        let ids = makeIDs(5)
        let session = TodayReorderSession()
        defer { session.end() }
        let cases: [(source: UUID, point: CGPoint, expected: [UUID])] = [
            (ids[0], CGPoint(x: 580, y: 20), [ids[1], ids[0], ids[2], ids[3], ids[4]]),
            (ids[0], CGPoint(x: 330, y: 260), [ids[1], ids[2], ids[0], ids[3], ids[4]]),
            (ids[0], CGPoint(x: 580, y: 500), [ids[1], ids[2], ids[3], ids[4], ids[0]]),
            (ids[4], CGPoint(x: 580, y: 20), [ids[0], ids[1], ids[4], ids[2], ids[3]])
        ]
        for item in cases {
            session.begin(taskID: item.source, group: .focus, ids: ids)
            for _ in 0..<20 {
                session.move(at: item.point, in: focusLayout(), group: .focus)
                XCTAssertEqual(session.previewIDs, item.expected)
                XCTAssertEqual(session.originalIDs, ids, "Live movement must not mutate the committed snapshot")
            }
        }
    }

    func testOrdinaryRowsMoveDownAndUpWhileHorizontalPositionIsIrrelevant() async {
        let ids = makeIDs(4)
        let layout = TodayReorderLayout(width: 700, columns: 1, itemHeight: 44, spacing: 12, count: 4)
        let session = TodayReorderSession()
        defer { session.end() }
        for x in [CGFloat(1), 350, 699] {
            session.begin(taskID: ids[0], group: .regular, ids: ids)
            session.move(at: CGPoint(x: x, y: 200), in: layout, group: .regular)
            XCTAssertEqual(session.previewIDs, [ids[1], ids[2], ids[3], ids[0]])
            session.move(at: CGPoint(x: x, y: 8), in: layout, group: .regular)
            XCTAssertEqual(session.previewIDs, ids)
            session.begin(taskID: ids[3], group: .regular, ids: ids)
            for _ in 0..<10 {
                session.move(at: CGPoint(x: x, y: 66), in: layout, group: .regular)
                XCTAssertEqual(session.previewIDs, [ids[0], ids[3], ids[1], ids[2]])
            }
        }
    }

    func testFocusOrdinaryAndCompletedGroupsCannotReorderEachOther() async {
        let ids = makeIDs(5)
        let otherIDs = makeIDs(3)
        let session = TodayReorderSession()
        defer { session.end() }
        for group in [TodayReorderGroup.focus, .regular, .completed] {
            session.begin(taskID: ids[0], group: group, ids: ids)
            for other in [TodayReorderGroup.focus, .regular, .completed] where other != group {
                session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: other)
                XCTAssertEqual(session.previewIDs, ids)
                XCTAssertEqual(session.displayedIDs(for: other, ids: otherIDs), otherIDs)
            }
            session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: group)
            let moved = [ids[1], ids[2], ids[3], ids[4], ids[0]]
            XCTAssertEqual(session.displayedIDs(for: group, ids: ids), moved)
            for other in [TodayReorderGroup.focus, .regular, .completed] where other != group {
                session.restorePreview(group: other)
                XCTAssertEqual(session.previewIDs, moved)
            }
        }
    }

    func testLeavingGroupRestoresPreviewAndCancellationReturnsCurrentCommittedOrder() async {
        let ids = makeIDs(5)
        let session = TodayReorderSession()
        defer { session.end() }
        session.begin(taskID: ids[0], group: .focus, ids: ids)
        session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: .focus)
        XCTAssertNotEqual(session.previewIDs, ids)
        session.restorePreview(group: .focus)
        XCTAssertEqual(session.previewIDs, ids)
        XCTAssertEqual(session.taskID, ids[0], "Leaving the group restores layout but allows re-entering")
        session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: .focus)
        let updatedIDs = ids + [UUID()]
        XCTAssertEqual(session.displayedIDs(for: .focus, ids: updatedIDs), updatedIDs,
                       "A changed data snapshot must not be replaced by stale drag preview IDs")
        session.end()
        XCTAssertNil(session.taskID)
        XCTAssertNil(session.group)
        XCTAssertTrue(session.previewIDs.isEmpty)
        XCTAssertTrue(session.originalIDs.isEmpty)
        XCTAssertEqual(session.displayedIDs(for: .focus, ids: updatedIDs), updatedIDs)
    }

    func testInvalidSourcesAndOutOfBoundsPositionsDoNotReorder() async {
        let ids = makeIDs(5)
        let session = TodayReorderSession()
        defer { session.end() }
        session.begin(taskID: UUID(), group: .focus, ids: ids)
        XCTAssertNil(session.taskID)
        session.begin(taskID: ids[0], group: .focus, ids: ids + [ids[0]])
        XCTAssertNil(session.taskID)
        session.begin(taskID: ids[0], group: .focus, ids: ids)
        for point in [CGPoint(x: -1, y: 50), CGPoint(x: 601, y: 50),
                      CGPoint(x: 50, y: -1), CGPoint(x: 50, y: 697),
                      CGPoint(x: CGFloat.nan, y: 50), CGPoint(x: 50, y: CGFloat.infinity)] {
            session.move(at: point, in: focusLayout(), group: .focus)
            XCTAssertEqual(session.previewIDs, ids)
        }
        let single = TodayReorderLayout(width: 600, columns: 2, itemHeight: 216, spacing: 24, count: 1)
        XCTAssertNil(single.destination(at: CGPoint(x: 580, y: 100), sourceIndex: 0))
    }

    func testProviderKeepsLivePreviewUntilReleaseThenCancelsIt() async throws {
        let ids = makeIDs(5)
        let session = TodayReorderSession()
        defer { session.end() }
        var provider: NSItemProvider? = autoreleasepool {
            session.itemProvider(for: ids[0], group: .focus, ids: ids)
        }
        weak var observedProvider = provider
        session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: .focus)
        let moved = [ids[1], ids[2], ids[3], ids[4], ids[0]]
        // Regress the former 100 ms physical-mouse poll under synthetic input.
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertNotNil(provider)
        XCTAssertEqual(session.taskID, ids[0])
        XCTAssertEqual(session.previewIDs, moved)
        provider = nil
        XCTAssertNil(observedProvider)
        await drainMainQueue()
        XCTAssertNil(session.taskID)
        XCTAssertNil(session.group)
        XCTAssertTrue(session.previewIDs.isEmpty)
        XCTAssertEqual(session.displayedIDs(for: .focus, ids: ids), ids)
    }

    func testOldProviderReleaseCannotCancelNewSessionForTheSameTask() async {
        let ids = makeIDs(5)
        let session = TodayReorderSession()
        defer { session.end() }
        var oldProvider: NSItemProvider? = autoreleasepool {
            session.itemProvider(for: ids[0], group: .focus, ids: ids)
        }
        weak var observedOldProvider = oldProvider
        session.move(at: CGPoint(x: 580, y: 500), in: focusLayout(), group: .focus)
        var currentProvider: NSItemProvider? = autoreleasepool {
            session.itemProvider(for: ids[0], group: .focus, ids: ids)
        }
        weak var observedCurrentProvider = currentProvider
        XCTAssertEqual(session.previewIDs, ids, "Restarting a drag must discard the prior draft")
        session.move(at: CGPoint(x: 580, y: 20), in: focusLayout(), group: .focus)
        let currentDraft = [ids[1], ids[0], ids[2], ids[3], ids[4]]
        oldProvider = nil
        XCTAssertNil(observedOldProvider)
        await drainMainQueue()
        XCTAssertNotNil(currentProvider)
        XCTAssertEqual(session.taskID, ids[0])
        XCTAssertEqual(session.group, .focus)
        XCTAssertEqual(session.previewIDs, currentDraft)
        currentProvider = nil
        XCTAssertNil(observedCurrentProvider)
        await drainMainQueue()
        XCTAssertNil(session.taskID)
        XCTAssertTrue(session.previewIDs.isEmpty)
    }

    private func makeIDs(_ count: Int) -> [UUID] { (0..<count).map { _ in UUID() } }

    private func focusLayout() -> TodayReorderLayout {
        TodayReorderLayout(width: 600, columns: 2, itemHeight: 216, spacing: 24, count: 5)
    }

    private func drainMainQueue() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private func wiggleBitmap(_ host: NSView) throws -> (pixels: Data, png: Data) {
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        XCTAssertFalse(bitmap.isPlanar)
        let bytes = try XCTUnwrap(bitmap.bitmapData)
        let rowLength = bitmap.pixelsWide * bitmap.bitsPerPixel / 8
        var pixels = Data(capacity: rowLength * bitmap.pixelsHigh)
        for row in 0..<bitmap.pixelsHigh {
            pixels.append(bytes.advanced(by: row * bitmap.bytesPerRow), count: rowLength)
        }
        return (pixels, try XCTUnwrap(bitmap.representation(using: .png, properties: [:])))
    }

    private func attachWiggleFrame(_ png: Data, name: String) {
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// The production modifier drives this fixed black rectangle. Pixel equality
/// with its idle baseline checks both stopped motion and restored horizontal
/// edges; no model pose or injected clock is used as a substitute for rendering.
private struct TodayWiggleRenderFixture: View {
    @ObservedObject var session: TodayReorderSession

    var body: some View {
        Color.white.overlay {
            Rectangle().fill(Color.black)
                .frame(width: 280, height: 72)
                .modifier(TodayReorderWiggle(active: session.group == .focus, phase: 1))
        }
        .frame(width: 360, height: 180)
    }
}
