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

enum SeqraStartupFocus: String, CaseIterable, Identifiable {
    case current
    case incomplete
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .current: return "当前周期"
        case .incomplete: return "未完成"
        case .all: return "全部任务"
        }
    }
}

enum SeqraAppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色模式"
        case .dark: return "深色模式"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// A visual preset is a local UI preference. It never changes task data or
/// sync payloads; it only supplies the product's directional accent.
enum SeqraColorPreset: String, CaseIterable, Identifiable {
    case lilac
    case ocean
    case evergreen
    case coral

    var id: String { rawValue }
    var title: String {
        switch self {
        case .lilac: return "雾紫"
        case .ocean: return "海蓝"
        case .evergreen: return "松绿"
        case .coral: return "珊瑚"
        }
    }

    var lightAccent: NSColor {
        switch self {
        case .lilac: return NSColor(srgbRed: 0.43, green: 0.32, blue: 0.88, alpha: 1)
        case .ocean: return NSColor(srgbRed: 0.16, green: 0.55, blue: 0.92, alpha: 1)
        case .evergreen: return NSColor(srgbRed: 0.14, green: 0.56, blue: 0.38, alpha: 1)
        case .coral: return NSColor(srgbRed: 0.86, green: 0.35, blue: 0.39, alpha: 1)
        }
    }

    var darkAccent: NSColor {
        switch self {
        case .lilac: return NSColor(srgbRed: 0.66, green: 0.55, blue: 1.0, alpha: 1)
        case .ocean: return NSColor(srgbRed: 0.40, green: 0.70, blue: 1.0, alpha: 1)
        case .evergreen: return NSColor(srgbRed: 0.36, green: 0.78, blue: 0.56, alpha: 1)
        case .coral: return NSColor(srgbRed: 1.0, green: 0.52, blue: 0.56, alpha: 1)
        }
    }
}

enum SeqraSurfacePreset: String, CaseIterable, Identifiable {
    case mist
    case paper
    case night

    var id: String { rawValue }
    var title: String {
        switch self {
        case .mist: return "浅雾"
        case .paper: return "白纸"
        case .night: return "深夜"
        }
    }

    var appearanceMode: SeqraAppearanceMode {
        self == .night ? .dark : .light
    }
}

enum SeqraTaskDensitySetting: String, CaseIterable, Identifiable {
    case overview
    case standard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "速览"
        case .standard: return "默认"
        }
    }
}

enum AppSettings {
    enum Keys {
        static let launchAtLogin = "seqra.settings.launchAtLogin"
        static let closeAction = "seqra.settings.closeAction"
        static let restoreWindowState = "seqra.settings.restoreWindowState"
        static let startupFocus = "seqra.settings.startupFocus"
        static let defaultViewMode = "seqra.settings.defaultViewMode"
        static let defaultTaskModule = "seqra.settings.defaultTaskModule"
        static let defaultTaskOwner = "seqra.settings.defaultTaskOwner"
        static let showCompletedInCurrent = "seqra.settings.showCompletedInCurrent"
        static let automaticDailyBackup = "seqra.settings.automaticDailyBackup"
        static let backupRetentionCount = "seqra.settings.backupRetentionCount"
        static let appearanceMode = "seqra.settings.appearanceMode"
        static let colorPreset = "seqra.settings.colorPreset"
        static let surfacePreset = "seqra.settings.surfacePreset"
        static let taskDensity = "seqra.settings.taskDensity"
        static let taskSortMode = "seqra.settings.taskSortMode"
        static let taskSortDirection = "seqra.settings.taskSortDirection"
        static let reduceMotion = "seqra.settings.reduceMotion"
    }

    static let mainWindowAutosaveName = "SeqraMainWindow"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Keys.launchAtLogin: false,
            Keys.closeAction: SeqraCloseAction.hide.rawValue,
            Keys.restoreWindowState: true,
            Keys.startupFocus: SeqraStartupFocus.current.rawValue,
            Keys.defaultViewMode: PlannerViewMode.week.rawValue,
            Keys.defaultTaskModule: "内容生产",
            Keys.defaultTaskOwner: "我",
            Keys.showCompletedInCurrent: true,
            Keys.automaticDailyBackup: true,
            Keys.backupRetentionCount: 14,
            Keys.appearanceMode: SeqraAppearanceMode.system.rawValue,
            Keys.colorPreset: SeqraColorPreset.lilac.rawValue,
            Keys.surfacePreset: SeqraSurfacePreset.mist.rawValue,
            Keys.taskDensity: SeqraTaskDensitySetting.overview.rawValue,
            Keys.taskSortMode: TaskSortMode.manual.rawValue,
            Keys.taskSortDirection: TaskSortDirection.ascending.rawValue,
            Keys.reduceMotion: false
        ])
    }

    static var closeAction: SeqraCloseAction {
        SeqraCloseAction(rawValue: UserDefaults.standard.string(forKey: Keys.closeAction) ?? "") ?? .hide
    }

    static var restoreWindowState: Bool {
        UserDefaults.standard.bool(forKey: Keys.restoreWindowState)
    }

    static var startupFocus: SeqraStartupFocus {
        SeqraStartupFocus(rawValue: UserDefaults.standard.string(forKey: Keys.startupFocus) ?? "") ?? .current
    }

    static var defaultViewMode: PlannerViewMode {
        PlannerViewMode(rawValue: UserDefaults.standard.string(forKey: Keys.defaultViewMode) ?? "") ?? .week
    }

    static var defaultTaskModule: String {
        let value = UserDefaults.standard.string(forKey: Keys.defaultTaskModule) ?? "内容生产"
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "内容生产" : trimmed
    }

    static var defaultTaskOwner: String {
        let value = UserDefaults.standard.string(forKey: Keys.defaultTaskOwner) ?? "我"
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "我" : trimmed
    }

    static var showCompletedInCurrent: Bool {
        UserDefaults.standard.bool(forKey: Keys.showCompletedInCurrent)
    }

    static var automaticDailyBackup: Bool {
        UserDefaults.standard.bool(forKey: Keys.automaticDailyBackup)
    }

    static var backupRetentionCount: Int {
        max(1, min(60, UserDefaults.standard.integer(forKey: Keys.backupRetentionCount)))
    }

    static var appearanceMode: SeqraAppearanceMode {
        SeqraAppearanceMode(rawValue: UserDefaults.standard.string(forKey: Keys.appearanceMode) ?? "") ?? .system
    }

    static var colorPreset: SeqraColorPreset {
        SeqraColorPreset(rawValue: UserDefaults.standard.string(forKey: Keys.colorPreset) ?? "") ?? .lilac
    }

    static var surfacePreset: SeqraSurfacePreset {
        SeqraSurfacePreset(rawValue: UserDefaults.standard.string(forKey: Keys.surfacePreset) ?? "") ?? .mist
    }

    @MainActor static var currentEffectiveAppearanceMode: SeqraAppearanceMode {
        let configured = appearanceMode
        guard configured == .system else { return configured }
        let bestMatch = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return bestMatch == .darkAqua ? .dark : .light
    }

    @MainActor static func applyAppearanceMode(_ mode: SeqraAppearanceMode) {
        switch mode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static var taskDensity: SeqraTaskDensitySetting {
        SeqraTaskDensitySetting(rawValue: UserDefaults.standard.string(forKey: Keys.taskDensity) ?? "") ?? .standard
    }

    static var taskSortMode: TaskSortMode {
        TaskSortMode(rawValue: UserDefaults.standard.string(forKey: Keys.taskSortMode) ?? "") ?? .manual
    }

    static var taskSortDirection: TaskSortDirection {
        TaskSortDirection(rawValue: UserDefaults.standard.string(forKey: Keys.taskSortDirection) ?? "") ?? .ascending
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
            Task { @MainActor in
                SeqraWindowRegistry.showMainWindow()
            }
        }
        return true
    }
}

enum SeqraWindowRegistry {
    nonisolated(unsafe) private static weak var mainWindow: NSWindow?

    @MainActor static func registerMainWindow(_ window: NSWindow) {
        mainWindow = window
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
        case settings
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

        switch role {
        case .main:
            SeqraWindowRegistry.registerMainWindow(window)
            window.delegate = MainWindowCloseDelegate.shared
            window.isReleasedWhenClosed = false
            if AppSettings.restoreWindowState {
                window.setFrameAutosaveName(AppSettings.mainWindowAutosaveName)
            } else {
                window.setFrameAutosaveName("")
            }
        case .settings:
            window.title = "设置"
            window.isReleasedWhenClosed = false
        }
    }
}
