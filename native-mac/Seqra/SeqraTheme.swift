import SwiftUI
import AppKit

enum SeqraTheme {
    static let appBackground = adaptive(light: NSColor.sRGB(0.953, 0.973, 0.969), dark: NSColor.sRGB(0.0356, 0.0434, 0.0473))
    static let sidebarBackground = adaptive(light: NSColor.sRGB(0.929, 0.961, 0.957), dark: NSColor.sRGB(0.0874, 0.1058, 0.1132))
    static let panelBackground = adaptive(light: NSColor.sRGB(0.984, 0.992, 0.988), dark: NSColor.sRGB(0.0874, 0.1058, 0.1132))
    static let summaryBackground = adaptive(light: NSColor.sRGB(0.910, 0.949, 0.945), dark: NSColor.sRGB(0.1325, 0.1611, 0.1692))
    static let metricBackground = adaptive(light: NSColor.sRGB(0.910, 0.949, 0.945), dark: NSColor.sRGB(0.1325, 0.1611, 0.1692))
    static let canvasBackground = adaptive(light: NSColor.sRGB(0.953, 0.973, 0.969), dark: NSColor.sRGB(0.0356, 0.0434, 0.0473))
    static let canvasToolbarBackground = adaptive(light: NSColor.sRGB(0.973, 0.984, 0.980, alpha: 0.94), dark: NSColor.sRGB(0.0874, 0.1058, 0.1132, alpha: 0.94))

    static let accent = adaptive(light: NSColor(red: 0.16, green: 0.42, blue: 0.84, alpha: 1), dark: NSColor.sRGB(0, 0.3731, 0.3521))
    static let text = adaptive(light: NSColor(red: 0.20, green: 0.22, blue: 0.24, alpha: 1), dark: NSColor.sRGB(0.9774, 0.9848, 0.9848))
    static let secondaryText = adaptive(light: NSColor.sRGB(0.420, 0.502, 0.502), dark: NSColor.sRGB(0.6124, 0.6586, 0.6702))
    static let fieldBackground = adaptive(light: NSColor.sRGB(0.984, 0.992, 0.988, alpha: 0.86), dark: NSColor.white.withAlphaComponent(0.08))
    static let fieldStroke = adaptive(light: NSColor.sRGB(0.792, 0.855, 0.847), dark: NSColor.white.withAlphaComponent(0.15))
    static let divider = adaptive(light: NSColor.sRGB(0.745, 0.820, 0.812, alpha: 0.62), dark: NSColor.white.withAlphaComponent(0.10))
    static let controlFill = adaptive(light: NSColor.sRGB(0.973, 0.984, 0.980, alpha: 0.72), dark: NSColor.white.withAlphaComponent(0.10))
    static let controlCapsuleFill = adaptive(light: NSColor.sRGB(0.973, 0.984, 0.980, alpha: 0.58), dark: NSColor.white.withAlphaComponent(0.08))
    static let controlStroke = adaptive(light: NSColor.sRGB(0.792, 0.855, 0.847), dark: NSColor.white.withAlphaComponent(0.13))
    static let noteStroke = adaptive(light: NSColor.black.withAlphaComponent(0.10), dark: NSColor.black.withAlphaComponent(0.16))
    static let cardInnerFill = Color.white.opacity(0.58)
    static let cardInnerStroke = Color.white.opacity(0.52)
    static let darkTaskCardGlassBase = Color.white.opacity(0.12)
    static let lightTaskCardGlassBase = Color.white.opacity(0.56)
    static let darkTaskCardTintOpacity = 0.28
    static let lightTaskCardTintOpacity = 0.21
    static let darkTaskCardWashOpacity = 0.04
    static let lightTaskCardWashOpacity = 0.18
    static let darkTaskCardStroke = Color.white.opacity(0.20)
    static let lightTaskCardStroke = Color.white.opacity(0.92)
    static let darkTaskCardFieldFill = Color.white.opacity(0.12)
    static let darkTaskCardFieldStroke = Color.white.opacity(0.16)
    static let lightTaskCardFieldFill = Color.white.opacity(0.44)
    static let lightTaskCardFieldStroke = Color.white.opacity(0.86)
    static let darkTaskCardNoteFill = Color(red: 0.0874, green: 0.1058, blue: 0.1132).opacity(0.62)
    static let darkTaskCardNoteStroke = Color.white.opacity(0.105)
    static let lightTaskCardNoteFill = Color.white.opacity(0.46)
    static let lightTaskCardNoteStroke = Color.black.opacity(0.12)
    static let darkTaskCardText = Color(red: 0.93, green: 0.955, blue: 0.98)
    static let darkTaskCardSecondaryText = Color(red: 0.67, green: 0.715, blue: 0.77)

    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
                return dark
            }
            return light
        })
    }
}

private extension NSColor {
    static func sRGB(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}
