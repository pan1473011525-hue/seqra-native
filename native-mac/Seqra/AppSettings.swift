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
        switch SMAppService.mainApp.status {
        case .enabled: return "已启用"
        case .requiresApproval: return "等待系统批准，请在登录项设置中允许"
        case .notRegistered: return "未启用"
        case .notFound: return "系统未找到应用服务"
        @unknown default: return "系统状态未知"
        }
    }

    static var launchAtLoginToggleValue: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }
}

@MainActor
final class SeqraAppDelegate: NSObject, NSApplicationDelegate {
    private let summaryHistory: SummaryHistory?
    private let summarySaveFailure: ((String) -> Void)?

    override init() {
        summaryHistory = nil
        summarySaveFailure = nil
        super.init()
    }

    init(summaryHistory: SummaryHistory, summarySaveFailure: ((String) -> Void)? = nil) {
        self.summaryHistory = summaryHistory
        self.summarySaveFailure = summarySaveFailure
        super.init()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let history = summaryHistory ?? .shared
        guard history.commit() else {
            if let summarySaveFailure { summarySaveFailure(history.saveError) }
            else { history.presentSaveFailure() }
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // An auxiliary visible window must not prevent the main window reopening.
        if SeqraWindowRegistry.showMainWindow() { return false }
        return !SeqraWindowRegistry.requestMainWindow()
    }
}

@MainActor
enum SeqraWindowRegistry {
    static let sceneID = "seqra-main"
    static let identifier = NSUserInterfaceItemIdentifier(sceneID)
    private static weak var mainWindow: NSWindow?
    static var createMainWindow: (() -> Void)?
    private static var opening = false

    static func registerMainWindow(_ window: NSWindow) {
        window.identifier = identifier
        mainWindow = window
        opening = false
    }

    @discardableResult
    static func showMainWindow() -> Bool {
        let candidates = NSApp.windows.filter { $0.identifier == identifier }
        guard let window = candidates.first(where: { $0 === mainWindow }) ?? candidates.first else {
            mainWindow = nil
            NSLog("[SeqraWindow] No registered main window; requesting scene")
            return false
        }
        mainWindow = window
        if window.isMiniaturized { window.deminiaturize(nil) }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        NSLog("[SeqraWindow] Reopen number=%ld visible=%d", window.windowNumber, window.isVisible ? 1 : 0)
        return window.isVisible
    }

    static func requestMainWindow() -> Bool {
        guard let createMainWindow else { return false }
        guard !opening else { return true }
        opening = true
        createMainWindow()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { opening = false }
        return true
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
    @Environment(\.openWindow) private var openWindow

    func makeNSView(context: Context) -> WindowAttachmentView {
        let view = WindowAttachmentView()
        view.attached = { configure(window: $0) }
        SeqraWindowRegistry.createMainWindow = { openWindow(id: SeqraWindowRegistry.sceneID) }
        return view
    }

    func updateNSView(_ nsView: WindowAttachmentView, context: Context) {
        nsView.attached = { configure(window: $0) }
        SeqraWindowRegistry.createMainWindow = { openWindow(id: SeqraWindowRegistry.sceneID) }
        if let window = nsView.window { configure(window: window) }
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
                    ? NSSize(width: 1040, height: 620)
                    : NSSize(width: 1248, height: 760)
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

/// AppKit attachment, rather than a one-shot async lookup that can run too early.
final class WindowAttachmentView: NSView {
    var attached: ((NSWindow) -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { attached?(window) }
    }
}
