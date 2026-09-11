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
            Text("密钥存于本机钥匙串，不进入同步或备份。仅点击生成时发送所选周期的任务标题、相关备注、子任务和变化记录；可在生成前预览。")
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
        .environment(\.colorScheme, theme.palette.isDark ? .dark : .light)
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

struct WorkSummaryPanel: View {
    @EnvironmentObject private var store: PlannerStore
    @EnvironmentObject private var theme: ThemeManager
    let period: String
    let start: Date
    let end: Date
    @State private var text = ""
    @State private var facts: [SummaryFact] = []
    @State private var summary: WorkSummary?
    @State private var concise = true
    @State private var loading = false
    @State private var error = ""
    @State private var preview = false
    @State private var showSettings = false
    @State private var operation: Task<Void, Never>?
    private var cacheKey: String { "seqra.summary.draft.\(Int(start.timeIntervalSince1970)).\(Int(end.timeIntervalSince1970))" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("工作总结").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("模型设置") { showSettings = true }
                if !text.isEmpty {
                    Button("复制") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
                }
            }
            HStack {
                Picker("篇幅", selection: $concise) { Text("精简").tag(true); Text("标准").tag(false) }.pickerStyle(.segmented).frame(width: 150)
                Spacer()
                Button("本机事实摘要") { localSummary() }.disabled(loading)
                if loading { Button("取消生成") { operation?.cancel() } }
                else { Button("生成智能总结") { generate() }.buttonStyle(PrimaryButtonStyle()) }
            }
            Text(period).font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
            if loading { HStack { ProgressView().controlSize(.small); Text("正在归纳工作记录，内容较多时会分批处理…").font(.system(size: 12)) } }
            if !error.isEmpty { Text(error).foregroundStyle(SeqraTheme.danger).font(.system(size: 12)) }
            if !text.isEmpty {
                TextEditor(text: $text).font(.system(size: 13)).scrollContentBackground(.hidden)
                    .padding(8).frame(minHeight: 220).background(SeqraTheme.cardBackground)
                    .environment(\.colorScheme, theme.palette.isDark ? .dark : .light)
                    .disabled(loading)
                    .onChange(of: text) { _ in persist() }
                Text("可直接编辑；修改自动保存在本机。来源用于核对生成时的依据，不代表自动核实了每项结论。")
                    .font(.system(size: 11)).foregroundStyle(SeqraTheme.textTertiary)
            }
            DisclosureGroup("查看来源与待发送内容", isExpanded: $preview) {
                VStack(alignment: .leading, spacing: 10) {
                    Button("刷新当前周期事实") { refreshFacts() }.disabled(loading)
                    if let summary {
                        ForEach(Array(summary.items.enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.text).font(.system(size: 12))
                                Text("来源：" + item.sourceIDs.compactMap { id in facts.first { $0.id == id }?.title }.joined(separator: "、"))
                                    .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
                            }
                        }
                    }
                    ForEach(facts) { fact in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(fact.project + " · " + fact.title).font(.system(size: 12, weight: .semibold))
                            Text("当前状态：" + fact.status)
                            if !fact.note.isEmpty { Text("当前备注：" + fact.note) }
                            ForEach(Array((fact.steps + fact.events).enumerated()), id: \.offset) { _, line in Text(line) }
                        }.font(.system(size: 11)).textSelection(.enabled)
                    }
                }.padding(.top, 8)
            }
            Text("智能总结使用设置中的 API 并产生相应费用。本机事实摘要不会联网；早期任务缺少变更记录时，会保留时间不确定性。")
                .font(.system(size: 11)).foregroundStyle(SeqraTheme.textSecondary)
        }
        .onAppear { restore() }
        .onDisappear { operation?.cancel(); persist() }
        .sheet(isPresented: $showSettings) {
            VStack { SummarySettingsView(); Button("关闭") { showSettings = false } }.padding(20).frame(width: 560)
        }
    }
    private func snapshot() throws -> [SummaryFact] {
        SummaryFacts.build(tasks: store.tasks, spaces: store.spaces, activities: try store.summaryActivities(), start: start, end: end)
    }
    private func refreshFacts() {
        do { facts = try snapshot(); summary = nil; error = "" }
        catch { self.error = error.localizedDescription }
    }
    private func localSummary() {
        do {
            facts = try snapshot(); summary = nil
            text = period + "\n\n" + (facts.isEmpty ? "本期没有任务记录。" : facts.map { fact in
                "• \(fact.project)｜\(fact.title)\n" + fact.events.joined(separator: "\n")
            }.joined(separator: "\n\n"))
            error = ""; persist()
        } catch { self.error = error.localizedDescription }
    }
    private func generate() {
        do {
            let config = SummaryConfiguration.load()
            let key = try SummaryKeychain.read(account: config.keyAccount) ?? ""
            guard !key.isEmpty else { showSettings = true; throw SummaryError.message("请先配置模型和 API 密钥。") }
            let evidence = try snapshot()
            guard !evidence.isEmpty else { throw SummaryError.message("本期没有可供整理的任务记录。") }
            loading = true; error = ""
            let short = concise
            operation = Task { @MainActor in
                defer { loading = false }
                do {
                    let result = try await SummaryAPI(configuration: config, key: key).generate(facts: evidence, period: period, concise: short)
                    try Task.checkCancellation()
                    facts = evidence; summary = result; text = period + "\n\n" + result.plainText; persist()
                } catch is CancellationError { }
                catch { self.error = Task.isCancelled ? "生成已取消，原有总结已保留。" : error.localizedDescription }
            }
        } catch { self.error = error.localizedDescription }
    }
    private func persist() {
        guard let data = try? JSONEncoder().encode(SavedSummary(text: text, facts: facts, summary: summary)) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
    }
    private func restore() {
        if let data = UserDefaults.standard.data(forKey: cacheKey), let saved = try? JSONDecoder().decode(SavedSummary.self, from: data) {
            text = saved.text; facts = saved.facts; summary = saved.summary
        } else { refreshFacts() }
    }
}
