import SwiftUI
import AppKit

struct SummarySettingsView: View {
    @EnvironmentObject private var theme: ThemeManager
    @State private var configuration = SummaryConfiguration.load()
    @State private var key = ""
    @State private var message = ""
    @State private var testing = false
    @State private var operation: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("工作总结模型").font(.system(size: 13, weight: .semibold))
            Menu("选择接口模板") {
                Button("DeepSeek") { configuration = SummaryConfiguration(); key = ""; message = "" }
                Button("OpenAI") { configuration.endpoint = "https://api.openai.com/v1"; configuration.model = ""; key = ""; message = "" }
                Button("自定义 OpenAI 兼容接口") { configuration.endpoint = ""; configuration.model = ""; key = ""; message = "" }
            }
            TextField("API 基础地址", text: $configuration.endpoint)
                .onChange(of: configuration.endpoint) { _ in key = ""; message = "" }
            TextField("模型名称（以服务商控制台为准）", text: $configuration.model)
            SecureField("API 密钥（留空保留此地址已存密钥）", text: $key)
            Text("支持 DeepSeek 及 OpenAI Chat Completions 兼容接口。其他服务商可填写其兼容地址和模型。原生 Anthropic / Gemini 协议暂不支持。")
                .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
            Text("密钥存于本机钥匙串，不进入同步或备份。仅点击生成时发送所选周期的任务标题、相关备注、子任务和变化记录。生成与测试连接会产生服务商对应的 API 费用。")
                .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
            HStack {
                Button("保存设置") { save() }.disabled(testing)
                Button(testing ? "测试中…" : "测试连接") { test() }.disabled(testing)
                Button("删除此接口密钥") {
                    do { try SummaryKeychain.remove(account: configuration.keyAccount); key = ""; message = "密钥已删除。" }
                    catch { message = error.localizedDescription }
                }.disabled(testing)
            }
            Text("测试连接仅发送一句测试文字，可能产生少量 API 费用。")
                .font(.system(size: 11)).foregroundStyle(SeqraTheme.textTertiary)
            if !message.isEmpty { Text(message).font(.system(size: 12)).textSelection(.enabled) }
        }
        .environment(\.colorScheme, theme.glassPalette.isDark ? .dark : .light)
        .textFieldStyle(.roundedBorder)
        .disabled(testing)
        .foregroundStyle(SeqraTheme.textPrimary)
        .padding(16)
        .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: 10))
        .onDisappear { operation?.cancel() }
    }
    @discardableResult
    private func save() -> Bool {
        do {
            _ = try configuration.baseURL()
            configuration.model = configuration.model.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !configuration.model.isEmpty else { throw SummaryError.message("请填写模型名称。") }
            if !key.isEmpty { try SummaryKeychain.save(key.trimmingCharacters(in: .whitespacesAndNewlines), account: configuration.keyAccount) }
            guard try SummaryKeychain.read(account: configuration.keyAccount) != nil else { throw SummaryError.message("请填写此接口的 API 密钥。") }
            try configuration.save(); key = ""; message = "设置已保存，密钥已存入钥匙串。"; return true
        } catch { message = error.localizedDescription; return false }
    }
    private func test() {
        guard save() else { return }
        testing = true
        let config = configuration
        operation = Task { @MainActor in
            defer { testing = false }
            do {
                let api = SummaryAPI(configuration: config, key: try SummaryKeychain.read(account: config.keyAccount) ?? "")
                _ = try await api.completion(messages: [["role": "user", "content": "仅回复 OK"]])
                try Task.checkCancellation()
                message = "连接成功，模型已返回内容。"
            } catch is CancellationError { }
            catch { message = error.localizedDescription }
        }
    }
}

struct SavedSummary: Codable {
    var text: String
    var facts: [SummaryFact]
    var summary: WorkSummary?
}


struct SummaryHistoryEntry: Codable, Identifiable {
    var id = UUID()
    var period: String
    var start: Date
    var end: Date
    var createdAt = Date()
    var updatedAt = Date()
    var source: String
    var concise: Bool
    var saved: SavedSummary
    var kind: String { end.timeIntervalSince(start) < 9 * 86400 ? "周" : end.timeIntervalSince(start) < 35 * 86400 ? "月" : "季度" }
}

/// Each generation is a version; edits only replace the selected version.
@MainActor
final class SummaryHistory: ObservableObject {
    static let shared = SummaryHistory()
    @Published private(set) var entries: [SummaryHistoryEntry] = []
    private let defaults: UserDefaults
    private let key = "seqra.summary.history.v1"
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode([SummaryHistoryEntry].self, from: data) { entries = saved }
        let prefix = "seqra.summary.draft."
        for (name, value) in defaults.dictionaryRepresentation() where name.hasPrefix(prefix) {
            guard !defaults.bool(forKey: "migrated." + name), let data = value as? Data,
                  var saved = try? JSONDecoder().decode(SavedSummary.self, from: data),
                  !saved.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let dates = name.dropFirst(prefix.count).split(separator: ".").compactMap { Double($0) }
            guard dates.count == 2 else { continue }
            let first = saved.text.components(separatedBy: "\n").first ?? ""
            let hasTitle = first.hasPrefix("本") && (first.contains("工作汇报") || first.contains("工作总结"))
            let start = Date(timeIntervalSince1970: dates[0]), end = Date(timeIntervalSince1970: dates[1])
            let title = hasTitle ? first : "工作总结（\(start.formatted(date: .numeric, time: .omitted))）"
            if hasTitle { saved.text = String(saved.text.dropFirst(first.count)).trimmingCharacters(in: .newlines) }
            entries.append(SummaryHistoryEntry(period: title, start: start, end: end, source: "已迁移", concise: false, saved: saved))
            if flush() { defaults.set(true, forKey: "migrated." + name) }
        }
    }
    @discardableResult private func flush() -> Bool {
        guard let data = try? JSONEncoder().encode(entries) else { return false }
        defaults.set(data, forKey: key); return true
    }
    func versions(start: Date, end: Date) -> [SummaryHistoryEntry] {
        entries.filter { Int($0.start.timeIntervalSince1970) == Int(start.timeIntervalSince1970) && Int($0.end.timeIntervalSince1970) == Int(end.timeIntervalSince1970) }
            .sorted { $0.createdAt > $1.createdAt }
    }
    func add(_ entry: SummaryHistoryEntry) { entries.append(entry); flush() }
    func edit(_ id: UUID, text: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }), entries[index].saved.text != text else { return }
        entries[index].saved.text = text; entries[index].updatedAt = Date(); flush()
    }
}

struct WorkSummaryPanel: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var theme: ThemeManager
    let period: String
    let start: Date
    let end: Date
    var requestedHistoryID: UUID? = nil
    var onOpenHistory: ((SummaryHistoryEntry) -> Void)? = nil
    var historySelectionConsumed: (() -> Void)? = nil
    @StateObject private var history: SummaryHistory
    init(period: String, start: Date, end: Date, requestedHistoryID: UUID? = nil,
         onOpenHistory: ((SummaryHistoryEntry) -> Void)? = nil, historySelectionConsumed: (() -> Void)? = nil, history: SummaryHistory? = nil) {
        self.period = period; self.start = start; self.end = end
        self.requestedHistoryID = requestedHistoryID; self.onOpenHistory = onOpenHistory
        self.historySelectionConsumed = historySelectionConsumed
        _history = StateObject(wrappedValue: history ?? SummaryHistory.shared)
    }
    @State private var text = ""
    @State private var selectedID: UUID?
    @State private var concise = false
    @State private var loading = false
    @State private var error = ""
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var operation: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("", selection: $concise) { Text("精简").tag(true); Text("标准").tag(false) }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 108)
                Spacer(minLength: 0)
                Button("历史总结") { showHistory = true }.disabled(loading)
                Button("复制") { copySummary(period: period, text: text) }.disabled(text.isEmpty)
                Button("模型设置") { showSettings = true }
            }.buttonStyle(SecondaryButtonStyle())
            Text(period).font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
            if loading { HStack { ProgressView().controlSize(.small); Text("正在整理工作总结…").font(.system(size: 12)) } }
            if !error.isEmpty { Text(error).foregroundStyle(SeqraTheme.danger).font(.system(size: 12)) }
            VStack(alignment: .leading, spacing: 20) {
                Text(period).font(.system(size: 18, weight: .semibold))
                if selectedID != nil {
                SummaryTextSurface(text: $text, editable: !loading, color: NSColor(SeqraTheme.textPrimary))
                    .id(selectedID)
                    .padding(12).frame(maxWidth: .infinity)

                    .onChange(of: text) { value in if let selectedID { history.edit(selectedID, text: value) } }
                } else {
                    Text(loading ? "正在整理本周期的任务、子任务与变化记录…" : "还没有这段时间的总结。生成本地摘要，或使用已配置的模型整理工作总结。")
                        .font(.system(size: 13)).foregroundStyle(SeqraTheme.textSecondary)
                }
            }.padding(28).frame(maxWidth: .infinity, minHeight: 330, alignment: .topLeading).glassSurface()
            HStack {
                Spacer()
                Button("生成本地摘要") { localSummary() }.buttonStyle(SecondaryButtonStyle()).disabled(loading)
                if loading { Button("取消生成") { operation?.cancel() }.buttonStyle(SecondaryButtonStyle()) }
                else { Button(selectedID == nil ? "生成智能总结" : "重新生成智能总结") { generate() }.buttonStyle(PrimaryButtonStyle()) }
            }.padding(.top, 20)
        }
        .environment(\.colorScheme, theme.glassPalette.isDark ? .dark : .light)
        .onAppear { restore() }
        .onChange(of: requestedHistoryID) { value in if value != nil { restore() } }
        .onDisappear { operation?.cancel() }
        .sheet(isPresented: $showSettings) {
            VStack { SummarySettingsView(); Button("关闭") { showSettings = false } }.padding(20).frame(width: 560)
        }
        .sheet(isPresented: $showHistory) {
            SummaryHistoryView(history: history) { entry in
                showHistory = false
                if history.versions(start: start, end: end).contains(where: { $0.id == entry.id }) { load(entry) }
                else { onOpenHistory?(entry) }
            }
        }
    }
    private func snapshot() throws -> [SummaryFact] {
        SummaryFacts.build(tasks: store.tasks, spaces: store.spaces, activities: try store.summaryActivities(), start: start, end: end)
    }
    private func localSummary() {
        do {
            let facts = try snapshot()
            let result = localReport()
            append(text: result, facts: facts, summary: nil, source: "本地")
        } catch { self.error = error.localizedDescription }
    }
    private func localReport() -> String {
        func inPeriod(_ date: Date) -> Bool { date >= start && date < end }
        let tasks = store.tasks.filter { !$0.isDeleted && $0.parentTaskID == nil && $0.start < end && $0.end >= start }
        var done: [String] = [], ongoing: [String] = []
        for task in tasks.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let steps = store.steps(for: task)
            let finished = steps.filter { $0.status == .done && inPeriod($0.completedAt ?? $0.updatedAt) }.map(\.title)
            let active = steps.filter { $0.status != .done && $0.status != .todo && inPeriod($0.updatedAt) }.map(\.title)
            if task.status == .done && inPeriod(task.completedAt ?? task.updatedAt) {
                done.append("• \(task.title)" + (finished.isEmpty ? "" : "：完成" + finished.joined(separator: "、")))
            } else if task.status != .done && (!finished.isEmpty || !active.isEmpty || (task.status != .todo && inPeriod(task.updatedAt))) {
                var details: [String] = []
                if !finished.isEmpty { details.append("完成" + finished.joined(separator: "、")) }
                if !active.isEmpty { details.append("推进" + active.joined(separator: "、")) }
                ongoing.append("• \(task.title)：" + (details.isEmpty ? task.status.rawValue : details.joined(separator: "；")))
            }
        }
        var sections: [String] = []
        if !done.isEmpty { sections.append("已完成\n" + done.joined(separator: "\n\n")) }
        if !ongoing.isEmpty { sections.append("持续推进\n" + ongoing.joined(separator: "\n\n")) }
        return sections.isEmpty ? "本期暂无已记录的工作进展。" : sections.joined(separator: "\n\n")
    }
    private func generate() {
        do {
            let config = SummaryConfiguration.load()
            let key = try SummaryKeychain.read(account: config.keyAccount) ?? ""
            guard !key.isEmpty else { error = ""; showSettings = true; return }
            let evidence = try snapshot()
            guard !evidence.isEmpty else { throw SummaryError.message("本期没有可供整理的任务记录。") }
            loading = true; error = ""
            let short = concise
            operation = Task { @MainActor in
                defer { loading = false }
                do {
                    let result = try await SummaryAPI(configuration: config, key: key).generate(facts: evidence, period: period, concise: short)
                    try Task.checkCancellation()
                    append(text: result.plainText, facts: evidence, summary: result, source: "智能")
                } catch is CancellationError { }
                catch { self.error = Task.isCancelled ? "生成已取消，原有总结已保留。" : error.localizedDescription }
            }
        } catch { self.error = error.localizedDescription }
    }
    private func append(text: String, facts: [SummaryFact], summary: WorkSummary?, source: String) {
        let entry = SummaryHistoryEntry(period: period, start: start, end: end, source: source, concise: concise,
            saved: SavedSummary(text: text, facts: facts, summary: summary))
        history.add(entry); load(entry); error = ""
    }
    private func load(_ entry: SummaryHistoryEntry) {
        selectedID = entry.id; text = entry.saved.text
    }
    private func restore() {
        let versions = history.versions(start: start, end: end)
        if let entry = versions.first(where: { $0.id == requestedHistoryID }) ?? versions.first { load(entry) }
        if requestedHistoryID != nil { historySelectionConsumed?() }
    }
}

private func copySummary(period: String, text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(period + "\n\n" + text, forType: .string)
}

struct SummaryHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var history: SummaryHistory
    let open: (SummaryHistoryEntry) -> Void
    @State private var query = ""
    @State private var kind = "全部"
    var filtered: [SummaryHistoryEntry] {
        history.entries.filter { (kind == "全部" || $0.kind == kind) && (query.isEmpty || ($0.period + $0.start.formatted(.iso8601.year().month().day()) + $0.saved.text).localizedCaseInsensitiveContains(query)) }
            .sorted { $0.createdAt > $1.createdAt }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("历史总结").font(.headline); Spacer(); Button("关闭") { dismiss() } }
            HStack {
                Picker("周期", selection: $kind) { ForEach(["全部", "周", "月", "季度"], id: \.self) { Text($0) } }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 220)
                TextField("搜索日期或总结内容", text: $query).textFieldStyle(.roundedBorder)
            }
            if filtered.isEmpty { Text("暂无历史总结").foregroundStyle(SeqraTheme.textSecondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
            else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(filtered) { entry in
                            Button { open(entry) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(entry.period).font(.system(size: 13, weight: .semibold))
                                        Spacer(); Text(entry.source).font(.system(size: 11))
                                    }
                                    Text(entry.saved.text).font(.system(size: 12)).lineLimit(2).multilineTextAlignment(.leading)
                                    Text((entry.source == "已迁移" ? "导入于 " : "生成于 ") + entry.createdAt.formatted(date: .numeric, time: .shortened))
                                        .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
                                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }.padding(24).frame(width: 640, height: 520)
            .foregroundStyle(SeqraTheme.textPrimary).background(SeqraTheme.panelBackground)
    }
}

private final class SummaryNativeTextView: NSTextView {
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }
}

private struct SummaryTextSurface: NSViewRepresentable {
    @Binding var text: String
    var editable: Bool
    var color: NSColor
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> SummaryNativeTextView {
        let view = SummaryNativeTextView(frame: .zero)
        view.isRichText = false; view.drawsBackground = false; view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0; view.textContainer?.widthTracksTextView = true
        view.isHorizontallyResizable = false; view.isVerticallyResizable = true
        view.allowsUndo = true; view.font = .systemFont(ofSize: 13); view.delegate = context.coordinator
        view.setAccessibilityLabel("工作总结正文")
        return view
    }
    func updateNSView(_ view: SummaryNativeTextView, context: Context) {
        context.coordinator.parent = self
        if view.string != text { view.string = text; view.undoManager?.removeAllActions() }
        view.textColor = color; view.insertionPointColor = color; view.isEditable = editable
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SummaryNativeTextView, context: Context) -> CGSize? {
        let width = max(1, proposal.width ?? 500)
        let storage = NSTextStorage(string: text.isEmpty ? " " : text, attributes: [.font: NSFont.systemFont(ofSize: 13)])
        let layout = NSLayoutManager(), container = NSTextContainer(size: NSSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0; layout.addTextContainer(container); storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let extra = text.hasSuffix("\n") ? layout.defaultLineHeight(for: .systemFont(ofSize: 13)) : 0
        return CGSize(width: width, height: max(32, ceil(layout.usedRect(for: container).height + extra)))
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SummaryTextSurface
        init(_ parent: SummaryTextSurface) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
    }
}
