import SwiftUI
import AppKit
import CoreWLAN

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
    @State private var syncServerStatus = ""
    @State private var syncServerStatusColor: Color = SeqraTheme.secondaryText
    @State private var isCheckingSyncServer = false
    @State private var pairingCode = ""
    @State private var pairingExpiresAt = ""
    @State private var qrPayload = ""
    @State private var qrImage: NSImage?
    @State private var showQRPopover = false
    @State private var pairedDevices: [ServerDeviceDTO] = []
    @State private var syncMessage = ""
    @State private var isSyncing = false
    @State private var localLanAddress: LocalLanAddress?
    @State private var detectedWiFiSSID: String?
    @State private var isDetectingNetwork = false
    @State private var isServerRunning = false
    @State private var isStartingServer = false
    @State private var isStoppingServer = false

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

                settingsSection("手机同步", systemImage: "iphone.gen2") {
                    settingRow(
                        title: "本机网络",
                        detail: networkDetail,
                        systemImage: "wifi"
                    ) {
                        if isDetectingNetwork {
                            ProgressView().scaleEffect(0.6)
                        } else {
                            HStack(spacing: 6) {
                                Image(systemName: localLanAddress == nil ? "wifi.slash" : "wifi")
                                    .font(.caption)
                                    .foregroundStyle(localLanAddress == nil ? .red : .green)
                                Text(localLanAddress?.address ?? "未检测到")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(PlannerGlass.text)
                            }
                        }
                    }

                    settingRow(
                        title: "服务器连接",
                        detail: syncServerDetail,
                        systemImage: "network"
                    ) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(serverStatusDotColor)
                                .frame(width: 6, height: 6)
                            if isStartingServer || isCheckingSyncServer {
                                ProgressView().scaleEffect(0.6)
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            startServer()
                        } label: {
                            Label("启动服务", systemImage: "play.fill")
                        }
                        .buttonStyle(SettingsActionButtonStyle())
                        .disabled(isServerRunning || isStartingServer || isStoppingServer)
                        .fixedSize()

                        Button {
                            stopServer()
                        } label: {
                            Label("停止服务", systemImage: "stop.fill")
                        }
                        .buttonStyle(SettingsActionButtonStyle())
                        .disabled(isStartingServer || isStoppingServer)
                        .fixedSize()

                        Button {
                            refreshServer()
                        } label: {
                            Label("刷新服务", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        .disabled(isStartingServer || isStoppingServer || localLanAddress == nil)
                        .fixedSize()

                        if isStoppingServer {
                            ProgressView().scaleEffect(0.7)
                        }
                    }
                    .padding(.horizontal, 12)

                    settingRow(
                        title: "配对码",
                        detail: pairingDetail,
                        systemImage: "qrcode"
                    ) {
                        Button {
                            ensureServerThenPair()
                        } label: {
                            Label("生成配对码", systemImage: "qrcode")
                                .font(.caption)
                        }
                        .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        .disabled(isStartingServer || localLanAddress == nil)
                        .fixedSize()
                    }

                    if !pairedDevices.isEmpty {
                        settingRow(
                            title: "已配对设备",
                            detail: "共 \(pairedDevices.count) 台设备",
                            systemImage: "list.bullet.rectangle"
                        ) {
                            Menu {
                                ForEach(pairedDevices, id: \.id) { device in
                                    Button(role: .destructive) {
                                        removeDevice(device.id)
                                    } label: {
                                        Label("移除 \(device.device_name)", systemImage: "xmark.circle")
                                    }
                                }
                            } label: {
                                Label("管理", systemImage: "ellipsis.circle")
                                    .font(.caption)
                            }
                            .buttonStyle(SettingsActionButtonStyle())
                            .fixedSize()
                        }

                        ForEach(pairedDevices, id: \.id) { device in
                            HStack(spacing: 6) {
                                Image(systemName: device.platform == "ios" ? "iphone" : "desktopcomputer")
                                    .font(.caption)
                                    .foregroundStyle(PlannerGlass.accent)
                                Text(device.device_name)
                                    .font(.caption)
                                    .foregroundStyle(PlannerGlass.text)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                        }
                    }

                    Divider().opacity(0.42).padding(.vertical, 4)

                    HStack(spacing: 10) {
                        Button {
                            ensureServerThenSync()
                        } label: {
                            Label("立即同步", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        .disabled(isSyncing || isStartingServer || localLanAddress == nil)
                        .fixedSize()

                        if isSyncing || isStartingServer {
                            ProgressView().scaleEffect(0.7)
                        }

                        if !syncMessage.isEmpty {
                            Text(syncMessage)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(syncMessage.contains("失败") || syncMessage.contains("无法") ? .red : SeqraTheme.secondaryText)
                                .lineLimit(2)
                        }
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
            detectNetwork()
        }
        .onAppear {
            AppSettings.applyAppearanceMode(SeqraAppearanceMode(rawValue: appearanceMode) ?? .system)
            launchAtLogin = AppSettings.launchAtLoginToggleValue
            launchAtLoginMessage = AppSettings.launchAtLoginStatusText
        }
        .onChange(of: appearanceMode) { _, newValue in
            AppSettings.applyAppearanceMode(SeqraAppearanceMode(rawValue: newValue) ?? .system)
        }
        .overlay {
            if showQRPopover {
                qrPopover
            }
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

    // MARK: - Sync computed

    private var networkDetail: String {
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
            return "配对码: \(pairingCode)，有效期至 \(pairingExpiresAt)。"
        }
        return "点击生成后，用 iPhone 扫码完成配对。"
    }

    private var serverStatusDotColor: Color {
        if isServerRunning { return .green }
        if isCheckingSyncServer || isStartingServer { return .orange }
        return .secondary
    }

    private var resolvedServerURL: String {
        guard let localLanAddress else { return "" }
        return "http://\(localLanAddress.address):3100"
    }

    // MARK: - QR Popover

    @ViewBuilder
    private var qrPopover: some View {
        if let qrImage {
            ZStack {
                Color.black.opacity(0.35)
                    .onTapGesture { showQRPopover = false }

                VStack(spacing: 16) {
                    Text("扫描二维码配对")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(PlannerGlass.text)

                    Image(nsImage: qrImage)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 200, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    Text(pairingCode)
                        .font(.title2.monospaced().weight(.bold))
                        .foregroundStyle(PlannerGlass.accent)

                    Text("有效期至 \(pairingExpiresAt)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SeqraTheme.secondaryText)

                    Text("用 iPhone 扫描此二维码即可完成配对。")
                        .font(.caption)
                        .foregroundStyle(SeqraTheme.secondaryText)

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(qrPayload, forType: .string)
                    } label: {
                        Label("复制二维码内容", systemImage: "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                }
                .padding(28)
                .background(SeqraTheme.panelBackground, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(SeqraTheme.controlStroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
                .frame(maxWidth: 320)
            }
        }
    }

    // MARK: - Shared components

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

    private func startServer() {
        guard !isServerRunning, !isStartingServer else { return }
        isStartingServer = true
        syncServerStatus = "正在启动同步服务…"
        syncServerStatusColor = .orange

        let serverDir = Self.syncServerDirectoryPath()
        let nodePath = Self.nodeExecutablePath()

        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: nodePath)
            task.arguments = ["src/index.js"]
            task.currentDirectoryURL = URL(fileURLWithPath: serverDir)
            task.environment = [
                "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:\(NSHomeDirectory())/.local/bin",
                "HOME": NSHomeDirectory(),
                "PORT": "3100",
            ]
            let pipe = Pipe()
            task.standardOutput = pipe
            task.standardError = pipe
            do {
                try task.run()
                Thread.sleep(forTimeInterval: 1.5)
                DispatchQueue.main.async {
                    self.isStartingServer = false
                    if task.isRunning {
                        self.isServerRunning = true
                        self.syncServerStatus = "服务已启动：\(self.resolvedServerURL)"
                        self.syncServerStatusColor = .green
                        self.syncMessage = "同步服务已运行：\(self.resolvedServerURL)/health"
                    } else {
                        task.waitUntilExit()
                        let data = pipe.fileHandleForReading.readDataToEndOfFile()
                        let output = String(data: data, encoding: .utf8) ?? ""
                        let short = output.components(separatedBy: "\n").prefix(5).joined(separator: " ")
                        self.syncServerStatus = "启动失败: \(short)"
                        self.syncServerStatusColor = .red
                        self.syncMessage = "服务启动失败。请确认 server/ 目录已执行 npm install。"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.isStartingServer = false
                    self.syncServerStatus = "启动失败: \(error.localizedDescription)"
                    self.syncServerStatusColor = .red
                    self.syncMessage = "同步服务启动失败。请确认 App 内置服务资源完整，或开发目录 server/ 已安装依赖。"
                }
            }
        }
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

        DispatchQueue.global(qos: .userInitiated).async {
            let pids = Self.listeningPIDs(onPort: 3100)
            for pid in pids {
                _ = Self.runProcess(executable: "/bin/kill", arguments: [pid])
            }

            Thread.sleep(forTimeInterval: 0.4)
            let remaining = Self.listeningPIDs(onPort: 3100)

            DispatchQueue.main.async {
                self.isStoppingServer = false
                self.isServerRunning = false
                if remaining.isEmpty {
                    self.syncServerStatus = pids.isEmpty ? "同步服务未运行。" : "同步服务已停止。"
                    self.syncServerStatusColor = SeqraTheme.secondaryText
                    self.syncMessage = pids.isEmpty ? "端口 3100 当前没有监听服务。" : "已清理端口 3100 的同步服务。"
                } else {
                    self.syncServerStatus = "停止失败：端口 3100 仍被占用。"
                    self.syncServerStatusColor = .red
                    self.syncMessage = "端口 3100 仍被进程 \(remaining.joined(separator: ", ")) 占用。"
                }
                if restartAfterStop && remaining.isEmpty {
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
        let url = resolvedServerURL
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        return url
    }

    private func ensureServerThenPair() {
        _ = ensureServerURL()
        if !isServerRunning {
            startServer()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.checkServerAndPair()
            }
        } else {
            checkServerAndPair()
        }
    }

    private func checkServerAndPair() {
        let url = resolvedServerURL
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        isCheckingSyncServer = true
        Task {
            let result = await service.checkHealth()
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
        let url = resolvedServerURL
        guard !url.isEmpty else { return }
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        Task {
            do {
                let result = try await service.generatePairing(serverURL: url)
                let img = Self.generateQRImage(from: result.qrPayload)
                await MainActor.run {
                    pairingCode = result.pairingCode
                    pairingExpiresAt = result.expiresAt
                    qrPayload = result.qrPayload
                    qrImage = img
                    showQRPopover = true
                    syncMessage = ""
                }
            } catch {
                await MainActor.run {
                    syncMessage = generateErrorMessage(error)
                }
            }
        }
    }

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
        let url = resolvedServerURL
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
        isSyncing = true
        syncMessage = ""
        let url = resolvedServerURL
        let service = ServerConnectionService()
        try? service.setServerBaseURL(url)
        Task {
            do {
                let remoteTasks = try await service.fetchTasks()
                await MainActor.run {
                    isSyncing = false
                    syncMessage = "同步成功：拉取 \(remoteTasks.count) 项任务"
                    NotificationCenter.default.post(name: .seqraSyncCompleted, object: nil)
                }
            } catch {
                await MainActor.run {
                    isSyncing = false
                    syncMessage = generateErrorMessage(error)
                }
            }
        }
    }

    private func generateErrorMessage(_ error: Error) -> String {
        let msg = error.localizedDescription
        if msg.contains("Could not connect") || msg.contains("cannot connect") || msg.contains("connection refused") {
            return "无法连接服务器。请确认已点击「生成配对码」开启服务，且 iPhone 连接同一 Wi-Fi。"
        }
        if msg.contains("timed out") || msg.contains("timeout") {
            return "连接超时。请检查防火墙设置，确保端口 3100 未被阻止。"
        }
        if msg.contains("not configured") {
            return "未配置服务器。请先确认本机已连接 Wi-Fi。"
        }
        return "操作失败: \(msg)"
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
