import SwiftUI

/// Seqra 2.0 主题引擎（v2-14）：accent + background + foreground 三元模型。
///
/// `ThemeManager.shared` 持有当前 `ThemePalette`；SeqraTheme 全部静态 token
/// 从 palette 派生，视图代码零改动。换主题时 `revision` +1，根视图用
/// `.id(theme.revision)` 整树重建使运行期生效。
///
/// 持久化：UserDefaults 键 theme.accent / theme.background / theme.foreground /
/// theme.presetID（"custom" 表示自定义三槽）。

// MARK: - RGB 工具

/// sRGB 分量（0...1），供主题色派生计算（提亮/压暗/亮度判断）。
struct ThemeRGB {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// 解析 "#RRGGBB" / "RRGGBB"；非法输入返回 nil。
    init?(hexString: String) {
        var value = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        r = Double((rgb >> 16) & 0xFF) / 255
        g = Double((rgb >> 8) & 0xFF) / 255
        b = Double(rgb & 0xFF) / 255
    }

    var color: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    /// 感知亮度（Rec.601 近似）。
    var luminance: Double {
        0.299 * r + 0.587 * g + 0.114 * b
    }

    /// 亮面判定（表面/背景派生文字色与微调方向用）。
    var isLight: Bool {
        luminance > 0.5
    }

    /// 向白色混合 fraction（提亮）。
    func lightened(by fraction: Double) -> ThemeRGB {
        let t = max(0, min(1, fraction))
        return ThemeRGB(r: r + (1 - r) * t, g: g + (1 - g) * t, b: b + (1 - b) * t)
    }

    /// 向黑色混合 fraction（压暗）。
    func darkened(by fraction: Double) -> ThemeRGB {
        let t = max(0, min(1, fraction))
        return ThemeRGB(r: r * (1 - t), g: g * (1 - t), b: b * (1 - t))
    }

    /// 向另一颜色实心混合 fraction（v3：结构色派生用）。
    /// 半透明色画在无衬底区域（如 AppShell 分栏缝）会透出窗口默认白底——
    /// 暗色主题下浅墨色 8% 不透明度叠在白底上呈"白条"；实心混合后无此问题。
    func blended(toward other: ThemeRGB, by fraction: Double) -> ThemeRGB {
        let t = max(0, min(1, fraction))
        return ThemeRGB(
            r: r + (other.r - r) * t,
            g: g + (other.g - g) * t,
            b: b + (other.b - b) * t
        )
    }

    /// 规范化为 "#RRGGBB" 大写。
    var hexString: String {
        let ri = Int((r * 255).rounded())
        let gi = Int((g * 255).rounded())
        let bi = Int((b * 255).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

// MARK: - 主题预设（v2-14 色值）

enum ThemePreset: String, CaseIterable, Identifiable {
    case seqraPurple
    case nightBlue
    case ricePaper
    case inkGreen
    case sakuraPink
    case graphite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .seqraPurple: return "序格紫"
        case .nightBlue: return "暗夜蓝"
        case .ricePaper: return "米纸"
        case .inkGreen: return "墨绿"
        case .sakuraPink: return "樱粉"
        case .graphite: return "石墨"
        }
    }

    var accentHex: String {
        switch self {
        case .seqraPurple: return "#7C6CF0"
        case .nightBlue: return "#339CFF"
        case .ricePaper: return "#C96F2B"
        case .inkGreen: return "#2FA46F"
        case .sakuraPink: return "#E15A9B"
        case .graphite: return "#8E96A8"
        }
    }

    var backgroundHex: String {
        switch self {
        case .seqraPurple: return "#F6F7FB"
        case .nightBlue: return "#181A1F"
        case .ricePaper: return "#F5F1E8"
        case .inkGreen: return "#101816"
        case .sakuraPink: return "#FBF3F6"
        case .graphite: return "#F2F3F5"
        }
    }

    var foregroundHex: String {
        switch self {
        case .seqraPurple: return "#FFFFFF"
        case .nightBlue: return "#23262D"
        case .ricePaper: return "#FFFDF8"
        case .inkGreen: return "#1B2422"
        case .sakuraPink: return "#FFFFFF"
        case .graphite: return "#FFFFFF"
        }
    }

    var palette: ThemePalette {
        ThemePalette(accentHex: accentHex, backgroundHex: backgroundHex, foregroundHex: foregroundHex)
    }
}

// MARK: - 主题色板（三 hex + 全部派生色）

/// 由 accent/background/foreground 三个 hex 派生全部界面色。
/// 派生规则见 init 注释；所有派生色在 init 时一次性算好，读取零开销。
struct ThemePalette {
    // 三元原始值（持久化与设置页颜色槽用，规范化 "#RRGGBB"）。
    let accentHex: String
    let backgroundHex: String
    let foregroundHex: String

    // 强调色族
    let accent: Color
    /// accent 压暗 10%（选中态文字/图标、渐变末端）。
    let accentDeep: Color
    /// accent 在表面上 12% 混合（选中胶囊底、强调浅底）。
    let accentSoft: Color

    // 表面色
    /// 工作区底色 = 背景色。
    let appBackground: Color
    /// 侧栏底色 = 背景色向"墨色方向"实心混合 6%（亮背景压暗 / 暗背景提亮），
    /// 与 appBackground 感知亮度差 ≥ 4%（v4：浅预设下三栏不再融为一体）。
    let sidebarBackground: Color
    /// 卡片底色 = 前景色（表面）。
    let cardBackground: Color
    /// 右侧 Context Panel 底色 = 前景色（表面）；自定义前景≈背景时自动向墨色偏移 2.5%（v4）。
    let panelBackground: Color

    // 文字色（按前景/表面亮度派生）
    let textPrimary: Color
    /// textPrimary 62% 不透明度。
    let textSecondary: Color
    /// textPrimary 38% 不透明度。
    let textTertiary: Color

    // 结构色（v3 实心混合不透窗口底色；v4 divider 提至 13%——明暗主题下"清晰但不刺眼"）
    let divider: Color
    let cardBorder: Color
    let progressTrack: Color

    // 表单控件（表面色向文字色实心低比例混合，任意主题下可读）
    let fieldBackground: Color
    let fieldStroke: Color
    let controlFill: Color
    let controlStroke: Color

    init(accentHex: String, backgroundHex: String, foregroundHex: String) {
        // 非法输入回落到序格紫对应槽位，保证 palette 永远可用。
        let fallback = ThemePreset.seqraPurple
        let accentRGB = ThemeRGB(hexString: accentHex) ?? ThemeRGB(hexString: fallback.accentHex)!
        let backgroundRGB = ThemeRGB(hexString: backgroundHex) ?? ThemeRGB(hexString: fallback.backgroundHex)!
        let foregroundRGB = ThemeRGB(hexString: foregroundHex) ?? ThemeRGB(hexString: fallback.foregroundHex)!

        self.accentHex = accentRGB.hexString
        self.backgroundHex = backgroundRGB.hexString
        self.foregroundHex = foregroundRGB.hexString

        accent = accentRGB.color
        accentDeep = accentRGB.darkened(by: 0.10).color
        accentSoft = accentRGB.color.opacity(0.12)

        appBackground = backgroundRGB.color
        // v4：侧栏向"墨色方向"实心混合 6%——亮背景压暗、暗背景提亮，
        // 与 appBackground 的感知亮度差 ≥ 4%（浅预设下三栏不再融为一体）。
        let backgroundInk = backgroundRGB.isLight ? ThemeRGB(hexString: "#20242F")! : ThemeRGB(hexString: "#F2F3F7")!
        sidebarBackground = backgroundRGB.blended(toward: backgroundInk, by: 0.06).color
        cardBackground = foregroundRGB.color
        // v4：右栏默认 = 前景色；自定义前景≈背景（亮度差 < 3%）时向墨色偏移 2.5%，
        // 保证右栏与工作区始终可辨识。
        panelBackground = (abs(foregroundRGB.luminance - backgroundRGB.luminance) < 0.03
            ? foregroundRGB.blended(toward: backgroundInk, by: 0.025)
            : foregroundRGB).color

        // 亮表面 → 深文字 #20242F 系；暗表面 → 浅文字 #F2F3F7 系。
        let ink = foregroundRGB.isLight ? ThemeRGB(hexString: "#20242F")! : ThemeRGB(hexString: "#F2F3F7")!
        textPrimary = ink.color
        textSecondary = ink.color.opacity(0.62)
        textTertiary = ink.color.opacity(0.38)

        // v4：分栏线混合比例 8% → 13%，浅/暗主题下均"清晰但不刺眼"。
        divider = foregroundRGB.blended(toward: ink, by: 0.13).color
        cardBorder = foregroundRGB.blended(toward: ink, by: 0.09).color
        progressTrack = foregroundRGB.blended(toward: ink, by: 0.06).color

        fieldBackground = foregroundRGB.blended(toward: ink, by: 0.045).color
        fieldStroke = foregroundRGB.blended(toward: ink, by: 0.16).color
        controlFill = foregroundRGB.blended(toward: ink, by: 0.06).color
        controlStroke = foregroundRGB.blended(toward: ink, by: 0.14).color
    }

    /// Hero 渐变：accent 提亮 28% → accent 压暗 12%（135° 视觉）。
    var heroGradient: LinearGradient {
        let rgb = ThemeRGB(hexString: accentHex) ?? ThemeRGB(hexString: ThemePreset.seqraPurple.accentHex)!
        return LinearGradient(
            colors: [rgb.lightened(by: 0.28).color, rgb.darkened(by: 0.12).color],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - 主题管理器

@MainActor
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    /// UserDefaults 键（v2-14 持久化约定）。
    enum Keys {
        static let accent = "theme.accent"
        static let background = "theme.background"
        static let foreground = "theme.foreground"
        static let presetID = "theme.presetID"
    }

    /// 自定义三槽时 presetID 的值。
    static let customPresetID = "custom"

    /// 当前色板（SeqraTheme 静态 token 的唯一来源）。
    @Published private(set) var palette: ThemePalette
    /// 换主题 +1；根视图 `.id(theme.revision)` 整树重建。
    @Published private(set) var revision: Int = 0
    /// 当前预设 ID；自定义三槽为 "custom"。
    @Published private(set) var presetID: String

    private let defaults = UserDefaults.standard

    private init() {
        let fallback = ThemePreset.seqraPurple
        let accent = defaults.string(forKey: Keys.accent) ?? fallback.accentHex
        let background = defaults.string(forKey: Keys.background) ?? fallback.backgroundHex
        let foreground = defaults.string(forKey: Keys.foreground) ?? fallback.foregroundHex
        palette = ThemePalette(accentHex: accent, backgroundHex: background, foregroundHex: foreground)
        presetID = defaults.string(forKey: Keys.presetID) ?? fallback.id
    }

    // MARK: - 公开 API（G4 设置页用）

    /// 全部预设（设置页预设色卡）。
    var presets: [ThemePreset] { ThemePreset.allCases }

    /// 当前三个颜色槽的 hex（规范化 "#RRGGBB"）。
    var accentHex: String { palette.accentHex }
    var backgroundHex: String { palette.backgroundHex }
    var foregroundHex: String { palette.foregroundHex }

    /// 应用预设：三槽写入预设色值，presetID 记录，revision +1 运行期生效。
    func applyPreset(_ preset: ThemePreset) {
        apply(palette: preset.palette, presetID: preset.id)
    }

    /// 自定义三槽（"custom"）。非法 hex 回落到当前值对应槽位。
    func setCustom(accent: String, background: String, foreground: String) {
        let newPalette = ThemePalette(
            accentHex: ThemeRGB(hexString: accent)?.hexString ?? palette.accentHex,
            backgroundHex: ThemeRGB(hexString: background)?.hexString ?? palette.backgroundHex,
            foregroundHex: ThemeRGB(hexString: foreground)?.hexString ?? palette.foregroundHex
        )
        apply(palette: newPalette, presetID: Self.customPresetID)
    }

    /// hex 字符串合法性校验（"#RRGGBB" / "RRGGBB"），供设置页输入框即时校验。
    static func isValidHex(_ value: String) -> Bool {
        ThemeRGB(hexString: value) != nil
    }

    // MARK: - 内部

    private func apply(palette: ThemePalette, presetID: String) {
        self.palette = palette
        self.presetID = presetID
        defaults.set(palette.accentHex, forKey: Keys.accent)
        defaults.set(palette.backgroundHex, forKey: Keys.background)
        defaults.set(palette.foregroundHex, forKey: Keys.foreground)
        defaults.set(presetID, forKey: Keys.presetID)
        revision += 1
    }
}
