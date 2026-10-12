import SwiftUI
import AppKit
import CoreWLAN
import UniformTypeIdentifiers

private struct LocalLanAddress: Equatable {
    enum Priority: Int, Comparable {
        case wifi = 0
        case ethernet = 1

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var logLabel: String {
            switch self {
            case .wifi: return "wifi"
            case .ethernet: return "ethernet"
            }
        }
    }

    let interfaceName: String
    let address: String
    let priority: Priority
}

/// Seqra 2.0 设置页（v2-9/14）。
/// 分区：主题（六款内置主题，ThemeManager 驱动）/ 通用 / 窗口 / 任务 /
/// 数据与备份 / 手机同步 / 关于。已删除 1.x 失效项（任务密度、默认视图、默认排序、
/// 旧外观系统等）；分组卡片 + 11 semibold secondary 组标题 + 统一行高。
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var store: PlannerStore

    @AppStorage(AppSettings.Keys.launchAtLogin) private var launchAtLogin = false
    @AppStorage(AppSettings.Keys.closeAction) private var closeAction = SeqraCloseAction.hide.rawValue
    @AppStorage(AppSettings.Keys.restoreWindowState) private var restoreWindowState = true
    @AppStorage(AppSettings.Keys.defaultTaskOwner) private var defaultTaskOwner = "我"
    @AppStorage(AppSettings.Keys.automaticDailyBackup) private var automaticDailyBackup = true
    @AppStorage(AppSettings.Keys.backupRetentionCount) private var backupRetentionCount = 14
    @AppStorage(AppSettings.Keys.reduceMotion) private var reduceMotion = false

    private enum Category: String, CaseIterable, Identifiable {
        case appearance = "外观与通用", sync = "手机同步", model = "总结模型", data = "数据与关于"
        var id: String { rawValue }
    }
    @State private var category: Category = .appearance
    @State private var launchAtLoginMessage = AppSettings.launchAtLoginStatusText
    @State private var backupMessage = ""
    @State private var pendingJSONImport: URL?
    @State private var showJSONImportConfirmation = false
    @State private var syncServerStatus = ""
    @State private var syncServerStatusColor: Color = SeqraTheme.secondaryText
    @State private var isCheckingSyncServer = false
    @State private var qrPayload = ""
    @State private var pairedDevices: [ServerDeviceDTO] = []
    @State private var syncMessage = ""
    @State private var isSyncing = false
    @State private var syncGate = WorkspaceSyncGate()
    @State private var localLanAddress: LocalLanAddress?
    @State private var detectedWiFiSSID: String?
    @State private var isDetectingNetwork = false
    @State private var isServerRunning = false
    @State private var isStartingServer = false
    @State private var isStoppingServer = false
    @State private var syncServerPID: Int32?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SeqraTheme.spacing20) {
                SeqraSegmentedControl(Array(Category.allCases), selection: $category, title: \.rawValue, itemWidth: 118)
                    .padding(.bottom, 20)
                if category == .sync { mobileSyncSection }
                if category == .model { SummarySettingsView() }
                if category == .appearance {
                appearanceSection
                settingsSection("通用") {
                    settingRow(
                        title: "开机自启动",
                        detail: launchAtLoginMessage
                    ) {
                        Toggle("开机自启动", isOn: launchAtLoginBinding)
                            .labelsHidden()
                            .toggleStyle(SeqraSettingsToggleStyle())
                            .accessibilityLabel("开机自启动")
                    }

                    settingRow(
                        title: "启动时恢复窗口位置",
                        detail: "记住主窗口上次的位置和尺寸。"
                    ) {
                        Toggle("启动时恢复窗口位置", isOn: $restoreWindowState)
                            .labelsHidden()
                            .toggleStyle(SeqraSettingsToggleStyle())
                            .accessibilityLabel("启动时恢复窗口位置")
                    }

                    settingRow(
                        title: "减弱动效",
                        detail: "降低选择、悬停和展开动画幅度。"
                    ) {
                        Toggle("减弱动效", isOn: $reduceMotion)
                            .labelsHidden()
                            .toggleStyle(SeqraSettingsToggleStyle())
                            .accessibilityLabel("减弱动效")
                    }
                }

                settingsSection("窗口") {
                    settingRow(
                        title: "点击 X 的操作",
                        detail: closeActionDetail
                    ) {
                        SeqraSegmentedControl(
                            Array(SeqraCloseAction.allCases),
                            selection: closeActionBinding,
                            title: \.title
                        )
                    }
                }

                settingsSection("任务") {
                    settingRow(
                        title: "新任务默认负责人",
                        detail: "新增任务时预先填入负责人。"
                    ) {
                        TextField("我", text: $defaultTaskOwner)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .settingsFieldChrome()
                    }
                }

                }
                if category == .data {
                settingsSection("数据与备份") {
                    settingRow(
                        title: "自动每日备份",
                        detail: "启动时为 SQLite 数据库创建每日快照。"
                    ) {
                        Toggle("自动每日备份", isOn: $automaticDailyBackup)
                            .labelsHidden()
                            .toggleStyle(SeqraSettingsToggleStyle())
                            .accessibilityLabel("自动每日备份")
                    }

                    settingRow(
                        title: "保留备份数量",
                        detail: "自动和手动备份共用保留上限。"
                    ) {
                        HStack(spacing: 8) {
                            SettingsStepper(
                                value: $backupRetentionCount,
                                range: 1...60,
                                accessibilityLabel: "保留备份数量"
                            )

                            Button {
                                openURL(AppBrand.supportDirectoryURL)
                            } label: {
                                LucideLabel("数据目录", symbol: "folder")
                            }
                            .buttonStyle(SettingsActionButtonStyle())

                            Button {
                                openURL(SQLiteBackupService(database: SQLiteDatabase()).backupDirectoryURL)
                            } label: {
                                LucideLabel("备份目录", symbol: "archivebox")
                            }
                            .buttonStyle(SettingsActionButtonStyle())

                            Button {
                                createManualBackup()
                            } label: {
                                LucideLabel("立即备份", symbol: "plus.square.on.square")
                            }
                            .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        }
                        .fixedSize()
                    }

                    settingRow(
                        title: "JSON 任务导入与导出",
                        detail: "导出任务；导入将替换任务列表，操作前自动备份。"
                    ) {
                        HStack(spacing: 8) {
                            Button { exportJSON() } label: { LucideLabel("导出 JSON", symbol: "arrow.up") }
                                .buttonStyle(SettingsActionButtonStyle())
                            Button { chooseJSONImport() } label: { LucideLabel("导入 JSON", symbol: "arrow.down") }
                                .buttonStyle(SettingsActionButtonStyle())
                        }
                        .fixedSize()
                    }

                    if !backupMessage.isEmpty {
                        Text(backupMessage)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(backupMessage.contains("失败") ? SeqraTheme.danger : SeqraTheme.textSecondary)
                            .padding(.bottom, 6)
                    }
                }

                settingsSection("关于") {
                    HStack(spacing: 10) {
                        Image("SidebarIcon")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 30, height: 30)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(SeqraTheme.cardBorder))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AppBrand.nameCN)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(SeqraTheme.textPrimary)
                            Text("版本 \(AppBrand.version)（macOS）· 本地优先的个人排期工具")
                                .font(.system(size: 11))
                                .foregroundStyle(SeqraTheme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 10)
                }
                            }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 32)
            .padding(.vertical, SeqraTheme.spacing20)
        }
        .seqraPlainScroll()
        // v3：删除固定 .frame(width: 620)——内容列与其他页一致（max 860 居中 + 24/20 padding），
        // 主窗口内进入设置页不再宽度跳变；独立设置窗口按内容理想宽度自适应。
        .background(GlassWorkspaceBackground())
        // Settings observes the selected theme directly, so choosing a theme
        // refreshes its tint and selection state without rebuilding the app.
        .tint(SeqraTheme.accent)
        .onAppear {
            detectNetwork()
            refreshServerState()
            #if DEBUG
            if isPairingQAMode { category = .sync; generatePairing() }
            #endif
            launchAtLogin = AppSettings.launchAtLoginToggleValue
            launchAtLoginMessage = AppSettings.launchAtLoginStatusText
        }
        .onChange(of: appState.pairingRegenerationRequest) { _, _ in generatePairing() }
        .alert("导入 JSON 任务", isPresented: $showJSONImportConfirmation) {
            Button("取消", role: .cancel) { pendingJSONImport = nil }
                .keyboardShortcut(.defaultAction)
            Button("备份并替换任务", role: .destructive) {
                if let url = pendingJSONImport {
                    backupMessage = store.importData(from: url) ? "JSON 任务导入完成，已保留导入前备份。" : "JSON 导入失败，请查看错误提示。"
                }
                pendingJSONImport = nil
            }
        } message: {
            Text("将使用所选文件替换当前任务列表；文件中没有的任务会被移除。同 ID 任务的文件夹链接和活动记录会保留。此操作不能撤销，导入前会创建数据库备份。")
        }
    }

    private var mobileSyncSection: some View {
        settingsSection("手机同步") {
            settingRow(title: "本机网络", detail: networkDetail) {
                if isDetectingNetwork {
                    ProgressView().scaleEffect(0.6)
                } else {
                    HStack(spacing: 6) {
                        LucideIcon(symbol: localLanAddress == nil ? "wifi.slash" : "wifi", size: 12)
                            .foregroundStyle(localLanAddress == nil ? SeqraTheme.danger : SeqraTheme.success)
                        Text(displayLanAddress)
                            .font(.caption.monospaced())
                            .foregroundStyle(SeqraTheme.textPrimary)
                    }
                }
            }

            settingRow(title: "服务器连接", detail: syncServerDetail) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(serverStatusDotColor)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    if isStartingServer || isCheckingSyncServer || isStoppingServer {
                        ProgressView()
                            .scaleEffect(0.6)
                            .accessibilityLabel("正在更新服务器状态")
                    }

                    Button { startServer() } label: {
                        LucideLabel("启动服务", symbol: "play.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                    .disabled(isServerRunning || isStartingServer || isStoppingServer)
                    .fixedSize()

                    Button { stopServer() } label: {
                        LucideLabel("停止服务", symbol: "stop.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                    .disabled(isStartingServer || isStoppingServer)
                    .fixedSize()

                    Button { refreshServer() } label: {
                        LucideLabel("刷新服务", symbol: "arrow.clockwise")
                    }
                    .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                    .disabled(isStartingServer || isStoppingServer || localLanAddress == nil)
                    .fixedSize()
                }
                .fixedSize()
            }

            settingRow(title: "配对码", detail: pairingDetail) {
                Button { ensureServerThenPair() } label: {
                    LucideLabel("生成配对码", symbol: "qrcode")
                        .font(.caption)
                }
                .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                .disabled(isStartingServer || appState.pairingIsGenerating || localLanAddress == nil)
                .fixedSize()
            }

            settingRow(
                title: "同步安全",
                detail: "公网明文 HTTP 已阻断；移动端同步需设备签名。本机数据库 SQLCipher 加密待接入。"
            ) {
                HStack(spacing: 8) {
                    LucideIcon(symbol: "checkmark.shield", size: 12)
                        .foregroundStyle(SeqraTheme.success)
                        .accessibilityHidden(true)

                    if isSyncing || isStartingServer {
                        ProgressView()
                            .scaleEffect(0.6)
                            .accessibilityLabel("正在同步")
                    }

                    Button { ensureServerThenSync() } label: {
                        LucideLabel("立即同步", symbol: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                    .disabled(isSyncing || isStartingServer || localLanAddress == nil)
                    .fixedSize()
                }
                .fixedSize()
            }

            if !pairedDevices.isEmpty {
                settingRow(title: "已配对设备", detail: "共 \(pairedDevices.count) 台设备") {
                    Menu {
                        ForEach(pairedDevices, id: \.id) { device in
                            Button(role: .destructive) { removeDevice(device.id) } label: {
                                LucideLabel("移除 \(device.device_name)", symbol: "xmark.circle")
                            }
                        }
                    } label: {
                        LucideLabel("管理", symbol: "ellipsis.circle")
                            .font(.caption)
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                    .fixedSize()
                }

                ForEach(pairedDevices, id: \.id) { device in
                    HStack(spacing: 6) {
                        LucideIcon(symbol: device.platform == "ios" ? "iphone" : "desktopcomputer", size: 12)
                            .foregroundStyle(SeqraTheme.accent)
                        Text(device.device_name)
                            .font(.caption)
                            .foregroundStyle(SeqraTheme.textPrimary)
                        Spacer()
                    }
                    .padding(.vertical, 3)
                }
            }

            if !syncMessage.isEmpty {
                Text(syncMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(syncMessage.contains("失败") || syncMessage.contains("无法") ? SeqraTheme.danger : SeqraTheme.textSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 8)
            }
        }
    }

    private var closeActionDetail: String {
        (SeqraCloseAction(rawValue: closeAction) ?? .hide).detail
    }

    private var closeActionBinding: Binding<SeqraCloseAction> {
        Binding(
            get: { SeqraCloseAction(rawValue: closeAction) ?? .hide },
            set: { closeAction = $0.rawValue }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding {
            launchAtLogin
        } set: { newValue in
            do {
                try AppSettings.setLaunchAtLogin(newValue)
                launchAtLogin = AppSettings.launchAtLoginToggleValue
                launchAtLoginMessage = AppSettings.launchAtLoginStatusText
            } catch {
                launchAtLogin = AppSettings.launchAtLoginToggleValue
                launchAtLoginMessage = "修改失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: - 主题

    /// 仅提供六款经过可读性校验的内置主题。
    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("主题").font(.system(size: 14, weight: .medium))
            HStack(spacing: 20) { ForEach(theme.themes) { option in themeCard(option) } }
            if theme.hasPreservedLegacyTheme {
                Text("旧自定义主题数据已保留；当前使用内置主题，尚未迁移旧配色。")
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textSecondary)
            }
        }.padding(.bottom, 10)
    }

    /// 主题卡：三色小样圆角块（背景底 + 前景卡 + 强调条）+ 名称，选中态 accent 描边。
    private func themeCard(_ option: ThemeOption) -> some View {
        let isSelected = theme.presetID == option.id
        let palette = option.palette
        return Button { theme.applyTheme(option) } label: {
            VStack(alignment: .leading, spacing: 12) {
                Capsule().fill(palette.accent).frame(width: 32, height: 4)
                Capsule().fill(palette.textTertiary.opacity(0.3)).frame(height: 3)
                Spacer(minLength: 6)
                Text(option.title).font(.system(size: 12)).foregroundStyle(palette.textPrimary)
            }.padding(16).frame(maxWidth: .infinity).frame(height: 92)
                .background(palette.appBackground, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(isSelected ? SeqraTheme.accent : Color.clear, lineWidth: 1))
        }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Sync computed

    private var networkDetail: String {
        if isDemoScreenshotMode {
            return "演示网络 · en0 — 移动端需连接同一 Wi-Fi。"
        }
        guard let localLanAddress else {
            return "无法获取局域网地址，请检查网络连接。"
        }
        let ssidPart = detectedWiFiSSID.map { "「\($0)」" } ?? "当前网络"
        return "\(ssidPart) · \(localLanAddress.interfaceName) — 你的 iPhone 也需要连接同一 Wi-Fi。"
    }

    private var syncServerDetail: String {
        if isServerRunning {
            return "局域网同步服务运行中：\(resolvedServerURL)"
        }
        if !syncServerStatus.isEmpty {
            return syncServerStatus
        }
        if localLanAddress == nil {
            return "无法获取局域网地址，请检查网络连接。"
        }
        return "点击「生成配对码」将自动启动同步服务。"
    }

    private var pairingDetail: String {
        if !qrPayload.isEmpty {
            return "已生成配对码，可在连接手机窗口中扫描；到期后请重新生成。"
        }
        return "点击生成后，用 iPhone 扫码完成配对。"
    }

    private var serverStatusDotColor: Color {
        if isServerRunning { return SeqraTheme.success }
        if isCheckingSyncServer || isStartingServer { return SeqraTheme.warning }
        return SeqraTheme.textTertiary
    }

    private var resolvedServerURL: String {
        if isDemoScreenshotMode {
            return "https://192.168.0.42:3101"
        }
        guard let localLanAddress else { return "" }
        return "https://\(localLanAddress.address):\(AppBrand.lanSyncPort)"
    }

    private var desktopServerURL: String {
        "http://127.0.0.1:\(AppBrand.desktopSyncPort)"
    }

    private var displayLanAddress: String {
        if isDemoScreenshotMode {
            return "192.168.0.42"
        }
        return localLanAddress?.address ?? "未检测到"
    }

    private var isDemoScreenshotMode: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--seqra-demo-data")
        #else
        false
        #endif
    }

    // MARK: - Shared components

    /// 分组卡片：11 semibold secondary 组标题 + 白卡（radius 12 / cardBorder）。
    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if category != .appearance {
                Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(SeqraTheme.textPrimary)
            }
            VStack(alignment: .leading, spacing: 0) { content() }
        }
    }

    /// 统一设置行：标题 12 medium + 说明 11 secondary + 右侧控件。
    /// v4：删除行间分隔线——卡片内部只用行间距（上下 padding 10 → 行间 20）分隔，仅保留卡片外框。
    private func settingRow<Accessory: View>(
        title: String,
        detail: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SeqraTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(SeqraTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 16)
            accessory()
        }
        .frame(minHeight: 76)
        .overlay(alignment: .bottom) { Rectangle().fill(SeqraTheme.divider.opacity(0.5)).frame(height: 0.5) }
    }

    private func openURL(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    private func exportJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Seqra-tasks.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        backupMessage = store.exportData(to: url) ? "JSON 任务已导出。" : "JSON 导出失败，请查看错误提示。"
    }

    private func chooseJSONImport() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pendingJSONImport = url
        showJSONImportConfirmation = true
    }

    private func createManualBackup() {
        let result = SQLiteBackupService(database: SQLiteDatabase())
            .createManualBackup(keepLatest: backupRetentionCount)
        backupMessage = result.message
    }

    // MARK: - Sync methods

    private func detectNetwork() {
        isDetectingNetwork = true
        DispatchQueue.global(qos: .userInitiated).async {
            let address = Self.fetchLocalLanAddress()
            let ssid = address?.priority == .wifi
                ? Self.fetchWiFiSSID(interfaceName: address?.interfaceName)
                : nil
            DispatchQueue.main.async {
                self.localLanAddress = address
                self.detectedWiFiSSID = ssid
                self.isDetectingNetwork = false
            }
        }
    }

    nonisolated static func fetchWiFiSSID(interfaceName: String?) -> String? {
        guard let interfaceName, !interfaceName.isEmpty else { return nil }
        if let interface = CWWiFiClient.shared().interface(), interface.interfaceName == interfaceName {
            return interface.ssid()
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        task.arguments = ["-getairportnetwork", interfaceName]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            guard let colonRange = output.range(of: ": ") else { return nil }
            let name = String(output[colonRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : name
        } catch {
            return nil
        }
    }

    nonisolated private static func fetchLocalLanAddress() -> LocalLanAddress? {
        let hardware = networkHardwareInterfaces()
        var candidates: [LocalLanAddress] = []
        var logs: [String] = ["[SeqraLAN] Detected interfaces:"]
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            NSLog("[SeqraLAN] Detected interfaces: unavailable")
            return nil
        }
        defer { freeifaddrs(ifaddr) }

        var current: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = current {
            let interface = ptr.pointee
            let name = String(cString: interface.ifa_name)
            guard let socketAddress = interface.ifa_addr,
                  socketAddress.pointee.sa_family == UInt8(AF_INET) else {
                current = interface.ifa_next
                continue
            }

            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(socketAddress, socklen_t(socketAddress.pointee.sa_len),
                        &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
            let address = String(decoding: hostname.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)), as: UTF8.self)
            let flags = interface.ifa_flags

            if isIgnoredInterface(name) {
                logs.append("\(name): \(address) ignored: virtual/vpn/loopback")
            } else if (flags & UInt32(IFF_UP)) == 0 || (flags & UInt32(IFF_RUNNING)) == 0 {
                logs.append("\(name): \(address) ignored: inactive")
            } else if !isPrivateLanIPv4(address) {
                logs.append("\(name): \(address) ignored: not-private-lan")
            } else {
                let priority: LocalLanAddress.Priority
                if hardware.wifi.contains(name) {
                    priority = .wifi
                } else if hardware.ethernet.contains(name) {
                    priority = .ethernet
                } else if name.hasPrefix("en") {
                    priority = .ethernet
                } else {
                    logs.append("\(name): \(address) ignored: not-wifi-or-ethernet")
                    current = interface.ifa_next
                    continue
                }
                candidates.append(LocalLanAddress(interfaceName: name, address: address, priority: priority))
                logs.append("\(name): \(address) priority: \(priority.logLabel)")
            }
            current = interface.ifa_next
        }

        let selected = candidates.sorted { left, right in
            if left.priority != right.priority {
                return left.priority < right.priority
            }
            if left.interfaceName != right.interfaceName {
                return left.interfaceName < right.interfaceName
            }
            return left.address < right.address
        }.first
        logs.append(selected.map { "Selected: \($0.interfaceName) \($0.address) priority: \($0.priority.logLabel)" } ?? "Selected: none")
        NSLog("\(logs.joined(separator: "\n"))")
        return selected
    }

    nonisolated private static func networkHardwareInterfaces() -> (wifi: Set<String>, ethernet: Set<String>) {
        let result = runProcess(executable: "/usr/sbin/networksetup", arguments: ["-listallhardwareports"])
        var wifi = Set<String>()
        var ethernet = Set<String>()
        if let interfaceName = CWWiFiClient.shared().interface()?.interfaceName {
            wifi.insert(interfaceName)
        }
        guard result.status == 0 else { return (wifi, ethernet) }
        var hardwarePort = ""
        for rawLine in result.output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("Hardware Port:") {
                hardwarePort = line.replacingOccurrences(of: "Hardware Port:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Device:") {
                let interfaceName = line.replacingOccurrences(of: "Device:", with: "").trimmingCharacters(in: .whitespaces)
                let port = hardwarePort.lowercased()
                if port.contains("wi-fi") || port.contains("wifi") {
                    wifi.insert(interfaceName)
                } else if port.contains("ethernet") {
                    ethernet.insert(interfaceName)
                }
            }
        }
        return (wifi, ethernet)
    }

    nonisolated private static func isIgnoredInterface(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower == "lo0"
            || lower.hasPrefix("utun")
            || lower.hasPrefix("ppp")
            || lower.hasPrefix("ipsec")
            || lower.hasPrefix("tap")
            || lower.hasPrefix("tun")
            || lower.hasPrefix("bridge")
            || lower.contains("docker")
            || lower.contains("vbox")
            || lower.contains("vmnet")
            || lower.contains("vmware")
    }

    nonisolated private static func isPrivateLanIPv4(_ address: String) -> Bool {
        let parts = address.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4, parts.allSatisfy({ (0...255).contains($0) }) else { return false }
        if parts[0] == 127 || (parts[0] == 169 && parts[1] == 254) { return false }
        if parts[0] == 10 || (parts[0] == 192 && parts[1] == 168) { return true }
        return parts[0] == 172 && (16...31).contains(parts[1])
    }

    private func refreshServerState() {
        guard !isDemoScreenshotMode else { return }
        Task { @MainActor in
            let service = ServerConnectionService()
            try? service.setServerBaseURL(desktopServerURL)
            let result = await service.checkHealth()
            let pid = await Task.detached { Self.activeOwnedServerPID() }.value
            guard !isStartingServer, !isStoppingServer else { return }
            if case .reachable = result.status, let pid {
                markServerRunning(pid)
            }
        }
    }

    private func markServerRunning(_ pid: Int32) {
        syncServerPID = pid
        isServerRunning = true
        syncServerStatus = "同步服务正在运行"
        syncServerStatusColor = .green
        syncMessage = ""
    }

    private func startServer(completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        guard !isStartingServer, !isStoppingServer else { return }
        isStartingServer = true
        syncServerStatus = "正在检查同步服务…"
        syncServerStatusColor = .orange
        let serverDir = Self.syncServerDirectoryPath()
        let nodePath = Self.nodeExecutablePath()
        Task { @MainActor in
            defer { isStartingServer = false }
            let service = ServerConnectionService()
            try? service.setServerBaseURL(desktopServerURL)
            let existing = await service.checkHealth()
            let activePID = await Task.detached { Self.activeOwnedServerPID() }.value
            if case .reachable = existing.status, let activePID {
                markServerRunning(activePID)
                completion?(true)
                return
            }
            let occupied = await Task.detached {
                [AppBrand.desktopSyncPort, AppBrand.lanSyncPort].filter { !Self.listeningPIDs(onPort: $0).isEmpty }
            }.value
            guard occupied.isEmpty else {
                isServerRunning = false
                let owned = await Task.detached { Self.ownedServerPIDs() }.value
                let message = owned.isEmpty
                    ? "同步端口 \(occupied.map(String.init).joined(separator: "、")) 被其他程序占用，请释放端口后重试。"
                    : "已有序格同步进程未就绪，请点击「刷新服务」重新启动。"
                syncServerStatus = message; syncMessage = message; syncServerStatusColor = .red
                completion?(false)
                return
            }
            syncServerStatus = "正在启动同步服务…"
            let launch = await Task.detached { Self.launchSyncServer(nodePath: nodePath, serverDir: serverDir) }.value
            if let pid = launch.pid {
                for _ in 0..<12 {
                    let result = await service.checkHealth()
                    let readyPID = await Task.detached { Self.activeOwnedServerPID() }.value
                    if case .reachable = result.status, readyPID == pid {
                        markServerRunning(pid); completion?(true); return
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            isServerRunning = false
            syncServerStatus = launch.error ?? "同步服务未完成启动，请点击「刷新服务」重试。"
            syncServerStatusColor = .red
            syncMessage = syncServerStatus
            completion?(false)
        }
    }

    nonisolated private static func launchSyncServer(nodePath: String, serverDir: String) -> (pid: Int32?, error: String?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: nodePath)
        process.arguments = [URL(fileURLWithPath: serverDir).appendingPathComponent("src/index.js").path]
        process.currentDirectoryURL = URL(fileURLWithPath: serverDir)
        process.environment = AppBrand.syncServerEnvironment
        do {
            // A persistent log avoids an undrained Pipe blocking a long-running server.
            let directory = AppBrand.syncLogDirectoryURL
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let logURL = directory.appendingPathComponent("sync-server.log")
            if !FileManager.default.fileExists(atPath: logURL.path) {
                FileManager.default.createFile(atPath: logURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
            }
            let log = try FileHandle(forWritingTo: logURL)
            defer { try? log.close() }
            if try log.seekToEnd() > 512 * 1024 { try log.truncate(atOffset: 0) }
            let offset = try log.seekToEnd()
            process.standardOutput = log; process.standardError = log
            try process.run()
            Thread.sleep(forTimeInterval: 0.4)
            if process.isRunning { return (process.processIdentifier, nil) }
            process.waitUntilExit()
            let reader = try FileHandle(forReadingFrom: logURL)
            defer { try? reader.close() }
            try reader.seek(toOffset: offset)
            let output = String(data: try reader.readToEnd() ?? Data(), encoding: .utf8) ?? ""
            return (nil, syncStartupError(output))
        } catch { return (nil, "同步服务启动失败：" + error.localizedDescription) }
    }

    nonisolated static func syncStartupError(_ output: String) -> String {
        if output.contains("EADDRINUSE") { return "同步端口被占用。请点击「刷新服务」；若为其他程序占用，请先释放端口。" }
        if output.contains("EACCES") || output.contains("EPERM") { return "同步服务没有所需的文件或端口访问权限，请检查系统权限。" }
        if output.contains("MODULE_NOT_FOUND") || output.contains("NODE_MODULE_VERSION") { return "内置同步组件不完整，请使用完整安装包更新应用。" }
        let detail = output.components(separatedBy: .newlines).last { $0.contains("Error:") || $0.contains("SEQRA_START_FAILED") }
        return "同步服务启动失败：" + (detail.map { String($0.prefix(200)) } ?? "请查看数据目录下 logs/sync-server.log 获取完整日志。")
    }

    nonisolated private static func syncServerDirectoryPath() -> String {
        if let bundledServerURL = Bundle.main.resourceURL?.appendingPathComponent("sync-server"),
           FileManager.default.fileExists(atPath: bundledServerURL.appendingPathComponent("src/index.js").path) {
            return bundledServerURL.path
        }
        return NSHomeDirectory() + "/Documents/工作快速排期/server"
    }

    nonisolated private static func nodeExecutablePath() -> String {
        if let bundledNodeURL = Bundle.main.resourceURL?.appendingPathComponent("node/bin/node"),
           FileManager.default.isExecutableFile(atPath: bundledNodeURL.path) {
            return bundledNodeURL.path
        }
        return NSHomeDirectory() + "/.local/bin/node"
    }

    private func stopServer(restartAfterStop: Bool = false) {
        guard !isStoppingServer else { return }
        isStoppingServer = true
        syncServerStatus = "正在停止同步服务…"
        syncServerStatusColor = .orange
        let candidatePID = syncServerPID

        DispatchQueue.global(qos: .userInitiated).async {
            let pids = Set(Self.ownedServerPIDs() + [candidatePID].compactMap { $0 })
                .filter { Self.isOwnedSeqraServer(pid: $0) }
            for pid in pids { _ = Self.runProcess(executable: "/bin/kill", arguments: [String(pid)]) }
            for _ in 0..<20 {
                if !pids.contains(where: { Self.isOwnedSeqraServer(pid: $0) }) { break }
                Thread.sleep(forTimeInterval: 0.1)
            }
            let stillRunning = pids.contains { Self.isOwnedSeqraServer(pid: $0) }
            let stoppedPID = pids.first

            DispatchQueue.main.async {
                self.isStoppingServer = false
                self.isServerRunning = stillRunning
                if !stillRunning {
                    self.syncServerPID = nil
                    self.syncServerStatus = stoppedPID == nil ? "未发现由序格启动的同步服务。" : "同步服务已停止。"
                    self.syncServerStatusColor = SeqraTheme.secondaryText
                    self.syncMessage = stoppedPID == nil
                        ? "端口若被其他程序占用，序格不会终止该程序。"
                        : "已停止当前序格同步服务。"
                } else {
                    self.syncServerStatus = "停止失败：序格同步服务仍在运行。"
                    self.syncServerStatusColor = .red
                    self.syncMessage = "无法停止进程 \(stoppedPID.map(String.init) ?? "未知")，请稍后重试。"
                }
                if restartAfterStop && !stillRunning {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        self.startServer()
                    }
                }
            }
        }
    }

    private func refreshServer() {
        syncMessage = ""
        stopServer(restartAfterStop: true)
    }

    nonisolated private static func listeningPIDs(onPort port: Int) -> [String] {
        let result = runProcess(
            executable: "/usr/sbin/lsof",
            arguments: ["-tiTCP:\(port)", "-sTCP:LISTEN"]
        )
        guard result.status == 0 else { return [] }
        return result.output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    nonisolated private static func activeOwnedServerPID() -> Int32? {
        let desktop = Set(listeningPIDs(onPort: AppBrand.desktopSyncPort).compactMap(Int32.init))
        let lan = Set(listeningPIDs(onPort: AppBrand.lanSyncPort).compactMap(Int32.init))
        return desktop.intersection(lan).first { isOwnedSeqraServer(pid: $0) }
    }

    nonisolated private static func ownedServerPIDs() -> [Int32] {
        let listening = [AppBrand.desktopSyncPort, AppBrand.lanSyncPort].flatMap { listeningPIDs(onPort: $0).compactMap(Int32.init) }
        return Array(Set(listening + [persistedSeqraServerPID()].compactMap { $0 }))
            .filter { isOwnedSeqraServer(pid: $0) }
    }

    nonisolated private static func persistedSeqraServerPID() -> Int32? {
        let url = AppBrand.supportDirectoryURL.appendingPathComponent("security/server.pid")
        do {
            return Int32(try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            if (error as NSError).code != NSFileReadNoSuchFileError { NSLog("[SyncServer] PID read failed: %@", error.localizedDescription) }
            return nil
        }
    }

    nonisolated private static func isOwnedSeqraServer(pid: Int32) -> Bool {
        // Ownership is scoped to this build's data directory. Debug must never
        // adopt or stop the Release service, even when both use the same script.
        guard pid > 1, persistedSeqraServerPID() == pid else { return false }
        let result = runProcess(executable: "/bin/ps", arguments: ["eww", "-p", String(pid), "-o", "command="])
        guard result.status == 0 else { return false }
        let environment = " " + result.output.trimmingCharacters(in: .whitespacesAndNewlines) + " "
        guard environment.contains(" SEQRA_DATA_DIR=" + AppBrand.supportDirectoryURL.path + " ") else { return false }
        let command = result.output.lowercased()
        return command.contains("node")
            && command.contains("src/index.js")
            && (command.contains("/sync-server/") || command.contains("/工作快速排期/server/"))
    }

    nonisolated private static func runProcess(executable: String, arguments: [String]) -> (status: Int32, output: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return (task.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        } catch {
            return (-1, error.localizedDescription)
        }
    }

    private func ensureServerURL() -> String {
        let url = desktopServerURL
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        return url
    }

    private func ensureServerThenPair() {
        #if DEBUG
        if isPairingQAMode { generatePairing(); return }
        #endif
        _ = ensureServerURL()
        if !isServerRunning {
            startServer { started in
                if started { self.checkServerAndPair(retries: 12) }
            }
        } else {
            checkServerAndPair()
        }
    }

    private func checkServerAndPair(retries: Int = 0) {
        let url = desktopServerURL
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        isCheckingSyncServer = true
        Task {
            var result = await service.checkHealth()
            for _ in 0..<retries {
                if case .reachable = result.status { break }
                try? await Task.sleep(for: .milliseconds(250))
                result = await service.checkHealth()
            }
            await MainActor.run {
                isCheckingSyncServer = false
                if case .reachable = result.status {
                    isServerRunning = true
                    syncServerStatus = result.message
                    syncServerStatusColor = .green
                    syncMessage = ""
                    generatePairing()
                } else {
                    isServerRunning = false
                    syncServerStatus = result.message
                    syncServerStatusColor = .red
                    syncMessage = result.message
                }
            }
        }
    }

    private func generatePairing() {
        guard !appState.pairingIsGenerating else { return }
        #if DEBUG
        if isPairingQAMode {
            let expiry = Date().addingTimeInterval(ProcessInfo.processInfo.arguments.contains("--seqra-pairing-expired") && appState.pairingPresentation == nil ? -1 : 120)
            // Deliberately not a valid pairing credential; this fixture never contacts a server.
            let payload: [String: Any] = ["app": "Seqra", "type": "seqra-pairing", "version": 3,
                "server": "https://192.0.2.1:3101", "pairingCode": "000000",
                "security": ["requestSigning": "p256-ecdsa-sha256", "transport": "tls-certificate-pinning",
                    "certificateSHA256": String(repeating: "A", count: 44), "publicKeyFormats": ["p256-raw", "spki-der"]],
                "expiresAt": SyncTimestamp.string(from: expiry),
                "qa": "Not a valid pairing credential / " + UUID().uuidString]
            let encoded = (try? JSONSerialization.data(withJSONObject: payload)).flatMap { String(data: $0, encoding: .utf8) } ?? "Seqra UI QA"
            if let image = Self.generateQRImage(from: encoded) {
                appState.pairingPresentation = PairingPresentation(image: image, expiresAt: expiry)
            }
            return
        }
        #endif
        let lanURL = resolvedServerURL
        guard !lanURL.isEmpty else { return }
        let priorID = appState.pairingPresentation?.id
        appState.pairingIsGenerating = true
        appState.pairingError = ""
        let service = ServerConnectionService()
        try? service.setServerBaseURL(desktopServerURL)
        Task { @MainActor in
            defer { appState.pairingIsGenerating = false }
            do {
                let result = try await service.generatePairing(serverURL: lanURL)
                guard let image = Self.generateQRImage(from: result.qrPayload) else {
                    throw NSError(domain: "SeqraPairing", code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "配对码图像生成失败，请重试。"])
                }
                qrPayload = result.qrPayload
                syncMessage = ""
                // A regeneration finishing after dismissal must not reopen the dialog.
                guard priorID == nil || appState.pairingPresentation?.id == priorID else { return }
                appState.pairingPresentation = PairingPresentation(image: image,
                    expiresAt: PairingPresentation.expirationDate(result.expiresAt))
            } catch {
                let message = generateErrorMessage(error)
                syncMessage = message
                if appState.pairingPresentation != nil { appState.pairingError = message }
            }
        }
    }

    #if DEBUG
    private var isPairingQAMode: Bool {
        ProcessInfo.processInfo.arguments.contains("--seqra-glass-qa") &&
        ProcessInfo.processInfo.arguments.contains("--seqra-pairing-qa")
    }
    #endif

    static func generateQRImage(from string: String) -> NSImage? {
        guard let data = string.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("Q", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scale: CGFloat = 10
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rep = NSCIImageRep(ciImage: scaled)
        let nsImage = NSImage(size: rep.size)
        nsImage.addRepresentation(rep)
        return nsImage
    }

    private func ensureServerThenSync() {
        _ = ensureServerURL()
        if !isServerRunning {
            startServer()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                self.performSync()
            }
        } else {
            performSync()
        }
    }

    private func removeDevice(_ id: String) {
        let url = desktopServerURL
        guard !url.isEmpty else { return }
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        Task {
            do {
                try await service.removeDevice(id: id)
                await MainActor.run {
                    pairedDevices.removeAll { $0.id == id }
                }
            } catch {
                await MainActor.run {
                    syncMessage = generateErrorMessage(error)
                }
            }
        }
    }

    private func performSync() {
        let url = desktopServerURL
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        // Snapshot the MainActor-owned store before crossing into the network
        // task. Paths from task_folder_links never enter these collections.
        let localTasks = store.tasks
        let localSpaces = store.spaces
        let localModules = store.spaceModules
        let deviceId: String = {
            let key = "seqra.macos.deviceID"
            if let existing = UserDefaults.standard.string(forKey: key) { return existing }
            let created = UUID().uuidString
            UserDefaults.standard.set(created, forKey: key)
            return created
        }()
        Task {
            guard await syncGate.acquire() else {
                await MainActor.run {
                    syncMessage = "已有同步正在进行，请稍候。"
                }
                return
            }
            await MainActor.run {
                isSyncing = true
                syncMessage = ""
            }
            do {
                // Pull before push only to decide the initial-bootstrap set.
                // Thereafter, push only local mutations/newer workspace records
                // so ordinary syncs do not manufacture server revisions.
                let before = try await service.fetchWorkspaceSnapshot()
                let remoteTaskIDs = Set(before.tasks.compactMap { UUID(uuidString: $0.id) })
                let remoteSpaces = Dictionary(uniqueKeysWithValues: try before.spaces.compactMap { dto in
                    try dto.toProjectRecord().map { ($0.id, $0) }
                })
                let remoteModules = Dictionary(uniqueKeysWithValues: try before.spaceModules.compactMap { dto in
                    try dto.toSpaceModuleRecord().map { ($0.id, $0) }
                })
                let isServerEmpty = before.tasks.isEmpty && before.spaces.isEmpty && before.spaceModules.isEmpty
                let tasksToPush = isServerEmpty
                    ? localTasks
                    : localTasks.filter { $0.syncStatus != .synced || !remoteTaskIDs.contains($0.id) }
                let spacesToPush = localSpaces.filter {
                    isServerEmpty || remoteSpaces[$0.id] == nil || $0.updatedAt > (remoteSpaces[$0.id]?.updatedAt ?? .distantFuture)
                }
                let modulesToPush = localModules.filter {
                    isServerEmpty || remoteModules[$0.id] == nil || $0.updatedAt > (remoteModules[$0.id]?.updatedAt ?? .distantFuture)
                }

                let push = try await service.pushWorkspace(
                    tasks: tasksToPush,
                    spaces: spacesToPush,
                    spaceModules: modulesToPush,
                    deviceId: deviceId,
                    onBatchAccepted: { receipt in try store.applySyncPushResult(receipt) }
                )
                let flushedDailyMutations = try await service.flushPendingDailyFocusMutations()
                let after = try await service.fetchWorkspaceSnapshot()
                // Validate every semantic timestamp before applying any remote records.
                let decodedSpaces = try after.spaces.compactMap { try $0.toProjectRecord() }
                let decodedModules = try after.spaceModules.compactMap { try $0.toSpaceModuleRecord() }
                let decodedTasks = try after.tasks.compactMap { try $0.toPlannerTaskSkippingInvalidID() }
                await MainActor.run {
                    store.mergeRemoteWorkspace(
                        spaces: decodedSpaces,
                        spaceModules: decodedModules
                    )
                    store.mergeRemoteTasks(decodedTasks)
                    store.mergeRemoteDailyFocus(after.dailyFocusPlacements)
                    isSyncing = false
                    syncMessage = push.rejectionSummary ?? store.unresolvedWorkspaceSyncMessage
                        ?? "同步成功：\(after.tasks.count) 项任务、\(after.spaces.count) 个空间；今日重点回放 \(flushedDailyMutations) 项"
                    NotificationCenter.default.post(name: .seqraSyncCompleted, object: nil)
                }
            } catch {
                await MainActor.run {
                    syncMessage = generateErrorMessage(error)
                }
            }
            await syncGate.release()
            await MainActor.run {
                isSyncing = false
            }
        }
    }

    private func generateErrorMessage(_ error: Error) -> String {
        let msg = error.localizedDescription
        if msg.contains("Could not connect") || msg.contains("cannot connect") || msg.contains("connection refused") {
            return "无法连接服务器。请确认已点击「生成配对码」开启服务，且 iPhone 连接同一 Wi-Fi。"
        }
        if msg.contains("timed out") || msg.contains("timeout") {
            return "连接超时。请检查防火墙设置，确保端口 \(AppBrand.desktopSyncPort) 未被阻止。"
        }
        if msg.contains("not configured") {
            return "未配置服务器。请先确认本机已连接 Wi-Fi。"
        }
        return "操作失败: \(msg)"
    }
}

/// Ensures a manual sync has one owner from its initial pull through durable
/// Daily Focus replay. Without this gate, two button presses can replay and
/// remove the same FIFO mutations concurrently.
private actor WorkspaceSyncGate {
    private var isRunning = false

    func acquire() -> Bool {
        guard !isRunning else { return false }
        isRunning = true
        return true
    }

    func release() {
        isRunning = false
    }
}

private extension View {
    func settingsFieldChrome() -> some View {
        padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                SeqraTheme.controlFill,
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .stroke(SeqraTheme.controlStroke, lineWidth: 1)
            )
    }

}

/// 设置页开关：与按钮、输入框共用控制底、描边、圆角和主题强调色。
private struct SeqraSettingsToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(SeqraMotion.selection) {
                configuration.isOn.toggle()
            }
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .fill(configuration.isOn ? SeqraTheme.accent : SeqraTheme.controlFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                            .stroke(
                                configuration.isOn ? SeqraTheme.accentDeep.opacity(0.22) : SeqraTheme.controlStroke,
                                lineWidth: 1
                            )
                    )

                Circle()
                    .fill(SeqraTheme.cardBackground)
                    .overlay(Circle().stroke(SeqraTheme.controlStroke.opacity(0.7), lineWidth: 0.5))
                    .padding(3)
            }
            .frame(width: 40, height: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityValue(configuration.isOn ? "已开启" : "已关闭")
    }
}

/// 设置页数字步进器：消除系统 Stepper 与其余控件在尺寸、边框和图标上的差异。
private struct SettingsStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let accessibilityLabel: String

    var body: some View {
        HStack(spacing: 0) {
            stepButton(symbol: "minus", delta: -1, isEnabled: value > range.lowerBound)

            Text("\(value)")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(SeqraTheme.textPrimary)
                .frame(minWidth: 30)
                .accessibilityHidden(true)

            stepButton(symbol: "plus", delta: 1, isEnabled: value < range.upperBound)
        }
        .frame(height: 30)
        .background(
            SeqraTheme.controlFill,
            in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                .stroke(SeqraTheme.controlStroke, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(value)")
    }

    private func stepButton(symbol: String, delta: Int, isEnabled: Bool) -> some View {
        Button {
            value = min(range.upperBound, max(range.lowerBound, value + delta))
        } label: {
            LucideIcon(symbol: symbol, size: 11)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(SeqraTheme.textSecondary)
        .disabled(!isEnabled)
        .accessibilityLabel((delta < 0 ? "减少" : "增加") + accessibilityLabel)
        .accessibilityValue("\(value)")
    }
}

struct SettingsActionButtonStyle: ButtonStyle {
    var isPrimary = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isPrimary ? .white : SeqraTheme.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                // v3：主操作 = accent 实底（与 PrimaryButtonStyle 一致），不再叠 controlStroke 描边。
                isPrimary ? SeqraTheme.accent : SeqraTheme.controlFill,
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .overlay {
                if !isPrimary {
                    RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                        .stroke(SeqraTheme.controlStroke, lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .offset(y: configuration.isPressed ? 1 : 0)
            .scaleEffect(configuration.isPressed ? 0.995 : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}
