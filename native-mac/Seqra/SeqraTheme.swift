import SwiftUI
import AppKit

enum SeqraTheme {
    static let appBackground = adaptive(light: NSColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1), dark: NSColor(red: 0.07, green: 0.095, blue: 0.13, alpha: 1))
    static let sidebarBackground = adaptive(light: NSColor(red: 0.93, green: 0.93, blue: 0.91, alpha: 1), dark: NSColor(red: 0.105, green: 0.13, blue: 0.16, alpha: 1))
    static let panelBackground = adaptive(light: NSColor.white, dark: NSColor(red: 0.13, green: 0.16, blue: 0.20, alpha: 1))
    static let summaryBackground = adaptive(light: NSColor(red: 0.92, green: 0.94, blue: 0.99, alpha: 1), dark: NSColor(red: 0.09, green: 0.16, blue: 0.27, alpha: 1))
    static let metricBackground = adaptive(light: NSColor(red: 0.94, green: 0.94, blue: 0.92, alpha: 1), dark: NSColor(red: 0.16, green: 0.18, blue: 0.21, alpha: 1))
    static let canvasBackground = adaptive(light: NSColor(red: 0.96, green: 0.96, blue: 0.94, alpha: 1), dark: NSColor(red: 0.075, green: 0.095, blue: 0.125, alpha: 1))
    static let canvasToolbarBackground = adaptive(light: NSColor(red: 0.95, green: 0.95, blue: 0.93, alpha: 0.92), dark: NSColor(red: 0.12, green: 0.145, blue: 0.175, alpha: 0.94))

    static let text = adaptive(light: NSColor(red: 0.20, green: 0.22, blue: 0.24, alpha: 1), dark: NSColor(red: 0.91, green: 0.94, blue: 0.97, alpha: 1))
    static let secondaryText = adaptive(light: NSColor.secondaryLabelColor, dark: NSColor(red: 0.64, green: 0.69, blue: 0.74, alpha: 1))
    static let fieldBackground = adaptive(light: NSColor(white: 1, alpha: 0.82), dark: NSColor(red: 0.06, green: 0.09, blue: 0.12, alpha: 0.68))
    static let fieldStroke = adaptive(light: NSColor.black.withAlphaComponent(0.12), dark: NSColor.white.withAlphaComponent(0.12))
    static let divider = adaptive(light: NSColor.black.withAlphaComponent(0.10), dark: NSColor.white.withAlphaComponent(0.10))
    static let controlFill = adaptive(light: NSColor.white.withAlphaComponent(0.58), dark: NSColor.white.withAlphaComponent(0.10))
    static let controlCapsuleFill = adaptive(light: NSColor.white.withAlphaComponent(0.46), dark: NSColor.white.withAlphaComponent(0.08))
    static let controlStroke = adaptive(light: NSColor.white.withAlphaComponent(0.55), dark: NSColor.white.withAlphaComponent(0.13))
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
    static let darkTaskCardNoteFill = Color(red: 0.075, green: 0.095, blue: 0.125).opacity(0.62)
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
