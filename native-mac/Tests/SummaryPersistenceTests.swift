import AppKit
import SwiftUI
import XCTest

@MainActor
final class SummaryPersistenceTests: XCTestCase {
    func testImmediateQuitCommitsLatestTextAndFailureCancelsQuit() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let suite = "seqra.summary-persistence." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var reject = false
        var writes = 0
        let history = SummaryHistory(defaults: defaults, write: { data in
            if reject { throw SummaryError.message("injected disk failure") }
            defaults.set(data, forKey: "seqra.summary.history.v1")
            XCTAssertTrue(defaults.synchronize())
            writes += 1
        })
        let entry = fixture(0)
        history.add(entry)
        var reported = ""
        let delegate = SeqraAppDelegate(summaryHistory: history, summarySaveFailure: { reported = $0 })
        history.edit(entry.id, text: "尚未等到防抖的最后一个字")
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApplication.shared), .terminateNow)
        XCTAssertEqual(SummaryHistory(defaults: defaults).entries.first?.saved.text, "尚未等到防抖的最后一个字")
        reject = true
        history.edit(entry.id, text: "写盘失败也必须保留的正文")
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApplication.shared), .terminateCancel)
        XCTAssertTrue(reported.contains("injected disk failure"))
        XCTAssertEqual(history.entries.first?.saved.text, "写盘失败也必须保留的正文")
        XCTAssertFalse(history.saveError.isEmpty)
        reject = false
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApplication.shared), .terminateNow)
        XCTAssertEqual(SummaryHistory(defaults: defaults).entries.first?.saved.text, "写盘失败也必须保留的正文")
        XCTAssertTrue(history.saveError.isEmpty)
        print("PASS E8 immediate quit flushes latest text; failed save cancels termination and retry retains text")
    }

    func testNativeEditingFocusLossAndVersionSwitchUseCurrentDraft() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let suite = "seqra.summary-focus." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var reject = false
        let history = SummaryHistory(defaults: defaults, write: { data in
            if reject { throw SummaryError.message("injected disk failure") }
            defaults.set(data, forKey: "seqra.summary.history.v1")
        })
        let first = fixture(0), second = fixture(1)
        history.add(first); history.add(second)
        var text = first.saved.text
        let surface = SummaryTextSurface(text: Binding(get: { text }, set: { value in
            text = value; history.edit(first.id, text: value)
        }), editable: true, color: .textColor, commit: { history.commit() })
        let coordinator = surface.makeCoordinator()
        let editor = SummaryNativeTextView(frame: .zero)
        editor.string = "输入法提交后的最后正文"
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: editor))
        XCTAssertEqual(history.entries.first?.saved.text, editor.string, "native callback updates memory without SwiftUI render delay")
        coordinator.textDidEndEditing(Notification(name: NSText.didEndEditingNotification, object: editor))
        XCTAssertEqual(SummaryHistory(defaults: defaults).entries.first?.saved.text, editor.string)
        history.edit(first.id, text: "切换前的新文本")
        XCTAssertEqual(history.entryForSelection(second.id)?.saved.text, second.saved.text)
        XCTAssertEqual(SummaryHistory(defaults: defaults).entries.first?.saved.text, "切换前的新文本")
        text = second.saved.text
        coordinator.textDidEndEditing(Notification(name: NSText.didEndEditingNotification, object: editor))
        XCTAssertEqual(text, second.saved.text, "retiring old text views must not overwrite the newly selected version")
        XCTAssertEqual(history.entries.first { $0.id == second.id }?.saved.text, second.saved.text)
        reject = true
        history.edit(first.id, text: "失败时不要切走")
        XCTAssertNil(history.entryForSelection(second.id))
        XCTAssertEqual(history.entries.first?.saved.text, "失败时不要切走")
        reject = false
        XCTAssertTrue(history.commit(), "page disappearance uses the same immediate commit")
        XCTAssertEqual(SummaryHistory(defaults: defaults).entries.first?.saved.text, "失败时不要切走")
        print("PASS E8 native focus loss, latest-draft selection, failed switch and lifecycle retry")
    }

    func testDebounceCombinesTypingAndPreservesLegacyFormat() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let suite = "seqra.summary-debounce." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let entry = fixture(0)
        defaults.set(try JSONEncoder().encode([entry]), forKey: "seqra.summary.history.v1")
        var writes = 0
        let history = SummaryHistory(defaults: defaults, saveDelay: .milliseconds(30), write: { data in
            defaults.set(data, forKey: "seqra.summary.history.v1"); writes += 1
        })
        for index in 1...120 { history.edit(entry.id, text: String(repeating: "字", count: index)) }
        XCTAssertEqual(writes, 0)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(writes, 1)
        let stored = try XCTUnwrap(defaults.data(forKey: "seqra.summary.history.v1"))
        XCTAssertEqual(try JSONDecoder().decode([SummaryHistoryEntry].self, from: stored).first?.saved.text, String(repeating: "字", count: 120))
        XCTAssertTrue(history.commit())
        XCTAssertEqual(writes, 1, "clean focus/quit commits do not encode or write again")
        print("PASS E8 120 edits coalesce to one write; existing history JSON remains decodable")
    }

    func testUnreadableHistoryRejectsNewVersionsWithoutBlockingExit() async throws {
        let workspace = try TestWorkspace()
        defer { workspace.cleanUp() }
        let suite = "seqra.summary-unreadable." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = Data("invalid history".utf8)
        defaults.set(original, forKey: "seqra.summary.history.v1")
        let history = SummaryHistory(defaults: defaults)
        XCTAssertFalse(history.add(fixture(0)))
        XCTAssertFalse(history.saveError.isEmpty)
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertTrue(history.commit(), "rejected new versions never create an unsavable dirty state")
        XCTAssertEqual(defaults.data(forKey: "seqra.summary.history.v1"), original)
        let delegate = SeqraAppDelegate(summaryHistory: history, summarySaveFailure: { XCTFail($0) })
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApplication.shared), .terminateNow)
    }

    private func fixture(_ index: Int) -> SummaryHistoryEntry {
        let start = Date(timeIntervalSince1970: 1_760_000_000 + Double(index * 86400))
        return SummaryHistoryEntry(period: "总结 \(index)", start: start, end: start.addingTimeInterval(86400), source: "本地", concise: false,
                                   saved: SavedSummary(text: "原始正文 \(index)", facts: [], summary: nil))
    }
}
