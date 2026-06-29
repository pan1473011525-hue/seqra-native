import SwiftUI

enum SeqraMotion {
    static var selection: Animation? {
        guard !AppSettings.reduceMotion else { return .easeOut(duration: 0.08) }
        return .interactiveSpring(
            response: 0.30,
            dampingFraction: 0.90,
            blendDuration: 0.06
        )
    }

    static var press: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.06) : .easeOut(duration: 0.14) }
    static var hover: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.06) : .easeOut(duration: 0.16) }
    static var reveal: Animation? { AppSettings.reduceMotion ? .easeOut(duration: 0.06) : .easeOut(duration: 0.18) }
    static var actionRevealDelay: TimeInterval { AppSettings.reduceMotion ? 0.06 : 0.22 }
    static var grid: Animation? {
        guard !AppSettings.reduceMotion else { return .easeOut(duration: 0.08) }
        return .interactiveSpring(
            response: 0.34,
            dampingFraction: 0.88,
            blendDuration: 0.08
        )
    }
}

private struct MotionHoverLiftModifier: ViewModifier {
    var isEnabled = true
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    func body(content: Content) -> some View {
        let reduced = AppSettings.reduceMotion
        let isLifted = isEnabled && isHovering && !reduced

        content
            .overlay {
                hoverLightOverlay(isLifted: isLifted)
            }
            .shadow(
                color: .black.opacity(isLifted ? shadowOpacity : 0),
                radius: isLifted ? 6 : 0,
                x: 0,
                y: isLifted ? 3 : 0
            )
            .zIndex(isLifted ? 1 : 0)
            .onHover { hovering in
                withAnimation(SeqraMotion.hover) {
                    isHovering = hovering
                }
            }
    }

    @ViewBuilder
    private func hoverLightOverlay(isLifted: Bool) -> some View {
        if isLifted {
            RoundedRectangle(cornerRadius: 10)
                .fill(lightColor.opacity(washOpacity))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(lightColor.opacity(strokeOpacity), lineWidth: 1)
                )
                .padding(-1)
                .allowsHitTesting(false)
        }
    }

    private var lightColor: Color {
        colorScheme == .dark
            ? Color.white
            : Color(red: 0.62, green: 0.69, blue: 0.76)
    }

    private var washOpacity: CGFloat {
        colorScheme == .dark ? 0.045 : 0.012
    }

    private var strokeOpacity: CGFloat {
        colorScheme == .dark ? 0.14 : 0.08
    }

    private var shadowOpacity: CGFloat {
        colorScheme == .dark ? 0.08 : 0.045
    }
}

extension View {
    func motionHoverLift(isEnabled: Bool = true) -> some View {
        modifier(MotionHoverLiftModifier(isEnabled: isEnabled))
    }
}
