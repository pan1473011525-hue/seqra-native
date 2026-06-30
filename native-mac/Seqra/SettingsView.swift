import SwiftUI
import AppKit

struct SettingsView: View {
    @AppStorage(AppSettings.Keys.launchAtLogin) private var launchAtLogin = false
    @AppStorage(AppSettings.Keys.closeAction) private var closeAction = SeqraCloseAction.hide.rawValue
    @AppStorage(AppSettings.Keys.restoreWindowState) private var restoreWindowState = true
    @AppStorage(AppSettings.Keys.startupFocus) private var startupFocus = SeqraStartupFocus.current.rawValue
    @AppStorage(AppSettings.Keys.defaultViewMode) private var defaultViewMode = PlannerViewMode.week.rawValue
    @AppStorage(AppSettings.Keys.defaultTaskModule) private var defaultTaskModule = "内容生产"
    @AppStorage(AppSettings.Keys.defaultTaskOwner) private var defaultTaskOwner = "我"
    @AppStorage(AppSettings.Keys.showCompletedInCurrent) private var showCompletedInCurrent = true
    @AppStorage(AppSettings.Keys.automaticDailyBackup) private var automaticDailyBackup = true
    @AppStorage(AppSettings.Keys.backupRetentionCount) private var backupRetentionCount = 14
    @AppStorage(AppSettings.Keys.appearanceMode) private var appearanceMode = SeqraAppearanceMode.system.rawValue
    @AppStorage(AppSettings.Keys.taskDensity) private var taskDensity = SeqraTaskDensitySetting.standard.rawValue
    @AppStorage(AppSettings.Keys.reduceMotion) private var reduceMotion = false

    @State private var launchAtLoginMessage = AppSettings.launchAtLoginStatusText
    @State private var backupMessage = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                settingsHeader
                settingsSection("通用", systemImage: "gearshape") {
                    settingRow(
                        title: "开机自启动",
                        detail: launchAtLoginMessage,
                        systemImage: "power"
                    ) {
                        Toggle("", isOn: launchAtLoginBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    settingRow(
                        title: "启动时恢复窗口位置",
                        detail: "记住主窗口上次的位置和尺寸。",
                        systemImage: "macwindow"
                    ) {
                        Toggle("", isOn: $restoreWindowState)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    pickerRow(
                        title: "启动后显示",
                        detail: "决定下次打开序格时先进入哪种任务视角。",
                        systemImage: "rectangle.stack",
                        selection: $startupFocus,
                        values: SeqraStartupFocus.allCases,
                        titleProvider: \.title
                    )

                    pickerRow(
                        title: "外观",
                        detail: "设置主界面和设置页的配色模式。",
                        systemImage: "circle.lefthalf.filled",
                        selection: $appearanceMode,
                        values: SeqraAppearanceMode.allCases,
                        titleProvider: \.title
                    )
                }

                settingsSection("窗口", systemImage: "macwindow.on.rectangle") {
                    pickerRow(
                        title: "点击 X 的操作",
                        detail: closeActionDetail,
                        systemImage: "xmark.circle",
                        selection: $closeAction,
                        values: SeqraCloseAction.allCases,
                        titleProvider: \.title
                    )
                }

                settingsSection("任务", systemImage: "checklist") {
                    pickerRow(
                        title: "默认周期视图",
                        detail: "新窗口和重新启动时使用的周期范围。",
                        systemImage: "calendar",
                        selection: $defaultViewMode,
                        values: PlannerViewMode.allCases,
                        titleProvider: \.rawValue
                    )

                    settingRow(
                        title: "新任务默认模块",
                        detail: "新增任务时预先选中的模块。",
                        systemImage: "square.grid.2x2"
                    ) {
                        TextField("内容生产", text: $defaultTaskModule)
                            .textFieldStyle(.plain)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 160)
                            .settingsFieldChrome()
                    }

                    settingRow(
                        title: "新任务默认负责人",
                        detail: "新增任务时预先填入负责人。",
                        systemImage: "person"
                    ) {
                        TextField("我", text: $defaultTaskOwner)
                            .textFieldStyle(.plain)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 160)
                            .settingsFieldChrome()
                    }

                    settingRow(
                        title: "当前视图显示已完成",
                        detail: "关闭后，当前周期只显示未完成任务；已完成仍可从快速查看进入。",
                        systemImage: "checkmark.circle"
                    ) {
                        Toggle("", isOn: $showCompletedInCurrent)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }

                settingsSection("数据与备份", systemImage: "externaldrive") {
                    settingRow(
                        title: "自动每日备份",
                        detail: "启动时为 SQLite 数据库创建每日快照。",
                        systemImage: "clock.arrow.circlepath"
                    ) {
                        Toggle("", isOn: $automaticDailyBackup)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    settingRow(
                        title: "保留备份数量",
                        detail: "自动和手动备份共用保留上限。",
                        systemImage: "tray.full"
                    ) {
                        Stepper("\(backupRetentionCount)", value: $backupRetentionCount, in: 1...60)
                            .frame(width: 92)
                    }

                    HStack(spacing: 8) {
                        Button {
                            openURL(AppBrand.supportDirectoryURL)
                        } label: {
                            Label("数据目录", systemImage: "folder")
                        }
                        .buttonStyle(SettingsActionButtonStyle())

                        Button {
                            openURL(SQLiteBackupService(database: SQLiteDatabase()).backupDirectoryURL)
                        } label: {
                            Label("备份目录", systemImage: "archivebox")
                        }
                        .buttonStyle(SettingsActionButtonStyle())

                        Button {
                            createManualBackup()
                        } label: {
                            Label("立即备份", systemImage: "plus.square.on.square")
                        }
                        .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                    }

                    if !backupMessage.isEmpty {
                        Text(backupMessage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(backupMessage.contains("失败") ? .red : SeqraTheme.secondaryText)
                            .padding(.top, 2)
                    }
                }

                settingsSection("界面", systemImage: "paintbrush") {
                    pickerRow(
                        title: "任务密度",
                        detail: "控制主界面任务卡片默认显示密度。",
                        systemImage: "rectangle.grid.2x2",
                        selection: $taskDensity,
                        values: SeqraTaskDensitySetting.allCases,
                        titleProvider: \.title
                    )

                    settingRow(
                        title: "减弱动效",
                        detail: "降低选择、悬停和展开动画幅度。",
                        systemImage: "dial.low"
                    ) {
                        Toggle("", isOn: $reduceMotion)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }
            .padding(20)
        }
        .frame(width: 620)
        .frame(minHeight: 680)
        .background(SeqraTheme.sidebarBackground)
        .preferredColorScheme((SeqraAppearanceMode(rawValue: appearanceMode) ?? .system).colorScheme)
        .background(SeqraWindowConfigurator(role: .settings))
        .onAppear {
            AppSettings.applyAppearanceMode(SeqraAppearanceMode(rawValue: appearanceMode) ?? .system)
            launchAtLogin = AppSettings.launchAtLoginToggleValue
            launchAtLoginMessage = AppSettings.launchAtLoginStatusText
        }
        .onChange(of: appearanceMode) { _, newValue in
            AppSettings.applyAppearanceMode(SeqraAppearanceMode(rawValue: newValue) ?? .system)
        }
    }

    private var settingsHeader: some View {
        HStack(spacing: 12) {
            Image("SidebarIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.divider))

            VStack(alignment: .leading, spacing: 3) {
                Text("序格设置")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(PlannerGlass.text)
                Text("调整启动、窗口、任务和数据习惯")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(SeqraTheme.secondaryText)
            }

            Spacer()
        }
        .padding(.bottom, 4)
    }

    private var closeActionDetail: String {
        (SeqraCloseAction(rawValue: closeAction) ?? .hide).detail
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding {
            launchAtLogin
        } set: { newValue in
            do {
                try AppSettings.setLaunchAtLogin(newValue)
                launchAtLogin = newValue
                launchAtLoginMessage = AppSettings.launchAtLoginStatusText
            } catch {
                launchAtLogin = false
                launchAtLoginMessage = "启用失败：\(error.localizedDescription)"
            }
        }
    }

    private func settingsSection<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(PlannerGlass.accent)
                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(PlannerGlass.text)
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(SeqraTheme.panelBackground.opacity(0.86), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.controlStroke, lineWidth: 1))
        }
    }

    private func settingRow<Accessory: View>(
        title: String,
        detail: String,
        systemImage: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PlannerGlass.accent.opacity(0.9))
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.bold))
                    .foregroundStyle(PlannerGlass.text)
                Text(detail)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SeqraTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 16)
            accessory()
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            Divider().opacity(0.42)
        }
    }

    private func pickerRow<Value: RawRepresentable & Identifiable>(
        title: String,
        detail: String,
        systemImage: String,
        selection: Binding<String>,
        values: [Value],
        titleProvider: KeyPath<Value, String>
    ) -> some View where Value.RawValue == String {
        settingRow(title: title, detail: detail, systemImage: systemImage) {
            Picker(title, selection: selection) {
                ForEach(values) { value in
                    Text(value[keyPath: titleProvider]).tag(value.rawValue)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 150)
        }
    }

    private func openURL(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    private func createManualBackup() {
        let result = SQLiteBackupService(database: SQLiteDatabase())
            .createManualBackup(keepLatest: backupRetentionCount)
        backupMessage = result.message
    }
}

private extension View {
    func settingsFieldChrome() -> some View {
        padding(.horizontal, 10)
            .frame(height: 30)
            .background(SeqraTheme.fieldBackground, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(SeqraTheme.fieldStroke, lineWidth: 1))
    }
}

struct SettingsActionButtonStyle: ButtonStyle {
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.bold))
            .foregroundStyle(isPrimary ? .white : PlannerGlass.text)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(
                isPrimary ? PlannerGlass.accentMaterial : SeqraTheme.controlFill,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SeqraTheme.controlStroke, lineWidth: 1))
            .offset(y: configuration.isPressed ? 1 : 0)
            .scaleEffect(configuration.isPressed ? 0.995 : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}
