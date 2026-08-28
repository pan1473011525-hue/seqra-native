import AppKit
import ServiceManagement
import SwiftUI

enum SeqraCloseAction: String, CaseIterable, Identifiable {
    case quit
    case hide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quit: return "关闭软件"
        case .hide: return "最小化在后台"
        }
    }

    var detail: String {
        switch self {
        case .quit: return "点击窗口左上角 X 后直接退出序格。"
        case .hide: return "点击 X 后隐藏主窗口，Dock 图标可重新唤起。"
        }
    }
}

enum AppSettings {
    enum Keys {
        static let launchAtLogin = "seqra.settings.launchAtLogin"
        static let closeAction = "seqra.settings.closeAction"
        static let restoreWindowState = "seqra.settings.restoreWindowState"
        /// 新任务默认负责人（G2：SeqraSidebarView / TodayPage 引用，保留）。
        static let defaultTaskOwner = "seqra.settings.defaultTaskOwner"
        static let automaticDailyBackup = "seqra.settings.automaticDailyBackup"
        static let backupRetentionCount = "seqra.settings.backupRetentionCount"
        /// 减弱动效（SeqraMotion 引用，保留）。
        static let reduceMotion = "seqra.settings.reduceMotion"
    }

    static let mainWindowAutosaveName = "SeqraMainWindow"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Keys.launchAtLogin: false,
            Keys.closeAction: SeqraCloseAction.hide.rawValue,
            Keys.restoreWindowState: true,
            Keys.defaultTaskOwner: "我",
            Keys.automaticDailyBackup: true,
            Keys.backupRetentionCount: 14,
            Keys.reduceMotion: false
        ])
    }

    static var closeAction: SeqraCloseAction {
        SeqraCloseAction(rawValue: UserDefaults.standard.string(forKey: Keys.closeAction) ?? "") ?? .hide
    }

    static var restoreWindowState: Bool {
        UserDefaults.standard.bool(forKey: Keys.restoreWindowState)
    }

    static var defaultTaskOwner: String {
        let value = UserDefaults.standard.string(forKey: Keys.defaultTaskOwner) ?? "我"
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "我" : trimmed
    }

    static var automaticDailyBackup: Bool {
        UserDefaults.standard.bool(forKey: Keys.automaticDailyBackup)
    }

    static var backupRetentionCount: Int {
        max(1, min(60, UserDefaults.standard.integer(forKey: Keys.backupRetentionCount)))
    }

    static var reduceMotion: Bool {
        UserDefaults.standard.bool(forKey: Keys.reduceMotion)
    }

    static func setLaunchAtLogin(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
        UserDefaults.standard.set(enabled, forKey: Keys.launchAtLogin)
    }

    static var launchAtLoginStatusText: String {
        UserDefaults.standard.bool(forKey: Keys.launchAtLogin) ? "已请求开机自启动" : "未启用"
    }

    static var launchAtLoginToggleValue: Bool {
        UserDefaults.standard.bool(forKey: Keys.launchAtLogin)
    }
}

final class SeqraAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            // The main window is intentionally retained when the user clicks
            // the close button in “hide” mode. Restore that same instance and
            // suppress WindowGroup's default reopen behavior; otherwise SwiftUI
            // creates another scene while the hidden window is also restored.
            SeqraWindowRegistry.showMainWindow()
        }
        return false
    }
}

enum SeqraWindowRegistry {
    nonisolated(unsafe) private static weak var mainWindow: NSWindow?

    @MainActor static func registerMainWindow(_ window: NSWindow) {
        // A duplicate WindowGroup scene must never replace the retained main
        // window. Keeping the original reference ensures future Dock clicks
        // continue to restore one, stable window.
        if mainWindow == nil || mainWindow === window {
            mainWindow = window
        }
    }

    @MainActor static func showMainWindow() {
        if let mainWindow {
            mainWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        NSApp.windows
            .filter { !$0.title.contains("设置") }
            .first?
            .makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class MainWindowCloseDelegate: NSObject, NSWindowDelegate {
    nonisolated(unsafe) static let shared = MainWindowCloseDelegate()

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        switch AppSettings.closeAction {
        case .quit:
            NSApp.terminate(nil)
        case .hide:
            sender.orderOut(nil)
        }
        return false
    }
}

struct SeqraWindowConfigurator: NSViewRepresentable {
    enum Role {
        case main
    }

    let role: Role

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configure(window: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(window: nsView.window)
        }
    }

    private func configure(window: NSWindow?) {
        guard let window else { return }

        // SwiftUI 页面切换会延后创建内部 NSScrollView；窗口级扫描确保真实横/纵滑块都被替换。
        SeqraScrollAppearance.apply(to: window)
        DispatchQueue.main.async {
            SeqraScrollAppearance.apply(to: window)
        }

        switch role {
        case .main:
            SeqraWindowRegistry.registerMainWindow(window)
            window.delegate = MainWindowCloseDelegate.shared
            window.isReleasedWhenClosed = false
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--seqra-screenshot") {
                let isMinimum = ProcessInfo.processInfo.arguments.contains("--seqra-minimum-window")
                let targetSize = isMinimum
                    ? NSSize(width: 1120, height: 720)
                    : NSSize(width: 1531, height: 893)
                window.setFrameAutosaveName("")
                window.setFrame(NSRect(origin: window.frame.origin, size: targetSize), display: true)
                window.center()
            } else if AppSettings.restoreWindowState {
                window.setFrameAutosaveName(AppSettings.mainWindowAutosaveName)
            } else {
                window.setFrameAutosaveName("")
            }
            #else
            if AppSettings.restoreWindowState {
                window.setFrameAutosaveName(AppSettings.mainWindowAutosaveName)
            } else {
                window.setFrameAutosaveName("")
            }
            #endif
        }
    }
}
