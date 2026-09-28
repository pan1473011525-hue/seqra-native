import SwiftUI
import AppKit

/// Canvas geometry and compact controls retain their established dimensions.
/// Colors share the 2.8 workspace palette so canvas/list switching keeps the same surface.
@MainActor
enum CanvasTheme {
    /// 当前色板（ThemeManager 单例）。
    private static var palette: ThemePalette { ThemeManager.shared.glassPalette }

    // MARK: - 2.0 Core Colors（spec §1.1 → v2-14 palette 派生）

    /// 工作区底色 = 主题背景色
    static var appBackground: Color { palette.appBackground }
    /// 侧栏底色 = 背景色微调
    static var sidebarBackground: Color { palette.sidebarBackground }
    /// 右侧 Context Panel 底色 = 主题前景色（表面）
    static var panelBackground: Color { palette.panelBackground }
    /// 卡片底色 = 主题前景色（表面）
    static var cardBackground: Color { palette.cardBackground }
    /// 卡片 1px 描边
    static var cardBorder: Color { palette.cardBorder }
    /// 分栏线
    static var divider: Color { palette.divider }
    /// 主文本
    static var textPrimary: Color { palette.textPrimary }
    /// 次文本
    static var textSecondary: Color { palette.textSecondary }
    /// 弱文本/占位
    static var textTertiary: Color { palette.textTertiary }
    /// 主题色（按钮、进度、链接、选中）
    static var accent: Color { palette.accent }
    /// 选中态文字/图标（accent 压暗 10%）
    static var accentDeep: Color { palette.accentDeep }
    /// 选中胶囊底、强调浅底（accent 12% 混合）
    static var accentSoft: Color { palette.accentSoft }
    /// 当前主题是否为暗色；任务卡选中态据此决定使用提亮还是既有暗色表层。
    static var isDarkTheme: Bool { palette.isDark }

    // MARK: - 语义色（固定，不随主题变化）

    /// 松石绿：完成/正向状态。
    static var success: Color { isDarkTheme ? Color.hex(0x67C9A8) : Color.hex(0x2F6659) }
    /// 深赭：中优先级/预警。
    static var warning: Color { isDarkTheme ? Color.hex(0xE7BF79) : Color.hex(0x80540F) }
    /// 朱砂：高优先级/逾期/删除。
    static var danger: Color { isDarkTheme ? Color.hex(0xED9280) : Color.hex(0x923E30) }
    /// 矿物蓝：信息与规划状态。
    static var info: Color { isDarkTheme ? Color.hex(0x82B7CC) : Color.hex(0x315E73) }

    /// 进度条/进度环轨道（文字色低不透明度派生）
    static var progressTrack: Color { palette.progressTrack }

    // MARK: - 兼容映射（旧语义 token → 2.0 token）

    /// 旧 `text` → textPrimary
    static var text: Color { textPrimary }
    /// 旧 `secondaryText` → textSecondary
    static var secondaryText: Color { textSecondary }
    /// 表单字段底
    static var fieldBackground: Color { palette.fieldBackground }
    /// 表单字段描边
    static var fieldStroke: Color { palette.fieldStroke }
    /// 控件浅底（进度轨道同色系）
    static var controlFill: Color { palette.controlFill }
    /// 控件描边
    static var controlStroke: Color { palette.controlStroke }

    // MARK: - 标签色板（v2-14：标签色文字 + 同色 14% 不透明度底，暗表面也可读）

    struct TagPalette {
        let background: Color
        let text: Color
    }

    /// 标签文字色（固定色，明暗表面均可读）；底色由文字色 14% 不透明度派生。
    private static let tagTextColors: [String: Color] = [
        "blue": .hex(0x3D7BFA),
        "green": .hex(0x2FA46F),
        "purple": .hex(0x7A5AF8),
        "teal": .hex(0x1FA9A0),
        "orange": .hex(0xE8842B),
        "pink": .hex(0xE15A9B),
        "yellow": .hex(0xC99A18),
        "gray": .hex(0x6B7288)
    ]

    private static let tagKeyMap: [String: String] = [
        "工作": "blue", "开发": "blue",
        "生活": "green",
        "学习": "purple", "设计": "purple",
        "测试": "teal",
        "会议": "orange",
        "内容": "pink",
        "调研": "yellow",
        "文档": "gray", "default": "gray"
    ]

    /// 按分类 key 取标签色板；未知 key 回落到 default（灰）。
    /// 底色 = 标签文字色 14% 不透明度（v2-14，暗表面也能看）。
    static func tagPalette(for key: String) -> TagPalette {
        let paletteKey = tagKeyMap[key] ?? tagKeyMap["default"] ?? "gray"
        let textColor = tagTextColors[paletteKey] ?? tagTextColors["gray"]!
        return TagPalette(background: textColor.opacity(0.14), text: textColor)
    }

    // MARK: - 优先级色（高= danger，中= warning，低= success）

    static func priorityColor(_ priority: TaskPriority) -> Color {
        switch priority {
        case .high: return danger
        case .medium: return warning
        case .low: return success
        }
    }

    // MARK: - 状态色（待开始=灰，规划中=蓝，推进中=黄，已完成=绿）

    static func statusColor(_ status: TaskStatus) -> Color {
        switch status {
        case .todo: return textSecondary
        case .planning: return info
        case .active: return warning
        case .done: return success
        }
    }

    // MARK: - 分支列头循环色（黄/紫/蓝/绿）

    static let branchHeaderColors: [Color] = [
        .hex(0xA87A35), .hex(0x725D78), .hex(0x3E6F85), .hex(0x3E7669)
    ]

    // MARK: - 字体

    /// 日期、页标题与编辑性大标题使用现代宋体骨架。
    static func editorialFont(size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func branchHeaderColor(at index: Int) -> Color {
        branchHeaderColors[abs(index) % branchHeaderColors.count]
    }

    // MARK: - Hero 渐变（今日重点卡：accent 提亮 → accent 压暗）

    static var heroGradient: LinearGradient { palette.heroGradient }

    // MARK: - 圆角（spec §1.3）

    static let radiusCard: CGFloat = 12
    static let radiusControl: CGFloat = 8
    static let radiusChip: CGFloat = 5
    static let radiusPill: CGFloat = 8

    // MARK: - 间距刻度（spec §1.3）

    static let spacing4: CGFloat = 4
    static let spacing8: CGFloat = 8
    static let spacing12: CGFloat = 12
    static let spacing16: CGFloat = 16
    static let spacing20: CGFloat = 20
    static let spacing24: CGFloat = 24

    // MARK: - 分栏宽度（spec §1.3）

    static let sidebarWidth: CGFloat = 220
    static let panelWidth: CGFloat = 320

    // MARK: - Adaptive（旧机制保留；v2-14 新 token 不再使用）

    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
                return dark
            }
            return light
        })
    }
}

struct CanvasTagChip: View {
    let text: String
    let palette: CanvasTheme.TagPalette

    /// 自定义色板。
    init(_ text: String, palette: CanvasTheme.TagPalette) {
        self.text = text
        self.palette = palette
    }

    /// 按分类 key 自动取色板（CanvasTheme.tagPalette(for:)），未知 key 回落灰色。
    init(_ text: String, key: String) {
        self.init(text, palette: CanvasTheme.tagPalette(for: key))
    }

    /// 自定义双色。
    init(_ text: String, background: Color, textColor: Color) {
        self.init(text, palette: CanvasTheme.TagPalette(background: background, text: textColor))
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(palette.background, in: RoundedRectangle(cornerRadius: CanvasTheme.radiusChip))
    }
}


struct CanvasProgressBar: View {
    /// 0...1，超界自动钳制。
    let value: Double
    var tint: Color = CanvasTheme.accent
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(CanvasTheme.progressTrack)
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
                        .foregroundStyle(isSelected ? CanvasTheme.accentDeep : CanvasTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? CanvasTheme.accentSoft : Color.clear,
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
            CanvasTheme.controlFill,
            in: RoundedRectangle(cornerRadius: CanvasTheme.radiusControl)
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
    @MainActor var color: Color { Color.hex(CanvasTheme.isDarkTheme ? darkHex : lightHex) }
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
