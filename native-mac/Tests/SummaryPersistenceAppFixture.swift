#if DEBUG
// Compiled only by verify-mac-summary-persistence.sh into its disposable app copy.
@MainActor
final class SummaryPersistenceAlertCloser: NSObject {
    @objc func closeAlert(_ timer: Timer) {
        func returnButton(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.title == "返回继续编辑" { return button }
            return view.subviews.lazy.compactMap { returnButton(in: $0) }.first
        }
        if let content = NSApp.modalWindow?.contentView, let button = returnButton(in: content) {
            SummaryPersistenceAppQA.modalAlertSeen = true
            SummaryPersistenceAppQA.log("PASS E8_APP visible save failure alert has return-to-editor action")
            button.performClick(nil)
        } else {
            SummaryPersistenceAppQA.log("E8_APP_FAILED: save failure alert was not found")
            NSApp.abortModal()
        }
    }
}

@MainActor
enum SummaryPersistenceAppQA {
    static let defaults: UserDefaults = {
        guard let suite = ProcessInfo.processInfo.environment["SEQRA_SUMMARY_QA_SUITE"],
              suite.hasPrefix("com.seqra.audit.summary."),
              let defaults = UserDefaults(suiteName: suite) else {
            log("E8_APP_FAILED: refused nonisolated preference suite")
            exit(2)
        }
        return defaults
    }()
    static var started = false
    static var rejectWrites = false
    static var modalAlertSeen = false
    static let expected = "立即退出：完整正文和最后一个字"
    static func persist(_ data: Data) throws {
        if rejectWrites { throw SummaryError.message("QA injected disk failure") }
        defaults.set(data, forKey: "seqra.summary.history.v1")
        guard defaults.synchronize() else { throw SummaryError.message("QA preference synchronization failed") }
    }
    static func log(_ text: String) { FileHandle.standardOutput.write(Data((text + "\n").utf8)) }
    static func check(_ value: Bool, _ message: String) throws {
        guard value else { throw SummaryError.message(message) }
        log("PASS E8_APP " + message)
    }
    static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw SummaryError.message("Timed out waiting for UI state")
    }
    static func editors(in view: NSView) -> [SummaryNativeTextView] {
        if let editor = view as? SummaryNativeTextView { return [editor] }
        return view.subviews.flatMap { editors(in: $0) }
    }
    static func editor(in view: NSView, text: String? = nil) -> SummaryNativeTextView? {
        editors(in: view).first { editor in
            editor.window != nil && !editor.isHiddenOrHasHiddenAncestor && editor.alphaValue > 0 && (text == nil || editor.string == text)
        }
    }
    static func stored(_ id: UUID) throws -> String? {
        guard let data = defaults.data(forKey: "seqra.summary.history.v1") else { return nil }
        return try JSONDecoder().decode([SummaryHistoryEntry].self, from: data).first { $0.id == id }?.saved.text
    }
    static func run(store: PlannerStore) async {
        guard !started else { return }; started = true
        do {
            let environment = ProcessInfo.processInfo.environment
            guard let bundle = Bundle.main.bundleIdentifier, bundle.hasPrefix("com.seqra.audit.summary.") else {
                throw SummaryError.message("QA refused product bundle identifier")
            }
            guard let home = environment["CFFIXED_USER_HOME"], let data = environment["SEQRA_DATA_DIR"],
                  home.hasPrefix("/tmp/seqra-summary-gui."), data.hasPrefix("/tmp/seqra-summary-gui."),
                  FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path == URL(fileURLWithPath: home).standardizedFileURL.path,
                  let firstID = UUID(uuidString: "E8000000-0000-0000-0000-000000000001"),
                  let secondID = UUID(uuidString: "E8000000-0000-0000-0000-000000000002") else {
                throw SummaryError.message("QA refused nonisolated home/data")
            }
            guard AppBrand.supportDirectoryURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path + "/Library/Application Support/") else {
                throw SummaryError.message("QA refused nonisolated Application Support")
            }
            let history = SummaryHistory.shared
            log("E8_APP bundle=\(bundle) NSHomeDirectory=\(NSHomeDirectory()) suite=\(environment["SEQRA_SUMMARY_QA_SUITE"] ?? "missing")")
            log("E8_APP pid=\(ProcessInfo.processInfo.processIdentifier) phase=\(environment["SEQRA_SUMMARY_QA_PHASE"] ?? "missing") home=\(home)")
            if environment["SEQRA_SUMMARY_QA_PHASE"] == "read" {
                try check(history.entries.count == 2, "second process reloads two original-format history versions")
                try check(history.entries.first { $0.id == secondID }?.saved.text == expected, "second process reads complete final text after real application quit")
                log("E8_APP_READ_PASSED")
                NSApp.terminate(nil)
                return
            }
            let start = Date(timeIntervalSince1970: 1_760_000_000)
            let first = SummaryHistoryEntry(id: firstID, period: "E8 实际窗口", start: start, end: start.addingTimeInterval(86400), createdAt: start, source: "本地", concise: false, saved: SavedSummary(text: "第一份正文", facts: [], summary: nil))
            let second = SummaryHistoryEntry(id: secondID, period: "E8 实际窗口", start: start, end: start.addingTimeInterval(86400), createdAt: start.addingTimeInterval(60), source: "本地", concise: false, saved: SavedSummary(text: "第二份正文", facts: [], summary: nil))
            history.add(first); history.add(second)
            if let suite = environment["SEQRA_SUMMARY_QA_SUITE"], let accountHome = environment["SEQRA_SUMMARY_QA_ACCOUNT_HOME"] {
                let relative = "/Library/Preferences/" + suite + ".plist"
                log("E8_APP preferences tempPath=\(home + relative) exists=\(FileManager.default.fileExists(atPath: home + relative)) uniqueAccountPath=\(accountHome + relative) exists=\(FileManager.default.fileExists(atPath: accountHome + relative))")
            }
            func panel(_ id: UUID) -> AnyView {
                AnyView(WorkSummaryPanel(period: "E8 实际窗口", start: start, end: start.addingTimeInterval(86400), requestedHistoryID: id, history: history)
                    .environmentObject(store).environmentObject(ThemeManager.shared).padding(24))
            }
            let host = NSHostingView(rootView: panel(firstID))
            let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 800, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
            try await wait { editor(in: host)?.string == "第一份正文" }
            guard let initial = editor(in: host) else { throw SummaryError.message("Summary editor missing") }
            window.makeFirstResponder(initial)
            initial.selectAll(nil); initial.insertText("真实失焦保存", replacementRange: initial.selectedRange())
            window.makeFirstResponder(nil)
            try check(try stored(firstID) == "真实失焦保存", "actual first-responder loss commits without debounce wait")
            window.makeFirstResponder(initial)
            initial.selectAll(nil); initial.insertText("切历史前的完整正文", replacementRange: initial.selectedRange())
            host.rootView = panel(secondID)
            do { try await wait { host.layoutSubtreeIfNeeded(); return editor(in: host, text: "第二份正文") != nil } }
            catch {
                for editor in editors(in: host) {
                    log("E8_APP all editor body=\(editor.string) window=\(editor.window?.windowNumber ?? -1) alpha=\(editor.alphaValue) hidden=\(editor.isHiddenOrHasHiddenAncestor) frame=\(editor.frame) visible=\(editor.visibleRect)")
                }
                log("E8_APP switch diagnostic editor=\(editor(in: host)?.string ?? "nil") requested=\(secondID.uuidString) error=\(history.saveError)")
                throw error
            }
            try check(try stored(firstID) == "切历史前的完整正文", "actual SwiftUI version switch persists previous text")
            guard let secondEditor = editor(in: host, text: "第二份正文") else { throw SummaryError.message("Second summary editor missing") }
            window.makeFirstResponder(secondEditor)
            secondEditor.selectAll(nil); secondEditor.insertText("Escape 后正文保留", replacementRange: secondEditor.selectedRange())
            guard let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) else {
                throw SummaryError.message("Escape event missing")
            }
            NSApp.sendEvent(escape)
            try check(secondEditor.string == "Escape 后正文保留", "actual Escape event preserves summary text")
            secondEditor.selectAll(nil); secondEditor.insertText("离开页面时保存", replacementRange: secondEditor.selectedRange())
            host.rootView = AnyView(Text("摘要页面已离开"))
            try await wait { host.layoutSubtreeIfNeeded(); return editor(in: host) == nil }
            try check(try stored(secondID) == "离开页面时保存", "actual SwiftUI disappearance commits text")
            host.rootView = panel(secondID)
            try await wait { host.layoutSubtreeIfNeeded(); return editor(in: host, text: "离开页面时保存") != nil }
            guard let finalEditor = editor(in: host, text: "离开页面时保存") else { throw SummaryError.message("Final summary editor missing") }
            window.makeFirstResponder(finalEditor)
            finalEditor.selectAll(nil); finalEditor.insertText(expected, replacementRange: finalEditor.selectedRange())
            rejectWrites = true
            let closer = SummaryPersistenceAlertCloser()
            let timer = Timer(timeInterval: 0.15, target: closer, selector: #selector(SummaryPersistenceAlertCloser.closeAlert(_:)), userInfo: nil, repeats: false)
            RunLoop.main.add(timer, forMode: .modalPanel)
            log("E8_APP requesting real termination with injected write failure")
            NSApp.terminate(nil)
            try check(modalAlertSeen && !history.saveError.isEmpty, "real quit save failure shows modal error and cancels termination")
            try check(history.entries.first { $0.id == secondID }?.saved.text == expected, "failed real quit retains full dirty text")
            rejectWrites = false
            log("E8_APP_WRITE_PASSED: retrying real terminate immediately")
            NSApp.terminate(nil)
        } catch {
            log("E8_APP_FAILED: \(error)")
            exit(1)
        }
    }
}
#endif
