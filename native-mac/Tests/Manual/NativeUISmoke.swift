import AppKit
import SwiftUI

/// Runs inside a temporary copy of the actual app; production code has no smoke hook.
@MainActor
enum NativeUISmoke {
    static func check(_ condition: Bool, _ label: String) throws {
        guard condition else { throw NSError(domain: label, code: 1) }
        print("PASS UI " + label)
    }
    static func pause() async throws { try await Task.sleep(for: .milliseconds(350)) }
    static func ax(_ action: String, _ name: String = "") async throws -> String {
        guard let path = ProcessInfo.processInfo.environment["SEQRA_SMOKE_OUTPUT"] else { throw NSError(domain: "Missing audit output", code: 1) }
        let request = URL(fileURLWithPath: path).appendingPathComponent("commands/" + UUID().uuidString + ".json")
        let payload: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier, "action": action, "name": name]
        try JSONSerialization.data(withJSONObject: payload).write(to: request, options: .atomic)
        let reply = request.deletingPathExtension().appendingPathExtension("reply")
        for _ in 0..<200 {
            if FileManager.default.fileExists(atPath: reply.path) {
                guard let response = try JSONSerialization.jsonObject(with: Data(contentsOf: reply)) as? [String: Any],
                      let status = response["status"] as? Int, let output = response["output"] as? String else { throw NSError(domain: "Invalid AX reply", code: 1) }
                guard status == 0 else { throw NSError(domain: "AX helper: " + output, code: status) }
                return output
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw NSError(domain: "Timed out waiting for AX helper", code: 1)
    }
    static func press(_ name: String) async throws { print(try await ax("press", name).trimmingCharacters(in: .newlines)) }
    static func pressSheet(_ name: String) async throws { print(try await ax("press-sheet", name).trimmingCharacters(in: .newlines)) }
    static func snapshot(_ name: String, window: NSWindow, directory: URL) async throws {
        try await ax("snapshot").write(to: directory.appendingPathComponent(name + "-ax.txt"), atomically: true, encoding: .utf8)
        print(try await ax("screenshot", name))
        try check(FileManager.default.fileExists(atPath: directory.appendingPathComponent(name + ".png").path), "screenshot " + name)
    }
    /// Configure the temporary panel before runModal. On macOS a collapsed
    /// panel can retain its old URL when directoryURL is changed after display.
    /// The real AX selection/confirmation and exact URL guard still run below.
    static func prepare(panel: NSSavePanel) {
        guard let work = ProcessInfo.processInfo.environment["SEQRA_SMOKE_OUTPUT"], work.hasPrefix("/tmp/seqra-ui-smoke."),
              Bundle.main.bundleIdentifier?.hasPrefix("com.seqra.audit.ui.") == true else {
            print("SEQRA_NATIVE_UI_SMOKE_FAILED refused nonisolated panel preparation")
            exit(1)
        }
        panel.directoryURL = URL(fileURLWithPath: work).appendingPathComponent("json-panel", isDirectory: true)
        panel.nameFieldStringValue = "Seqra-tasks.json"
        panel.prompt = panel is NSOpenPanel ? "导入隔离测试文件" : "导出隔离测试文件"
    }

    static func filePanel(importing: Bool, directory: URL) async throws {
        guard let work = ProcessInfo.processInfo.environment["SEQRA_SMOKE_OUTPUT"], work.hasPrefix("/tmp/seqra-ui-smoke."),
              Bundle.main.bundleIdentifier?.hasPrefix("com.seqra.audit.ui.") == true else {
            throw NSError(domain: "Refused nonisolated file panel", code: 1)
        }
        let isolatedDirectory = URL(fileURLWithPath: work).appendingPathComponent("json-panel", isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        guard directory.resolvingSymlinksInPath().standardizedFileURL == isolatedDirectory,
              isolatedDirectory.deletingLastPathComponent() == URL(fileURLWithPath: work).resolvingSymlinksInPath().standardizedFileURL else {
            throw NSError(domain: "File panel directory escaped audit fixture", code: 1)
        }
        let expected = isolatedDirectory.appendingPathComponent("Seqra-tasks.json").resolvingSymlinksInPath().standardizedFileURL
        guard expected.deletingLastPathComponent() == isolatedDirectory else {
            throw NSError(domain: "File panel target escaped audit fixture", code: 1)
        }
        @MainActor final class Driver {
            var panel: NSSavePanel?
            var timer: Timer?
            var reply: URL?
            var stage = 0
            var ticks = 0
            var completed = false
            var failure: Error?
        }
        let driver = Driver()
        // runModal cannot resume an async MainActor task. A modal-mode timer
        // drives the real panel while the external AX relay performs actions.
        let timer = Timer(timeInterval: 0.1, repeats: true) { _ in
            MainActor.assumeIsolated {
                do {
                    driver.ticks += 1
                    guard driver.ticks <= 300 else { throw NSError(domain: "File panel timed out", code: 1) }
                    if driver.panel == nil {
                        guard let panel = NSApp.modalWindow as? NSSavePanel else { return }
                        driver.panel = panel
                        return
                    }
                    guard let panel = driver.panel else { return }
                    if let reply = driver.reply {
                        guard FileManager.default.fileExists(atPath: reply.path) else { return }
                        guard let response = try JSONSerialization.jsonObject(with: Data(contentsOf: reply)) as? [String: Any],
                              let status = response["status"] as? Int, let output = response["output"] as? String else {
                            throw NSError(domain: "Invalid file panel AX reply", code: 1)
                        }
                        guard status == 0 else { throw NSError(domain: "File panel AX: " + output, code: status) }
                        print(output.trimmingCharacters(in: .newlines))
                        if driver.stage == 2 {
                            guard !panel.isVisible else { return }
                            driver.completed = true
                            driver.timer?.invalidate()
                            return
                        }
                        driver.reply = nil
                        driver.stage = 1
                    }
                    guard panel.directoryURL?.resolvingSymlinksInPath().standardizedFileURL == isolatedDirectory else { return }
                    let action: String
                    let name: String
                    if importing && driver.stage == 0 {
                        action = "select-file"
                        name = "Seqra-tasks.json"
                    } else {
                        // Never press Open/Save before checking the exact fixture
                        // URL, including symlink resolution, on the actual panel.
                        guard panel.url?.resolvingSymlinksInPath().standardizedFileURL == expected else { return }
                        action = "press"
                        name = importing ? "导入隔离测试文件" : "导出隔离测试文件"
                        driver.stage = 2
                    }
                    let request = URL(fileURLWithPath: work).appendingPathComponent("commands/" + UUID().uuidString + ".json")
                    let payload: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier, "action": action, "name": name]
                    try JSONSerialization.data(withJSONObject: payload).write(to: request, options: .atomic)
                    driver.reply = request.deletingPathExtension().appendingPathExtension("reply")
                } catch {
                    driver.failure = error
                    driver.panel?.cancel(nil)
                    driver.timer?.invalidate()
                }
            }
        }
        driver.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate(); driver.timer = nil }
        try await press(importing ? "导入 JSON" : "导出 JSON")
        while !driver.completed && driver.failure == nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        if let failure = driver.failure { throw failure }
        try check(driver.completed && driver.panel?.isVisible == false, "native file panel completed at isolated URL")
    }
    static func filePanels(store: PlannerStore, window: NSWindow, directory: URL) async throws {
        guard let work = ProcessInfo.processInfo.environment["SEQRA_SMOKE_OUTPUT"], work.hasPrefix("/tmp/seqra-ui-smoke."),
              directory.resolvingSymlinksInPath().standardizedFileURL == URL(fileURLWithPath: work).resolvingSymlinksInPath().standardizedFileURL else {
            throw NSError(domain: "Refused nonisolated JSON fixture", code: 1)
        }
        let files = directory.appendingPathComponent("json-panel", isDirectory: true)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        let before = store.tasks.sorted { $0.id.uuidString < $1.id.uuidString }
        let canonicalFixture = try JSONEncoder.planner.encode(PlannerData(tasks: before))
        try await filePanel(importing: false, directory: files)
        let url = files.appendingPathComponent("Seqra-tasks.json")
        let data = try Data(contentsOf: url)
        let exported = try JSONDecoder.planner.decode(PlannerData.self, from: data)
        let canonicalExport = try JSONEncoder.planner.encode(PlannerData(tasks: exported.tasks.sorted { $0.id.uuidString < $1.id.uuidString }))
        try check(canonicalExport == canonicalFixture, "JSON export matches every fixture field in legacy day format")
        print("UI_JSON_LIMIT legacy JSON stores day-only dates; sub-day timestamp precision is not verified or changed")
        try await pause()
        try await filePanel(importing: true, directory: files)
        try await pause()
        try await snapshot("json-confirmation", window: window, directory: directory)
        try await pressSheet("取消"); try await pause()
        let afterCancelAX = try await ax("snapshot")
        try check(window.attachedSheet == nil && !afterCancelAX.contains("导入 JSON 任务"), "JSON cancellation dismisses the confirmation sheet")
        try check(store.tasks.sorted { $0.id.uuidString < $1.id.uuidString } == before, "JSON import cancellation keeps every task unchanged")
        try await filePanel(importing: true, directory: files)
        try await pause()
        try await pressSheet("备份并替换任务"); try await pause()
        let afterImport = store.tasks.sorted { $0.id.uuidString < $1.id.uuidString }
        let canonicalImport = try JSONEncoder.planner.encode(PlannerData(tasks: afterImport))
        try check(canonicalImport == canonicalFixture, "confirmed JSON import matches the legacy day-format fixture")
        try check(try await ax("snapshot").contains("JSON 任务导入完成"), "successful JSON import is visible")
        // Corrupt only the exported temporary fixture, then restore it even when
        // the UI assertion fails. No production path is read or overwritten.
        do {
            try Data("{ invalid audit JSON".utf8).write(to: url, options: .atomic)
            try await filePanel(importing: true, directory: files)
            try await pause()
            try await pressSheet("备份并替换任务"); try await pause()
            let failureAX = try await ax("snapshot")
            try check(failureAX.contains("未能保存修改") && failureAX.contains("JSON 导入失败"), "malformed JSON produces a visible error")
            try await snapshot("json-invalid-error", window: window, directory: directory)
            try await pressSheet("知道了"); try await pause()
            try check(window.attachedSheet == nil, "JSON failure acknowledgment dismisses the error sheet")
            try check(store.tasks.sorted { $0.id.uuidString < $1.id.uuidString } == afterImport, "malformed JSON leaves every task unchanged")
        } catch {
            try data.write(to: url, options: .atomic)
            throw error
        }
        try data.write(to: url, options: .atomic)
    }
    static func run(store: PlannerStore, state: AppState) async {
        do {
            guard let path = ProcessInfo.processInfo.environment["SEQRA_SMOKE_OUTPUT"], path.hasPrefix("/tmp/seqra-ui-smoke."),
                  let window = NSApp.windows.first(where: { $0.identifier == SeqraWindowRegistry.identifier }) else {
                throw NSError(domain: "Isolated UI smoke environment missing", code: 1)
            }
            try check(Bundle.main.bundleIdentifier?.hasPrefix("com.seqra.audit.ui.") == true, "unique preferences domain")
            let directory = URL(fileURLWithPath: path)
            window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
            try await Task.sleep(for: .seconds(2))
            try await snapshot("initial", window: window, directory: directory)
            print("UI_SMOKE_FIXTURE tasks=\(store.tasks.count) app=\(Bundle.main.bundleIdentifier ?? "")")
            for (prefix, route) in [("今日，", SeqraRoute.today), ("周期，", .cycle), ("任务，", .task), ("数据，", .data), ("工作，", .space), ("设置", .settings)] {
                try await press(prefix); try await pause()
                try check(state.route == route, "navigation " + route.rawValue)
                try await snapshot("route-" + prefix.replacingOccurrences(of: "，", with: ""), window: window, directory: directory)
            }
            for theme in ["矿蓝米纸", "夜青", "米纸", "松烟", "熟紫", "深赭"] {
                try await press(theme); try await pause()
                try check(ThemeOption.allCases.first(where: { $0.title == theme })?.id == ThemeManager.shared.presetID, "selected theme " + theme)
                try await snapshot("theme-" + theme, window: window, directory: directory)
            }
            try await press("矿蓝米纸"); try await pause()
            try await press("数据与关于"); try await pause()
            try await snapshot("settings-data", window: window, directory: directory)
            let settingsAX = try await ax("snapshot")
            try check(settingsAX.contains("导入 JSON") && settingsAX.contains("导出 JSON"), "JSON controls are accessible")
            try await filePanels(store: store, window: window, directory: directory)
            print("SEQRA_NATIVE_UI_SMOKE_PASSED")
            fflush(stdout)
            exit(0)
        } catch {
            print("SEQRA_NATIVE_UI_SMOKE_FAILED " + error.localizedDescription)
            fflush(stdout)
            exit(1)
        }
    }
}
