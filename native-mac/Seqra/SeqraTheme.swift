import SwiftUI
import AppKit

/// Seqra 2.0 设计 Token（唯一标准：docs/seqra-2.0-macos-ui-spec.md §1）。
///
/// 浅色值严格按规范；深色按同明度梯度近似派生。
/// 1.x canvas/glass/taskCard 旧 token 已随 Phase F 死代码清理移除。
enum SeqraTheme {
    // MARK: - 2.0 Core Colors (spec §1.1)

    /// 工作区底色 #F6F7FB
    static let appBackground = adaptive(light: .hex(0xF6F7FB), dark: .hex(0x15161B))
    /// 侧栏底色 #FBFBFD
    static let sidebarBackground = adaptive(light: .hex(0xFBFBFD), dark: .hex(0x1B1C22))
    /// 右侧 Context Panel 底色 #FFFFFF
    static let panelBackground = adaptive(light: .hex(0xFFFFFF), dark: .hex(0x1F2027))
    /// 卡片底色 #FFFFFF
    static let cardBackground = adaptive(light: .hex(0xFFFFFF), dark: .hex(0x1F2027))
    /// 卡片 1px 描边 #EBECF2
    static let cardBorder = adaptive(light: .hex(0xEBECF2), dark: .hex(0x2C2E38))
    /// 分栏线 #ECEDF3
    static let divider = adaptive(light: .hex(0xECEDF3), dark: .hex(0x2A2B35))
    /// 主文本 #20242F
    static let textPrimary = adaptive(light: .hex(0x20242F), dark: .hex(0xF2F3F7))
    /// 次文本 #8B90A2
    static let textSecondary = adaptive(light: .hex(0x8B90A2), dark: .hex(0x9BA0AF))
    /// 弱文本/占位 #B6BAC7
    static let textTertiary = adaptive(light: .hex(0xB6BAC7), dark: .hex(0x6E7280))
    /// 主紫（按钮、进度、链接、选中）#7C6CF0
    static let accent = adaptive(light: .hex(0x7C6CF0), dark: .hex(0x8B7CF5))
    /// 选中态文字/图标 #6A5AE0
    static let accentDeep = adaptive(light: .hex(0x6A5AE0), dark: .hex(0xA79CF8))
    /// 选中胶囊底、强调浅底 #EFECFE
    static let accentSoft = adaptive(light: .hex(0xEFECFE), dark: .hex(0x37324F))
    /// 完成/进行中绿 #34C08B
    static let success = adaptive(light: .hex(0x34C08B), dark: .hex(0x3BC491))
    /// 中优先级/预警 #F5A623
    static let warning = adaptive(light: .hex(0xF5A623), dark: .hex(0xF5B04A))
    /// 高优先级/逾期/删除 #F2635B
    static let danger = adaptive(light: .hex(0xF2635B), dark: .hex(0xF4746C))
    /// 蓝标签 #4C8DFF
    static let info = adaptive(light: .hex(0x4C8DFF), dark: .hex(0x5B97FF))

    /// 进度条/进度环轨道 #EFF0F6（spec §1.4）
    static let progressTrack = adaptive(light: .hex(0xEFF0F6), dark: .hex(0x2A2B35))

    // MARK: - 兼容映射（旧语义 token → 2.0 token）

    /// 旧 `text` → textPrimary
    static let text = textPrimary
    /// 旧 `secondaryText` → textSecondary
    static let secondaryText = textSecondary
    /// 表单字段底
    static let fieldBackground = adaptive(light: NSColor.white.withAlphaComponent(0.86), dark: NSColor.white.withAlphaComponent(0.08))
    /// 表单字段描边
    static let fieldStroke = adaptive(light: .hex(0xD8DAE6), dark: NSColor.white.withAlphaComponent(0.15))
    /// 控件浅底（进度轨道同色系）
    static let controlFill = adaptive(light: .hex(0xEFF0F6), dark: NSColor.white.withAlphaComponent(0.10))
    /// 控件描边
    static let controlStroke = adaptive(light: .hex(0xD8DAE6), dark: NSColor.white.withAlphaComponent(0.13))

    // MARK: - 标签色板（spec §1.1，浅色底 + 深文字）

    struct TagPalette {
        let background: Color
        let text: Color
    }

    private static let tagPalettes: [String: TagPalette] = [
        "blue": TagPalette(background: .hex(0xE7F0FF), text: .hex(0x3D7BFA)),
        "green": TagPalette(background: .hex(0xE5F7EE), text: .hex(0x2FA46F)),
        "purple": TagPalette(background: .hex(0xF0EBFE), text: .hex(0x7A5AF8)),
        "teal": TagPalette(background: .hex(0xE6F7F6), text: .hex(0x1FA9A0)),
        "orange": TagPalette(background: .hex(0xFFF1E4), text: .hex(0xE8842B)),
        "pink": TagPalette(background: .hex(0xFDEBF3), text: .hex(0xE15A9B)),
        "yellow": TagPalette(background: .hex(0xFFF7E0), text: .hex(0xC99A18)),
        "gray": TagPalette(background: .hex(0xEEF0F4), text: .hex(0x6B7288))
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
    static func tagPalette(for key: String) -> TagPalette {
        let paletteKey = tagKeyMap[key] ?? tagKeyMap["default"] ?? "gray"
        return tagPalettes[paletteKey] ?? tagPalettes["gray"]!
    }

    // MARK: - 优先级色（高= danger，中= warning，低= success）

    static func priorityColor(_ priority: TaskPriority) -> Color {
        switch priority {
        case .high: return danger
        case .medium: return warning
        case .low: return success
        }
    }

    // MARK: - 状态色（进行中=绿，规划中/待开始=灰蓝，已完成=灰，逾期=红）

    static func statusColor(_ status: TaskStatus) -> Color {
        switch status {
        case .active: return success
        case .planning, .todo: return adaptive(light: .hex(0x6B7288), dark: .hex(0x9BA0AF))
        case .done: return textTertiary
        }
    }

    // MARK: - 分支列头循环色（黄/紫/蓝/绿）

    static let branchHeaderColors: [Color] = [
        .hex(0xF7B733), .hex(0x8A63F6), .hex(0x4C8DFF), .hex(0x34C08B)
    ]

    static func branchHeaderColor(at index: Int) -> Color {
        branchHeaderColors[abs(index) % branchHeaderColors.count]
    }

    // MARK: - Hero 渐变（今日重点卡：135deg #C9B8FF → #8F7BFA）

    static let heroGradient = LinearGradient(
        colors: [.hex(0xC9B8FF), .hex(0x8F7BFA)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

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

    // MARK: - Adaptive

    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
                return dark
            }
            return light
        })
    }
}

extension NSColor {
    /// 0xRRGGBB 十六进制取色。
    static func hex(_ rgb: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    /// 0xRRGGBB 十六进制取色（非自适应，用于色板/渐变等固定色）。
    static func hex(_ rgb: UInt32, alpha: CGFloat = 1) -> Color {
        Color(NSColor.hex(rgb, alpha: alpha))
    }
}
