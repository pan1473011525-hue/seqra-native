import SwiftUI

enum SeqraMotion {
    static let selection = Animation.interactiveSpring(
        response: 0.30,
        dampingFraction: 0.90,
        blendDuration: 0.06
    )

    static let press = Animation.easeOut(duration: 0.14)
    static let hover = Animation.easeOut(duration: 0.16)
    static let reveal = Animation.easeOut(duration: 0.18)
    static let actionRevealDelay: TimeInterval = 0.22
    static let grid = Animation.interactiveSpring(
        response: 0.34,
        dampingFraction: 0.88,
        blendDuration: 0.08
    )
}

private struct MotionHoverLiftModifier: ViewModifier {
    var isEnabled = true
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isEnabled && isHovering ? 1.006 : 1)
            .shadow(
                color: .black.opacity(isEnabled && isHovering ? 0.075 : 0),
                radius: isEnabled && isHovering ? 5 : 0,
                x: 0,
                y: isEnabled && isHovering ? 3 : 0
            )
            .onHover { hovering in
                withAnimation(SeqraMotion.hover) {
                    isHovering = hovering
                }
            }
    }
}

extension View {
    func motionHoverLift(isEnabled: Bool = true) -> some View {
        modifier(MotionHoverLiftModifier(isEnabled: isEnabled))
    }
}
