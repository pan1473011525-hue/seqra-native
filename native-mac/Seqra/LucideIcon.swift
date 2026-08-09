import AppKit
import SwiftUI

/// Mac 界面的统一图标入口。
///
/// 图标源自项目已锁定的 Lucide 0.468.0，作为本地 SVG 随 App 打包；第一次使用时
/// 解析并缓存，之后只复用 NSImage。`symbol` 仍接受既有的 SF Symbol 名称，保证已
/// 存储在 SQLite 的空间图标无需迁移即可继续显示。
@MainActor
struct LucideIcon: View {
    let symbol: String
    var size: CGFloat = 15

    init(symbol: String, size: CGFloat = 15) {
        self.symbol = symbol
        self.size = size
    }

    var body: some View {
        if let step = Self.stepNumber(for: symbol) {
            ZStack {
                icon(named: "circle")
                Text(step)
                    .font(.system(size: size * 0.52, weight: .semibold, design: .rounded))
                    .offset(y: -0.25)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        } else if let image = LucideIconResource.image(named: Self.resourceName(for: symbol)) {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Color.clear
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func icon(named name: String) -> some View {
        if let image = LucideIconResource.image(named: name) {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        }
    }

    private static func stepNumber(for symbol: String) -> String? {
        switch symbol {
        case "1.circle": return "1"
        case "2.circle": return "2"
        case "3.circle": return "3"
        default: return nil
        }
    }

    /// 兼容旧 SF Symbol 标识；新增调用应使用 Lucide 的 kebab-case 图标名。
    static func resourceName(for symbol: String) -> String {
        let aliases: [String: String] = [
            "archivebox": "archive",
            "arrow.clockwise": "refresh-cw",
            "arrow.down": "arrow-down",
            "arrow.triangle.2.circlepath": "refresh-cw",
            "arrow.triangle.branch": "git-branch",
            "arrow.up": "arrow-up",
            "bolt": "zap",
            "bolt.fill": "zap",
            "book": "book-open",
            "bulb": "lightbulb",
            "building.2": "building-2",
            "calendar.badge.plus": "calendar-plus",
            "chart.bar": "chart-bar",
            "checklist": "list-checks",
            "checkmark": "check",
            "checkmark.circle": "circle-check",
            "checkmark.circle.fill": "circle-check",
            "checkmark.shield": "shield-check",
            "chevron.down": "chevron-down",
            "chevron.left": "chevron-left",
            "chevron.right": "chevron-right",
            "chevron.up": "chevron-up",
            "chevron.up.chevron.down": "chevrons-up-down",
            "curlybraces": "braces",
            "desktopcomputer": "monitor",
            "doc.on.doc": "copy",
            "doc.plaintext": "file-text",
            "ellipsis": "more-horizontal",
            "ellipsis.circle": "circle-ellipsis",
            "file": "file-text",
            "figure.run": "person-standing",
            "folder.badge.plus": "folder-plus",
            "gearshape": "settings",
            "link.badge.minus": "link-2-off",
            "magnifyingglass": "search",
            "paintpalette": "palette",
            "pencil.and.scribble": "pencil-line",
            "pen": "pen-tool",
            "person": "user",
            "person.2": "users",
            "photo": "image",
            "play.circle": "circle-play",
            "play.fill": "play",
            "plus.square.on.square": "square-plus",
            "qrcode": "qr-code",
            "square.grid.2x2": "layout-grid",
            "square.grid.2x2.fill": "layout-grid",
            "stop.fill": "square",
            "sun.max": "sun",
            "tray": "inbox",
            "trash": "trash-2",
            "viewfinder": "scan-search",
            "wifi.slash": "wifi-off",
            "wrench.and.screwdriver": "wrench",
            "xmark": "x",
            "xmark.circle": "circle-x",
            "iphone": "smartphone"
        ]
        return aliases[symbol] ?? symbol
    }
}

/// `Label(systemImage:)` 的 Lucide 替代品。界面文字仍沿用调用处的字体、颜色与布局。
@MainActor
struct LucideLabel: View {
    let title: String
    let symbol: String
    var iconSize: CGFloat = 12

    init(_ title: String, symbol: String, iconSize: CGFloat = 12) {
        self.title = title
        self.symbol = symbol
        self.iconSize = iconSize
    }

    var body: some View {
        HStack(spacing: 5) {
            LucideIcon(symbol: symbol, size: iconSize)
            Text(title)
        }
    }
}

@MainActor
private enum LucideIconResource {
    private static var cache: [String: NSImage] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }

        guard let url = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "LucideIcons"),
              let image = NSImage(contentsOf: url) else {
            assertionFailure("Missing Lucide icon resource: \(name)")
            return nil
        }

        image.isTemplate = true
        cache[name] = image
        return image
    }
}
