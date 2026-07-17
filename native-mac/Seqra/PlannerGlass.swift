import SwiftUI

@MainActor
enum PlannerGlass {
    static var accent: Color { SeqraTheme.accent }
    static var text: Color { SeqraTheme.text }
    static var accentMaterial: Color { accent.opacity(0.92) }
}
