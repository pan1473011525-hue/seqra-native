import Foundation

@main
struct MacUIDataBoundaryValidation {
    private static var failures: [String] = []

    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
        let source = root.appendingPathComponent("native-mac/Seqra")

        let models = try read(source, "PlannerModels.swift")
        let databaseModels = try read(source, "Data/DatabaseModels.swift")
        let serverModels = try read(source, "Data/ServerConnectionModels.swift")
        let serverService = try read(source, "Data/ServerConnectionService.swift")
        let database = try read(source, "Data/SQLiteDatabase.swift")
        let daily = try read(source, "Data/SQLiteDailyBoardRepository.swift")
        let store = try read(source, "PlannerStore.swift")
        let context = try read(source, "ContextPanelView.swift")
        let sidebar = try read(source, "SeqraSidebarView.swift")
        let space = try read(source, "SpacePage.swift")
        let taskPage = try read(source, "TaskPage.swift")
        let today = try read(source, "TodayPage.swift")
        let cycle = try read(source, "CyclePage.swift")
        let data = try read(source, "DataPage.swift")
        let components = try read(source, "SeqraComponents.swift")
        let settings = try read(source, "SettingsView.swift")
        let theme = try read(source, "ThemeManager.swift")
        let motion = try read(source, "SeqraMotion.swift")

        let plannerTask = block(in: models, from: "struct PlannerTask", to: "struct PlannerData")
        let taskDTO = block(in: databaseModels, from: "struct ServerTaskDTO", to: "struct ServerModuleDTO")
        let syncRequest = block(in: serverService, from: "private struct WorkspaceSyncRequest", to: "init(urlSession")
        let mergeTasks = block(in: store, from: "func mergeRemoteTasks", to: "func mergeRemoteWorkspace")

        for forbidden in ["folderPath", "folderURL", "bookmark", "folder_path"] {
            require(!plannerTask.contains(forbidden), "PlannerTask must not contain \(forbidden)")
            require(!taskDTO.contains(forbidden), "ServerTaskDTO must not contain \(forbidden)")
            require(!syncRequest.contains(forbidden), "WorkspaceSyncRequest must not contain \(forbidden)")
        }
        require(serverModels.contains("Device-local data such as\n/// `task_folder_links`"), "Server snapshot must document local folder exclusion")
        require(database.contains("CREATE TABLE IF NOT EXISTS task_folder_links"), "local task_folder_links table must remain")
        require(!mergeTasks.contains("taskFolder") && !mergeTasks.contains("folderURL"), "remote task merge must not touch local folder links")

        require(daily.contains("WHERE date = ? AND deleted_at IS NULL"), "Daily Focus must be date-isolated")
        require(daily.contains("ON CONFLICT(date, task_id)"), "Daily Focus merge must use date+task identity")
        require(serverService.contains("fetchDailyFocusPlacements"), "Daily Focus must participate in LAN sync")
        require(serverService.contains("pushDailyFocusMutation"), "Daily Focus mutations must be pushed")

        require(sidebar.contains("private let primaryRoutes: [SeqraRoute] = [.today, .cycle, .task, .data]"), "sidebar primary routes must exclude Space")
        require(sidebar.contains("navCount(for: route)"), "primary navigation counts must remain available to accessibility")
        require(sidebar.contains("store.executionTasks(inSpace: space.id).count"), "Space task counts must remain available to accessibility")
        require(!block(in: sidebar, from: "private var bottomActions", to: "private func sidebarRowBackground").contains("sidebarCount"), "Settings and Trash must not show counts")

        let taskDetail = block(in: context, from: "private func taskDetail", to: "private func metaCard")
        let folderIndex = taskDetail.range(of: "TaskFolderButton")?.lowerBound
        let focusIndex = taskDetail.range(of: "store.toggleFocus")?.lowerBound
        let closeIndex = taskDetail.range(of: "appState.clearTaskSelection")?.lowerBound
        require(folderIndex != nil && focusIndex != nil && closeIndex != nil && folderIndex! < focusIndex! && focusIndex! < closeIndex!, "detail actions must stay folder → focus → close")
        require(taskDetail.contains("accessibilityLabel(isFocus"), "focus action needs an accessible name")
        require(taskDetail.contains("accessibilityLabel(\"关闭任务详情\")"), "close action needs an accessible name")
        require(context.contains("accessibilityLabel(folderURL == nil"), "folder action needs a state-aware accessible name")
        require(motion.contains("accessibilityDisplayShouldReduceMotion"), "motion must respect the macOS Reduced Motion setting")

        require(space.contains("private var columnWidth: CGFloat { canvasValue(240) }"), "canvas column width drifted")
        require(space.contains("private var columnSpacing: CGFloat { canvasValue(16) }"), "canvas column spacing drifted")
        require(space.contains("private var rootCardWidth: CGFloat { canvasValue(300) }"), "canvas root width drifted")
        require(space.contains("private var connectorHeight: CGFloat { canvasValue(48) }"), "canvas connector height drifted")
        require(space.contains("Slider(value: $canvasScale, in: 0.5...1.6)"), "canvas zoom range drifted")
        require(!space.contains(".ultraThinMaterial"), "canvas must not use glass material")

        let spaceList = block(in: space, from: "private func listView", to: "private func spaceListHeaderRow")
        require(!spaceList.contains(".background(SeqraTheme.cardBackground"), "Space list must not regain an intermediate white card")
        require(space.contains("CanvasSegmentedControl(\n            Array(SpacePageViewMode.allCases)"), "Canvas view switch must preserve its original segmented appearance")
        require(cycle.components(separatedBy: "SeqraSegmentedControl(").count == 3, "Cycle filters must continue using the shared segmented control")
        require(components.contains("struct SeqraSegmentedControl"), "shared segmented control is missing")

        require(taskPage.contains("let workflow: [TaskDisplayStatus] = [.todo, .planning, .active]"), "Task workflow order must be todo → planning → active")
        require(taskPage.contains("tasksWith(.overdue).isEmpty ? workflow + [.overdue] : [.overdue] + workflow"), "Task overdue group must move dynamically around the workflow")

        require(today.contains("symbol: \"calendar-sync\""), "Today inheritance action must use calendar-sync")
        require(FileManager.default.fileExists(atPath: source.appendingPathComponent("LucideIcons/calendar-sync.svg").path), "calendar-sync Lucide resource is missing")

        require(data.contains("GeometryReader { viewport in"), "Data page must measure the stable outer viewport")
        require(data.contains(".frame(width: stableContentWidth(in: viewport.size.width), alignment: .leading)"), "Data page content width must stay independent of report/scroll state")
        require(data.contains(".frame(width: viewport.size.width, alignment: .top)"), "Data page must keep an invariant scroll-content canvas")

        require(!settings.contains(".toggleStyle(.switch)"), "Settings must not mix in the system switch style")
        require(!settings.contains("                        Stepper("), "Settings must not mix in the system Stepper style")
        require(settings.contains("SeqraSettingsToggleStyle"), "Settings shared toggle style is missing")
        require(settings.contains("Array(SeqraCloseAction.allCases)"), "Close action must use the shared segmented control")
        require(!settings.contains("private func pickerRow"), "Close action must not fall back to a menu picker")
        require(settings.contains("SettingsStepper"), "Settings shared stepper is missing")
        require(settings.contains("SettingsActionButtonStyle"), "Settings shared action button style is missing")
        let backupRow = block(in: settings, from: "title: \"保留备份数量\"", to: "if !backupMessage.isEmpty")
        let stepperIndex = backupRow.range(of: "SettingsStepper(")?.lowerBound
        let dataDirectoryIndex = backupRow.range(of: "LucideLabel(\"数据目录\"")?.lowerBound
        let backupDirectoryIndex = backupRow.range(of: "LucideLabel(\"备份目录\"")?.lowerBound
        let backupNowIndex = backupRow.range(of: "LucideLabel(\"立即备份\"")?.lowerBound
        require(
            stepperIndex != nil && dataDirectoryIndex != nil && backupDirectoryIndex != nil && backupNowIndex != nil
                && stepperIndex! < dataDirectoryIndex!
                && dataDirectoryIndex! < backupDirectoryIndex!
                && backupDirectoryIndex! < backupNowIndex!,
            "Backup row must stay count → data directory → backup directory → backup now"
        )
        let mobileSync = block(in: settings, from: "private var mobileSyncSection", to: "private var closeActionDetail")
        let serverConnectionRow = block(in: mobileSync, from: "settingRow(title: \"服务器连接\"", to: "settingRow(title: \"配对码\"")
        require(serverConnectionRow.contains("LucideLabel(\"启动服务\"") && serverConnectionRow.contains("LucideLabel(\"停止服务\"") && serverConnectionRow.contains("LucideLabel(\"刷新服务\""), "Server controls must stay in the server connection row")
        let syncSecurityRow = block(in: mobileSync, from: "title: \"同步安全\"", to: "if !pairedDevices.isEmpty")
        require(syncSecurityRow.contains("LucideIcon(symbol: \"checkmark.shield\"") && syncSecurityRow.contains("LucideLabel(\"立即同步\""), "Sync shield and immediate sync action must stay in the same row")

        for rawTheme in ["seqraPurple", "nightBlue", "ricePaper", "inkGreen", "sakuraPink", "graphite"] {
            require(theme.contains("case .\(rawTheme):"), "theme \(rawTheme) is missing")
        }

        if failures.isEmpty {
            print("Mac UI/data boundary validation passed: data isolation, navigation, shared controls, task ordering, Lucide resources, accessibility, canvas geometry and themes")
        } else {
            failures.forEach { fputs("FAIL: \($0)\n", stderr) }
            exit(1)
        }
    }

    private static func read(_ root: URL, _ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private static func block(in text: String, from start: String, to end: String) -> String {
        guard let startRange = text.range(of: start) else { return "" }
        let suffix = text[startRange.lowerBound...]
        guard let endRange = suffix.range(of: end) else { return String(suffix) }
        return String(suffix[..<endRange.lowerBound])
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { failures.append(message) }
    }
}
