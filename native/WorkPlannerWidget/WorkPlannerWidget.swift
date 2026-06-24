import SwiftUI
import WidgetKit

struct PlannerWidgetPayload: Decodable {
    let schemaVersion: Int
    let updatedAt: String
    let displaySize: String
    let title: String
    let subtitle: String
    let notes: [PlannerNote]
}

struct PlannerNote: Decodable, Identifiable {
    let id: String
    let title: String
    let module: String
    let status: String
    let note: String
    let noteColor: String
    let start: String
    let end: String
    let dateLabel: String
    let openUrl: String
}

struct PlannerEntry: TimelineEntry {
    let date: Date
    let payload: PlannerWidgetPayload
}

struct PlannerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlannerEntry {
        PlannerEntry(date: Date(), payload: PlannerWidgetPayload.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlannerEntry) -> Void) {
        completion(PlannerEntry(date: Date(), payload: PlannerWidgetPayload.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlannerEntry>) -> Void) {
        let entry = PlannerEntry(date: Date(), payload: PlannerWidgetPayload.load())
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct WorkPlannerWidgetEntryView: View {
    var entry: PlannerProvider.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 7 : 10) {
            header
            if entry.payload.notes.isEmpty {
                emptyState
            } else {
                notesList
            }
        }
        .containerBackground(Color(red: 0.96, green: 0.96, blue: 0.94), for: .widget)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.payload.title)
                    .font(family == .systemSmall ? .subheadline : .headline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                Text(entry.payload.subtitle)
                    .font(family == .systemSmall ? .caption2 : .caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var notesList: some View {
        Group {
            if family == .systemSmall {
                VStack(spacing: 6) {
                    ForEach(entry.payload.notes.prefix(maxVisibleNotes)) { note in
                        noteLink(note)
                    }
                }
            } else {
                LazyVGrid(columns: noteColumns, spacing: family == .systemMedium ? 6 : 8) {
                    ForEach(entry.payload.notes.prefix(maxVisibleNotes)) { note in
                        noteLink(note)
                    }
                }
            }
        }
    }

    private func noteLink(_ note: PlannerNote) -> some View {
        Link(destination: URL(string: note.openUrl) ?? URL(string: "workplanner://")!) {
            HStack(spacing: family == .systemLarge ? 9 : 7) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(noteColor(note.noteColor))
                    .frame(width: family == .systemLarge ? 6 : 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title)
                        .font(noteTitleFont)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(note.dateLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: cardMinHeight)
            .padding(.vertical, family == .systemLarge ? 7 : 5)
            .padding(.horizontal, family == .systemLarge ? 10 : 7)
            .background(noteColor(note.noteColor).opacity(0.34))
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("本周暂无便签")
                .font(.caption)
                .fontWeight(.semibold)
            Text("在序格里添加任务后会显示在这里。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 6)
    }

    private var maxVisibleNotes: Int {
        switch family {
        case .systemSmall:
            return 1
        case .systemMedium:
            return 4
        case .systemLarge, .systemExtraLarge:
            return 8
        default:
            return 3
        }
    }

    private var cardMinHeight: CGFloat {
        switch family {
        case .systemSmall:
            return 40
        case .systemMedium:
            return 38
        default:
            return 46
        }
    }

    private var noteColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: family == .systemMedium ? 6 : 8),
            GridItem(.flexible(), spacing: family == .systemMedium ? 6 : 8)
        ]
    }

    private var noteTitleFont: Font {
        family == .systemLarge ? .subheadline : .caption
    }

    private func noteColor(_ key: String) -> Color {
        switch key {
        case "sage":
            return Color(red: 0.79, green: 0.86, blue: 0.79)
        case "sky":
            return Color(red: 0.78, green: 0.87, blue: 0.93)
        case "lavender":
            return Color(red: 0.85, green: 0.81, blue: 0.91)
        case "peach":
            return Color(red: 0.92, green: 0.82, blue: 0.76)
        case "wheat":
            return Color(red: 0.89, green: 0.84, blue: 0.67)
        default:
            return Color(red: 0.89, green: 0.88, blue: 0.84)
        }
    }
}

@main
struct WorkPlannerWidget: Widget {
    let kind = "XiaomaPlannerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PlannerProvider()) { entry in
            WorkPlannerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("序格")
        .description("在桌面查看本周任务便签。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

extension PlannerWidgetPayload {
    static var sample: PlannerWidgetPayload {
        PlannerWidgetPayload(
            schemaVersion: 1,
            updatedAt: ISO8601DateFormatter().string(from: Date()),
            displaySize: "medium",
            title: "本周便签",
            subtitle: "26-6-15 - 26-6-21",
            notes: [
                PlannerNote(
                    id: "sample-1",
                    title: "短视频素材排期",
                    module: "内容生产",
                    status: "推进中",
                    note: "优先确认脚本和封面风格。",
                    noteColor: "sage",
                    start: "2026-06-15",
                    end: "2026-06-18",
                    dateLabel: "2026-06-15 / 2026-06-18",
                    openUrl: "workplanner://task/sample-1"
                ),
                PlannerNote(
                    id: "sample-2",
                    title: "抖音官号拍摄",
                    module: "内容生产",
                    status: "推进中",
                    note: "下午拍摄，上午确认场地。",
                    noteColor: "sage",
                    start: "2026-06-17",
                    end: "2026-06-17",
                    dateLabel: "2026-06-17",
                    openUrl: "workplanner://task/sample-2"
                ),
                PlannerNote(
                    id: "sample-3",
                    title: "客户复盘报告",
                    module: "客户交付",
                    status: "待开始",
                    note: "整理过程数据和结论。",
                    noteColor: "sky",
                    start: "2026-06-19",
                    end: "2026-06-21",
                    dateLabel: "2026-06-19 / 2026-06-21",
                    openUrl: "workplanner://task/sample-3"
                ),
                PlannerNote(
                    id: "sample-4",
                    title: "自动化表格模板",
                    module: "效率工具",
                    status: "规划中",
                    note: "先做最小可用版。",
                    noteColor: "lavender",
                    start: "2026-06-20",
                    end: "2026-06-21",
                    dateLabel: "2026-06-20 / 2026-06-21",
                    openUrl: "workplanner://task/sample-4"
                )
            ]
        )
    }

    static func load() -> PlannerWidgetPayload {
        let decoder = JSONDecoder()
        for url in candidateURLs() {
            if let data = try? Data(contentsOf: url),
               let payload = try? decoder.decode(PlannerWidgetPayload.self, from: data) {
                return payload
            }
        }
        return sample
    }

    private static func candidateURLs() -> [URL] {
        var urls: [URL] = []

        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.local.xiaomaplan") {
            urls.append(group.appendingPathComponent("widget/week-notes.json"))
        }

        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.local.workplanner") {
            urls.append(group.appendingPathComponent("widget/week-notes.json"))
        }

        let xiaomaSupport = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/小马排期/widget/week-notes.json")
        urls.append(xiaomaSupport)

        let seqraSupport = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Seqra/widget/week-notes.json")
        urls.insert(seqraSupport, at: 0)

        let userSupport = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/work-planner-local/widget/week-notes.json")
        urls.append(userSupport)

        return urls
    }
}
