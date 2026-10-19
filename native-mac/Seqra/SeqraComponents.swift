import AppKit
import SwiftUI

/// Seqra 2.0 共享组件库（spec §1.4 通用组件）。
///
/// 本文件聚合 Phase B 及后续 Phase C/D/E 复用的基础组件：
/// SectionLabel / TagChip / StatCard / ProgressBar / ProgressRing /
/// TaskCheckbox / TaskRow / PrimaryButtonStyle / SecondaryButtonStyle /
/// DonutChart / EmptyStateView / FlowLayout，以及 `Color.init?(hexString:)`。
/// 所有视觉一律走 SeqraTheme token，禁止硬编码 hex。

// MARK: - SectionLabel（自 RouteWorkspaceView 迁出）

/// 区块小标题：11 semibold + textTertiary（spec §2.2-3 "我的空间"等区块标题）。
struct SectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(SeqraTheme.textTertiary)
            .padding(.horizontal, 8)
    }
}

// MARK: - TagChip

/// 标签胶囊 chip：浅色底 + 同色深文字，11 medium，padding 6/2，radius 5（spec §1.4）。
struct TagChip: View {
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
            .background(palette.background, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusChip))
    }
}

// MARK: - StatCard

/// 统计卡：白卡 12 圆角 + 1px cardBorder。
/// 上 = label(11 secondary)，中 = 大数字(26 bold)+单位，下 = 趋势小字(彩色) 或迷你柱图（spec §1.4）。
struct StatCard: View {
    /// 趋势小字（如 "较上周 +12%"），彩色。
    struct Trend {
        let text: String
        let color: Color

        init(_ text: String, color: Color) {
            self.text = text
            self.color = color
        }
    }

    let label: String
    let value: String
    /// 数值后的单位小字（如 "小时"、"%"），可空。
    var unit: String? = nil
    /// 趋势小字；与 miniBars 同时提供时优先画柱图。
    var trend: Trend? = nil
    /// 迷你柱图数据（0...1 归一化，不足/超出会被钳制），非空时替代趋势区。
    var miniBars: [Double]? = nil
    /// 迷你柱图颜色（pastel 呈现：实际渲染为 0.55 不透明度）。
    var miniBarColor: Color = SeqraTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: SeqraTheme.spacing8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textSecondary)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(SeqraTheme.textPrimary)
                    .monospacedDigit()
                if let unit {
                    Text(unit)
                        .font(.system(size: 12))
                        .foregroundStyle(SeqraTheme.textSecondary)
                }
            }

            if let miniBars, !miniBars.isEmpty {
                miniBarRow(miniBars)
            } else if let trend {
                Text(trend.text)
                    .font(.system(size: 11))
                    .foregroundStyle(trend.color)
            } else {
                // 保持卡片高度一致的占位行。
                Text(" ")
                    .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 112)

    }

    /// 迷你柱图：柱宽 8，radius 2，pastel 色（spec §1.4）。
    private func miniBarRow(_ bars: [Double]) -> some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                let clamped = max(0.04, min(1, bar))
                RoundedRectangle(cornerRadius: 2)
                    .fill(miniBarColor.opacity(0.55))
                    .frame(width: 8, height: 20 * clamped + 2)
            }
        }
        .frame(height: 22, alignment: .bottom)
    }
}

// MARK: - ProgressBar

/// 进度条：高 5，radius 2.5，轨道 progressTrack，填充 accent（完成态用 success）（spec §1.4）。
struct ProgressBar: View {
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

// MARK: - ProgressRing

/// 进度环（任务详情右上）：圆环 56dp，轨道 progressTrack 宽 6，
/// 填充 accent 渐变，中心百分比 13 bold（spec §1.4）。
struct ProgressRing: View {
    /// 0...1，超界自动钳制。
    let progress: Double
    /// 圆环直径，默认 56。
    var size: CGFloat = 56
    /// 环宽，默认 6。
    var lineWidth: CGFloat = 6
    /// 填充起始色。
    var tint: Color = SeqraTheme.accent
    /// 渐变结束色；nil 时纯色填充。
    var gradientTint: Color? = SeqraTheme.accentDeep
    /// 中心文案；nil 时显示百分比。
    var centerText: String? = nil

    var body: some View {
        let clamped = max(0, min(1, progress))
        return ZStack {
            Circle()
                .stroke(SeqraTheme.progressTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(fillStyle, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(centerText ?? "\(Int(clamped * 100))%")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(SeqraTheme.textPrimary)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(width: size, height: size)
    }

    private var fillStyle: AnyShapeStyle {
        if let gradientTint {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [tint, gradientTint],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
        return AnyShapeStyle(tint)
    }
}

// MARK: - TaskCheckbox

/// 任务 checkbox：未完成 = 优先级色描边圆环（v2-4：高红/中黄/低绿）；
/// 完成 = accent 实底白勾（spec §1.4，实底白勾保持 accent——完成态统一
/// 收敛为 accent 比"优先级色实底"更稳：整列完成行不会出现红/黄/绿实底噪声，
/// 且与"完成=进行中绿"的状态色语义不冲突）。
/// `priority` 为 nil 时按中（warning）。`onToggle` 为 nil 时退化为纯展示。
struct TaskCheckbox: View {
    let isDone: Bool
    var onToggle: (() -> Void)? = nil
    var size: CGFloat = 16
    /// 任务优先级；nil 按中（无优先级场景，如子任务未指定时）。
    var priority: TaskPriority? = nil

    /// 未完成态圆环色 = 优先级色。
    private var ringColor: Color {
        SeqraTheme.textSecondary
    }

    var body: some View {
        Button {
            onToggle?()
        } label: {
            ZStack {
                if isDone {
                    Circle()
                        .fill(SeqraTheme.accent)
                    LucideIcon(symbol: "checkmark", size: size * 0.56)
                        .foregroundStyle(.white)
                } else {
                    Circle()
                        .strokeBorder(ringColor, lineWidth: 1.5)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.88, pressedOpacity: 0.88))
        .disabled(onToggle == nil)
        .accessibilityLabel(isDone ? "标记为未完成" : "标记为完成")
    }
}

// MARK: - TaskRow

/// 标准任务行：checkbox + 标题 + 分类 chip + 日期 + 优先级点（spec §1.4，行高 36–44）。
///
/// 泛型 `ContextMenuContent` 为右键菜单槽；用不带 `contextMenu:` 的便利构造时无右键菜单。
/// 数据展示完全由调用方注入（chip/日期文案），组件不直接依赖 PlannerStore。
struct TaskRow<ContextMenuContent: View>: View {
    let task: PlannerTask
    /// 右侧分类 chip 文案；nil 不显示。
    var chipText: String? = nil
    /// chip 取色 key（SeqraTheme.tagPalette(for:)）。
    var chipKey: String = "default"
    /// 右侧日期文案；nil 时默认显示 task.end 的 "M/d"。
    var dateText: String? = nil
    /// Optional Today overdue annotation; other rows keep their existing date layout.
    var dateSubtitle: String? = nil
    var showsPriorityDot: Bool = true
    var isSelected: Bool = false
    /// checkbox 圆环优先级；nil 时用 task.priority（子任务等可显式传 nil 按中）。
    var checkboxPriority: TaskPriority? = nil
    /// checkbox 回调；nil 时 checkbox 不可点。
    var onToggle: (() -> Void)? = nil
    var onSelect: () -> Void
    @ViewBuilder var contextMenu: () -> ContextMenuContent

    @State private var isHovered = false

    init(
        task: PlannerTask,
        chipText: String? = nil,
        chipKey: String = "default",
        dateText: String? = nil,
        dateSubtitle: String? = nil,
        showsPriorityDot: Bool = true,
        isSelected: Bool = false,
        checkboxPriority: TaskPriority? = nil,
        onToggle: (() -> Void)? = nil,
        onSelect: @escaping () -> Void,
        @ViewBuilder contextMenu: @escaping () -> ContextMenuContent
    ) {
        self.task = task
        self.chipText = chipText
        self.chipKey = chipKey
        self.dateText = dateText
        self.dateSubtitle = dateSubtitle
        self.showsPriorityDot = showsPriorityDot
        self.isSelected = isSelected
        self.checkboxPriority = checkboxPriority
        self.onToggle = onToggle
        self.onSelect = onSelect
        self.contextMenu = contextMenu
    }

    var body: some View {
        if ContextMenuContent.self == EmptyView.self {
            rowButton
        } else {
            rowButton
                .contextMenu { contextMenu() }
        }
    }

    private var rowButton: some View {
        HStack(spacing: 16) {
            TaskCheckbox(isDone: task.status == .done, onToggle: onToggle, size: 18, priority: checkboxPriority ?? task.priority)
            Button(action: onSelect) {
                HStack(spacing: 20) {
                    Text(task.title).font(.system(size: 13))
                        .foregroundStyle(task.status == .done ? SeqraTheme.textTertiary : SeqraTheme.textPrimary)
                        .strikethrough(task.status == .done).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let chipText {
                        LucideLabel(chipText, symbol: "folder", iconSize: 14)
                            .font(.system(size: 12)).foregroundStyle(SeqraTheme.textSecondary)
                            .frame(width: 180, alignment: .leading).lineLimit(1)
                    }
                    dateMetadata
                }.frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .background(isHovered ? SeqraTheme.controlFill.opacity(0.45) : Color.clear, in: RoundedRectangle(cornerRadius: 11))
        .overlay(alignment: .bottom) {
            Rectangle().fill(SeqraTheme.divider.opacity(0.55)).frame(height: 0.5).padding(.leading, 50)
        }
        .taskPresentationSource(task.id)
        .onHover { isHovered = $0 }
        .animation(SeqraMotion.hover, value: isHovered)
    }

    @ViewBuilder
    private var dateMetadata: some View {
        if let dateSubtitle {
            VStack(alignment: .trailing, spacing: 3) {
                Text(dateText ?? Self.monthDay(task.end))
                    .font(.system(size: 12)).foregroundStyle(SeqraTheme.textSecondary)
                Text(dateSubtitle)
                    .font(.system(size: 11)).foregroundStyle(SeqraTheme.danger)
            }
            .frame(width: 110, alignment: .trailing).monospacedDigit()
        } else {
            Text(dateText ?? Self.monthDay(task.end))
                .font(.system(size: 12)).foregroundStyle(SeqraTheme.textSecondary)
                .frame(width: 110, alignment: .trailing).monospacedDigit()
        }
    }

    /// "M/d" 短日期。
    static func monthDay(_ date: Date) -> String {
        let calendar = Calendar.planner
        return "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
    }
}

/// 任务卡片的底色由全局主题提供；任务色只作为位于内容之下的半透明色层。
/// 这样列表与「今日」等信息密集区域保留主题一致性，同时仍能一眼分辨任务归属色。
private struct TaskCardColorSurface: ViewModifier {
    let task: PlannerTask
    let cornerRadius: CGFloat
    let isSelected: Bool
    let isHovered: Bool

    func body(content: Content) -> some View {
        content.background {
            let shape = RoundedRectangle(cornerRadius: cornerRadius)
            shape
                .fill(SeqraTheme.cardBackground)
                .overlay {
                    shape.fill(task.noteColor.accent.opacity(isSelected ? 0.13 : (isHovered ? 0.08 : 0.035)))
                }
                .overlay {
                    // 浅色主题中，选中态向白提亮而非向主题色压暗；暗色主题保持原有的克制感。
                    if isSelected && !SeqraTheme.isDarkTheme {
                        shape.fill(Color.white.opacity(0.24))
                    }
                }
                .overlay {
                    shape.stroke(task.noteColor.accent.opacity(isSelected ? 0.10 : 0), lineWidth: 0.75)
                }
        }
    }
}

extension View {
    /// 在主题任务卡片之上增加任务色的低不透明度表层，内容始终位于最上方。
    func taskCardColorSurface(_ task: PlannerTask, cornerRadius: CGFloat, isSelected: Bool = false, isHovered: Bool = false) -> some View {
        modifier(TaskCardColorSurface(task: task, cornerRadius: cornerRadius, isSelected: isSelected, isHovered: isHovered))
    }
}

extension TaskRow where ContextMenuContent == EmptyView {
    /// 无右键菜单的便利构造。
    init(
        task: PlannerTask,
        chipText: String? = nil,
        chipKey: String = "default",
        dateText: String? = nil,
        showsPriorityDot: Bool = true,
        isSelected: Bool = false,
        checkboxPriority: TaskPriority? = nil,
        onToggle: (() -> Void)? = nil,
        onSelect: @escaping () -> Void
    ) {
        self.init(
            task: task,
            chipText: chipText,
            chipKey: chipKey,
            dateText: dateText,
            showsPriorityDot: showsPriorityDot,
            isSelected: isSelected,
            checkboxPriority: checkboxPriority,
            onToggle: onToggle,
            onSelect: onSelect,
            contextMenu: { EmptyView() }
        )
    }
}

// MARK: - Interaction Styles

/// 统一按钮压感：轻微缩放 + 内容不透明度变化，保持 macOS 工具型应用的克制手感。
struct PressableButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.985
    var pressedOpacity: Double = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

/// 行 hover 背景与轻位移，供任务行、右侧列表、侧栏等高频扫描控件复用。
struct HoverableRowModifier: ViewModifier {
    let isHovered: Bool
    var isSelected: Bool = false
    var cornerRadius: CGFloat = SeqraTheme.radiusControl
    var hoverOpacity: Double = 0.07
    var selectedOpacity: Double = 0.12
    var hoverOffset: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .background(
                rowFill,
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .offset(y: isHovered && !isSelected ? -hoverOffset : 0)
            .animation(SeqraMotion.hover, value: isHovered)
            .animation(SeqraMotion.selection, value: isSelected)
    }

    private var rowFill: Color {
        if isSelected { return SeqraTheme.accent.opacity(selectedOpacity) }
        if isHovered { return SeqraTheme.textSecondary.opacity(hoverOpacity) }
        return .clear
    }
}

/// 共享选中底，用于 matchedGeometryEffect 的调用点保持同一种选中视觉。
struct SelectionBackground: View {
    var cornerRadius: CGFloat = SeqraTheme.radiusPill
    var fill: Color = SeqraTheme.accentSoft
    var stroke: Color = SeqraTheme.accent.opacity(0.16)

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(stroke, lineWidth: 0.75)
            )
    }
}

extension View {
    func hoverableRow(
        isHovered: Bool,
        isSelected: Bool = false,
        cornerRadius: CGFloat = SeqraTheme.radiusControl,
        hoverOpacity: Double = 0.07,
        selectedOpacity: Double = 0.12,
        hoverOffset: CGFloat = 1
    ) -> some View {
        modifier(
            HoverableRowModifier(
                isHovered: isHovered,
                isSelected: isSelected,
                cornerRadius: cornerRadius,
                hoverOpacity: hoverOpacity,
                selectedOpacity: selectedOpacity,
                hoverOffset: hoverOffset
            )
        )
    }
}

// MARK: - Button Styles

/// 主按钮：accent 实底白字，radius 8，高 28（spec §1.4，如 "＋ 新建任务"）。
/// v3：显式 `SeqraTheme.accent` 实底（不走 controlFill / 系统 tint）；
/// 显式处理 disabled 态（自定义 ButtonStyle 默认不呈现禁用外观，易被误认为"灰色主按钮"）。
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 32

    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(
                (configuration.isPressed ? SeqraTheme.accentDeep : SeqraTheme.accent).opacity(hovered ? 0.93 : 1),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .shadow(color: SeqraTheme.accentDeep.opacity(0.12), radius: 3, y: 2)
            .onHover { hovered = $0 }
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

/// 次按钮：白底 + cardBorder 描边 + textPrimary 文字，radius 8（spec §1.4）。
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 32

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(SeqraTheme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(
                SeqraTheme.cardBackground.opacity(configuration.isPressed ? 0.6 : 1),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                    .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
    }
}

/// 轻量辅助按钮：默认只保留次级文字，悬停/按下时才使用主题强调色和浅底。
/// 适用于“继承重点”这类低频便捷操作，不与全局主操作争夺注意力。
struct QuietActionButtonStyle: ButtonStyle {
    var height: CGFloat = 32

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isHovered ? SeqraTheme.accent : SeqraTheme.textSecondary)
            .padding(.horizontal, 10)
            .frame(height: height)
            .background(
                quietBackground(isPressed: configuration.isPressed),
                in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(SeqraMotion.press, value: configuration.isPressed)
            .animation(SeqraMotion.selection, value: isHovered)
            .onHover { isHovered = $0 }
    }

    private func quietBackground(isPressed: Bool) -> Color {
        guard isEnabled else { return .clear }
        if isPressed { return SeqraTheme.accentSoft }
        if isHovered { return SeqraTheme.accentSoft.opacity(0.72) }
        return SeqraTheme.cardBackground.opacity(0.55)
    }
}

// MARK: - Segmented control

/// 轻量分段切换：周期、数据与空间视图共用同一套几何和选中态。
/// 外层只承担分组，选中项以浅强调底表达，避免系统 segmented 的高光和厚描边。
struct SeqraSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var itemWidth: CGFloat? = nil

    init(
        _ options: [Option],
        selection: Binding<Option>,
        title: @escaping (Option) -> String,
        itemWidth: CGFloat? = nil
    ) {
        self.options = options
        _selection = selection
        self.title = title
        self.itemWidth = itemWidth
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
                        .foregroundStyle(isSelected ? SeqraTheme.textPrimary : SeqraTheme.textSecondary)
                        .frame(minWidth: itemWidth ?? 52)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 28)
                        .background(
                            isSelected ? SeqraTheme.cardBackground : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            SeqraTheme.controlFill,
            in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
        )
    }
}

// MARK: - DonutChart

/// Donut 分段。
struct DonutSegment: Equatable {
    let value: Double
    let color: Color

    init(_ value: Double, color: Color) {
        self.value = value
        self.color = color
    }
}

/// 环形占比图（空间详情任务概览：已完成绿/进行中蓝/待处理黄，中心总任务数）（spec §2.5-5）。
/// 全部为 0 时只显示轨道环。SwiftUI 原生绘制，无第三方依赖。
struct DonutChart<Center: View>: View {
    let segments: [DonutSegment]
    var size: CGFloat = 88
    var lineWidth: CGFloat = 10
    @ViewBuilder var center: () -> Center

    init(
        segments: [DonutSegment],
        size: CGFloat = 88,
        lineWidth: CGFloat = 10,
        @ViewBuilder center: @escaping () -> Center
    ) {
        self.segments = segments
        self.size = size
        self.lineWidth = lineWidth
        self.center = center
    }

    var body: some View {
        let total = segments.map(\.value).reduce(0, +)
        return ZStack {
            Circle()
                .stroke(SeqraTheme.progressTrack, lineWidth: lineWidth)
            if total > 0 {
                ringSegments(total: total)
            }
            center()
        }
        .frame(width: size, height: size)
    }

    private func ringSegments(total: Double) -> some View {
        let ranges = segmentRanges(total: total)
        return ForEach(Array(ranges.enumerated()), id: \.offset) { _, item in
            Circle()
                .trim(from: item.start, to: item.end)
                .stroke(item.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))
        }
    }

    private func segmentRanges(total: Double) -> [(start: CGFloat, end: CGFloat, color: Color)] {
        var cumulative = 0.0
        return segments.map { segment in
            let start = cumulative / total
            cumulative += segment.value
            return (start, cumulative / total, segment.color)
        }
    }
}

extension DonutChart where Center == EmptyView {
    init(segments: [DonutSegment], size: CGFloat = 88, lineWidth: CGFloat = 10) {
        self.init(segments: segments, size: size, lineWidth: lineWidth) { EmptyView() }
    }
}

// MARK: - EmptyStateView

/// 空态：textTertiary 图标 + 11 号说明文字，居中（spec §1.4）。
struct EmptyStateView: View {
    let icon: String
    let text: String
    /// 可选补充说明（11 tertiary）。
    var detail: String? = nil

    var body: some View {
        VStack(spacing: SeqraTheme.spacing8) {
            LucideIcon(symbol: icon, size: 28)
                .foregroundStyle(SeqraTheme.textTertiary)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(SeqraTheme.textTertiary)
            if let detail {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(SeqraTheme.textTertiary.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - FlowLayout

/// 横向流式布局（标签 chips 换行用）。macOS 13+ Layout 协议。
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var rowSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rows: [CGFloat] = [0] // 每行高度
        var currentX: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxWidth {
                currentX = 0
                rows.append(0)
            }
            currentX += size.width + spacing
            maxX = max(maxX, currentX - spacing)
            rows[rows.count - 1] = max(rows[rows.count - 1], size.height)
        }

        let height = rows.reduce(0, +) + rowSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: min(maxX, maxWidth), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX, currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + rowSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 周期导航

/// 今日、周期与数据页共用的前后切换按钮；保持周期页既有的圆角矩形控件语言。
struct CycleNavigationButton: View {
    let systemName: String
    let accessibilityTitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LucideIcon(symbol: systemName, size: 11)
                .foregroundStyle(SeqraTheme.textSecondary)
                .frame(width: 26, height: 26)
                .background(SeqraTheme.cardBackground, in: RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
                .overlay(
                    RoundedRectangle(cornerRadius: SeqraTheme.radiusControl)
                        .strokeBorder(SeqraTheme.cardBorder, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: SeqraTheme.radiusControl))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityTitle)
    }
}

/// 三个时间页面共用的完整周期导航：固定按钮轨道与文本槽位，日期长度变化不会推动箭头。
struct PeriodNavigationControl: View {
    let title: String
    let isCurrent: Bool
    let previous: () -> Void
    let next: () -> Void
    let returnToCurrent: () -> Void
    let returnHelp: String

    var body: some View {
        ZStack {
            Button(action: returnToCurrent) {
                HStack(spacing: 6) {
                    LucideIcon(symbol: "calendar", size: 13)
                    Text(title)
                        .font(SeqraTheme.editorialFont(size: 13, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(isCurrent ? SeqraTheme.accentDeep : SeqraTheme.textPrimary)
                .frame(width: 360)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(returnHelp)

            HStack {
                CycleNavigationButton(systemName: "chevron.left", accessibilityTitle: "上一周期", action: previous)
                Spacer()
                CycleNavigationButton(systemName: "chevron.right", accessibilityTitle: "下一周期", action: next)
            }
            .frame(width: 432)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 滚动条弱化（v2-10）

extension View {
    /// 默认隐藏 overlay 滚动条；真实滚动时显示，停止操作两秒后由活动控制器淡出。
    func seqraPlainScroll() -> some View {
        scrollIndicators(.automatic)
            .background(SeqraScrollAppearanceConfigurator())
    }

}

/// SwiftUI 的 `.scrollIndicators` 无法稳定控制 macOS 实际呈现的滑块，
/// 因此直接替换纵/横 `NSScroller` 的绘制。
private struct SeqraScrollAppearanceConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        SeqraScrollProbeView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        SeqraScrollAppearance.apply(from: nsView)
    }
}

private final class SeqraScrollProbeView: NSView {
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        SeqraScrollAppearance.apply(from: self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        SeqraScrollAppearance.apply(from: self)
    }
}

@MainActor
enum SeqraScrollAppearance {
    /// SwiftUI 会在导航、缩放和内容刷新后延迟重建内部的 NSScrollView。
    /// 每个窗口保持一个监听器，合并连续更新后替换后来加入的系统滑块。
    private static var monitors: [ObjectIdentifier: SeqraScrollAppearanceMonitor] = [:]
    #if DEBUG
    static var viewVisitObserverForTesting: ((NSView) -> Void)?
    #endif
    /// 每个实际滚动容器持有一个活动控制器，统一处理“滚动显示、停顿隐藏”。
    private static var activityControllers: [ObjectIdentifier: SeqraScrollActivityController] = [:]
    static func apply(from view: NSView) {
        DispatchQueue.main.async {
            var candidate: NSView? = view
            while let current = candidate {
                if let scrollView = current as? NSScrollView {
                    configure(scrollView)
                    return
                }
                candidate = current.superview
            }
        }
    }

    static func apply(to window: NSWindow) {
        installMonitor(on: window)
        configureDescendants(of: window.contentView)
    }

    private static func installMonitor(on window: NSWindow) {
        monitors = monitors.filter { $0.value.window != nil }
        let identifier = ObjectIdentifier(window)
        guard monitors[identifier] == nil else { return }

        monitors[identifier] = SeqraScrollAppearanceMonitor(window: window)
    }

    private static func configureDescendants(of view: NSView?) {
        guard let view else { return }
        #if DEBUG
        viewVisitObserverForTesting?(view)
        #endif
        if let scrollView = view as? NSScrollView {
            configure(scrollView)
        }
        view.subviews.forEach { configureDescendants(of: $0) }
    }

    private static func configure(_ scrollView: NSScrollView) {
        // overlay 不占据内容宽度，避免滚动条出现时改变页面右侧对齐线。
        if scrollView.scrollerStyle != .overlay {
            scrollView.scrollerStyle = .overlay
        }
        if !(scrollView.verticalScroller is SeqraLightScroller) {
            scrollView.verticalScroller = SeqraLightScroller()
        }
        if !(scrollView.horizontalScroller is SeqraLightScroller) {
            scrollView.horizontalScroller = SeqraLightScroller()
        }
        // 可见性完全交给活动控制器；关闭 AppKit 自己的持久/渐隐状态，避免两套逻辑竞争。
        if scrollView.autohidesScrollers {
            scrollView.autohidesScrollers = false
        }

        activityControllers = activityControllers.filter { $0.value.scrollView != nil }
        let identifier = ObjectIdentifier(scrollView)
        let controller: SeqraScrollActivityController
        if let existing = activityControllers[identifier] {
            controller = existing
        } else {
            controller = SeqraScrollActivityController(scrollView: scrollView)
            activityControllers[identifier] = controller
        }
        controller.syncScrollerVisibility()
    }
}

/// 监听 SwiftUI 在运行期加入的 AppKit 容器，避免初次扫描之后又出现默认粗滚动条。
@MainActor
private final class SeqraScrollAppearanceMonitor {
    weak var window: NSWindow?
    nonisolated(unsafe) private var windowUpdateObserver: NSObjectProtocol?
    private var pendingScan: Task<Void, Never>?

    init(window: NSWindow) {
        self.window = window

        windowUpdateObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didUpdateNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.scheduleScan() }
        }
    }

    private func scheduleScan() {
        guard pendingScan == nil else { return }
        pendingScan = Task { @MainActor [weak self] in
            // A fixed window caps continuous updates at ten scans per second;
            // later notifications do not postpone the scan or lose new subviews.
            do { try await Task.sleep(for: .milliseconds(100)) }
            catch { return } // Cancellation means this window no longer needs a scan.
            guard let self else { return }
            self.pendingScan = nil
            guard let window = self.window else { return }
            SeqraScrollAppearance.apply(to: window)
        }
    }

    deinit {
        pendingScan?.cancel()
        if let windowUpdateObserver {
            NotificationCenter.default.removeObserver(windowUpdateObserver)
        }
    }
}

/// 监听实际内容位移与 live scroll 通知；每次活动都会重置两秒隐藏计时。
@MainActor
private final class SeqraScrollActivityController {
    weak var scrollView: NSScrollView?

    private var isScrollerVisible = false
    private var lastContentOrigin: NSPoint
    private var hideTask: Task<Void, Never>?
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(scrollView: NSScrollView) {
        self.scrollView = scrollView
        lastContentOrigin = scrollView.contentView.bounds.origin

        let center = NotificationCenter.default
        scrollView.contentView.postsBoundsChangedNotifications = true
        observers = [
            center.addObserver(
                forName: NSScrollView.willStartLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.revealAndScheduleHide() }
            },
            center.addObserver(
                forName: NSScrollView.didLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.revealAndScheduleHide() }
            },
            center.addObserver(
                forName: NSScrollView.didEndLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.scheduleHide() }
            },
            center.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.contentBoundsDidChange() }
            }
        ]

        syncScrollerVisibility()
    }

    func syncScrollerVisibility() {
        guard let scrollView else { return }
        [scrollView.verticalScroller, scrollView.horizontalScroller]
            .compactMap { $0 as? SeqraLightScroller }
            .forEach { scroller in
                guard scroller.isActivityVisible != isScrollerVisible else { return }
                scroller.setActivityVisible(isScrollerVisible, animated: false)
            }
    }

    private func contentBoundsDidChange() {
        guard let scrollView else { return }
        let newOrigin = scrollView.contentView.bounds.origin
        guard newOrigin != lastContentOrigin else { return }
        lastContentOrigin = newOrigin
        // Layout, focus restoration and programmatic scrolling also change bounds.
        // Only native live-scroll notifications reveal the scroller.
        // Keep tracking the origin without treating a card click as scrolling.
    }

    private func revealAndScheduleHide() {
        hideTask?.cancel()
        setScrollerVisible(true, animated: true)
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.setScrollerVisible(false, animated: true)
        }
    }

    private func setScrollerVisible(_ visible: Bool, animated: Bool) {
        guard isScrollerVisible != visible else { return }
        isScrollerVisible = visible
        guard let scrollView else { return }
        [scrollView.verticalScroller, scrollView.horizontalScroller]
            .compactMap { $0 as? SeqraLightScroller }
            .forEach { $0.setActivityVisible(visible, animated: animated) }
    }

    deinit {
        hideTask?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}

/// 无轨道、细圆角的原生滚动滑块，纵向与横向共用同一绘制逻辑。
final class SeqraLightScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override var isOpaque: Bool { false }
    private(set) var isActivityVisible = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        alphaValue = 0
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        alphaValue = 0
    }

    func setActivityVisible(_ visible: Bool, animated: Bool) {
        guard isActivityVisible != visible else { return }
        isActivityVisible = visible
        needsDisplay = true
        let targetAlpha: CGFloat = visible ? 1 : 0
        let shouldAnimate = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        guard shouldAnimate else {
            alphaValue = targetAlpha
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            animator().alphaValue = targetAlpha
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isActivityVisible else { return nil }
        return super.hitTest(point)
    }

    // AppKit requires parts-based drawing for custom overlay scrollers.
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        guard isActivityVisible else { return }
        let knob = rect(for: .knob)
        guard !knob.isEmpty else { return }

        let isVertical = bounds.height > bounds.width
        let shortSide: CGFloat = 3
        let inset: CGFloat = 2
        let visibleKnob: NSRect
        if isVertical {
            visibleKnob = NSRect(
                x: knob.midX - shortSide / 2,
                y: knob.minY + inset,
                width: shortSide,
                height: max(0, knob.height - inset * 2)
            )
        } else {
            visibleKnob = NSRect(
                x: knob.minX + inset,
                y: knob.midY - shortSide / 2,
                width: max(0, knob.width - inset * 2),
                height: shortSide
            )
        }

        NSColor.labelColor.withAlphaComponent(0.30).setFill()
        NSBezierPath(
            roundedRect: visibleKnob,
            xRadius: shortSide / 2,
            yRadius: shortSide / 2
        ).fill()
    }
}

// MARK: - Color Hex String

extension Color {
    /// "#RRGGBB" / "RRGGBB" 十六进制字符串取色；非法输入返回 nil。
    init?(hexString: String) {
        var value = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else {
            return nil
        }
        self = .hex(rgb)
    }
}
