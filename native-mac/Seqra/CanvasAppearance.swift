import SwiftUI
import AppKit

struct CanvasTagChip: View {
    let text: String
    let palette: SeqraTheme.TagPalette

    /// 自定义色板。
    init(_ text: String, palette: SeqraTheme.TagPalette) {
        self.text = text
        self.palette = palette
    }

    /// 按分类 key 自动取色板（SeqraTheme.tagPalette(for:)），未知 key 回落灰色。
    init(_ text: String, key: String) {
        self.init(text, palette: SeqraTheme.tagPalette(for: key))
    }

    /// 自定义双色。
    init(_ text: String, background: Color, textColor: Color) {
        self.init(text, palette: SeqraTheme.TagPalette(background: background, text: textColor))
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(palette.background, in: RoundedRectangle(cornerRadius: SeqraTheme.canvasChipRadius))
    }
}


struct CanvasProgressBar: View {
    /// 0...1，超界自动钳制。
    let value: Double
    var tint: Color = SeqraTheme.accent
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(SeqraTheme.progressTrack)
                Capsule()
                    .fill(tint)
                    .frame(width: geo.size.width * max(0, min(1, value)))
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
    }
}


struct CanvasSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    init(
        _ options: [Option],
        selection: Binding<Option>,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        _selection = selection
        self.title = title
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let isSelected = selection == option
                Button {
                    withAnimation(SeqraMotion.selection) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isSelected ? SeqraTheme.accentDeep : SeqraTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? SeqraTheme.accentSoft : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            SeqraTheme.controlFill,
            in: RoundedRectangle(cornerRadius: SeqraTheme.canvasControlRadius)
        )
    }
}

/// Local presentation preferences, keyed by stable branch identity rather than position/name.
/// Unknown or damaged values fall back to the automatic palette without touching task data.
enum BranchColorPreset: String, CaseIterable, Identifiable {
    case terracotta, wheat, sage, mist, mauve, rose
    var id: String { rawValue }
    var title: String {
        switch self {
        case .terracotta: return "陶橙"
        case .wheat: return "麦金"
        case .sage: return "苔绿"
        case .mist: return "雾蓝"
        case .mauve: return "灰紫"
        case .rose: return "豆沙"
        }
    }
    var lightHex: UInt32 {
        switch self {
        case .terracotta: return 0x9E4B2E
        case .wheat: return 0x826323
        case .sage: return 0x426D5D
        case .mist: return 0x426A80
        case .mauve: return 0x70607F
        case .rose: return 0x935D69
        }
    }
    var darkHex: UInt32 {
        switch self {
        case .terracotta: return 0xE5AA8D
        case .wheat: return 0xD5BF84
        case .sage: return 0x9BC5AE
        case .mist: return 0x9DBED1
        case .mauve: return 0xBEACD1
        case .rose: return 0xD7A6B2
        }
    }
    @MainActor var color: Color { Color.hex(SeqraTheme.isDarkTheme ? darkHex : lightHex) }
}

struct BranchColorPreferences {
    static let key = "seqra.appearance.branchColors.v1"
    static func selection(for id: UUID, in data: String) -> BranchColorPreset? {
        values(in: data)[id.uuidString].flatMap(BranchColorPreset.init(rawValue:))
    }
    static func setting(_ preset: BranchColorPreset?, for id: UUID, in data: String) -> String {
        var values = values(in: data)
        values[id.uuidString] = preset?.rawValue
        guard let encoded = try? JSONEncoder().encode(values) else { return data }
        return String(decoding: encoded, as: UTF8.self)
    }
    private static func values(in data: String) -> [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(data.utf8))) ?? [:]
    }
}
