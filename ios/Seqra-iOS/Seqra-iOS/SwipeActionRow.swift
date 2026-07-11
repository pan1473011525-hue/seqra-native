import SwiftUI

// MARK: - Swipe Action Row

struct SwipeActionRow<Content: View>: View {
    let id: String
    let actionTitle: String
    let actionSystemImage: String
    let actionWidth: CGFloat = 92
    let actionGap: CGFloat = 8
    let actionVerticalInset: CGFloat = 6
    let actionCornerRadius: CGFloat = 22
    @Binding var openSwipeId: String?
    let onAction: () -> Void
    let onTapContent: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offsetX: CGFloat = 0
    @State private var gestureStartOffset: CGFloat = 0
    @State private var gestureActive = false

    private var totalRevealWidth: CGFloat { actionWidth + actionGap }
    private let swipeSpring = Animation.interactiveSpring(response: 0.34, dampingFraction: 0.90, blendDuration: 0.12)
    private let overshootMax: CGFloat = 18

    private var progress: CGFloat { min(1, max(0, -offsetX / totalRevealWidth)) }
    private var actionOpacity: CGFloat { min(1, progress * 1.3) }
    private var isOpen: Bool { offsetX <= -totalRevealWidth * 0.5 }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Independent pill action button
            actionButton
                .padding(.vertical, actionVerticalInset)
                .frame(width: actionWidth)
                .opacity(actionOpacity)
                .scaleEffect(x: min(1, offsetX < 0 ? progress * 1.15 : 0), anchor: .trailing)

            // Content
            content()
                .offset(x: offsetX)
                .onTapGesture {
                    if isOpen || openSwipeId != nil {
                        closeRow()
                        openSwipeId = nil
                    } else {
                        onTapContent()
                    }
                }
                .simultaneousGesture(swipeGesture)
        }
        .onChange(of: openSwipeId) { _, newId in
            if newId != id && offsetX != 0 {
                closeRow()
            }
        }
    }

    // MARK: - Action Button

    private var actionButton: some View {
        Button {
            closeRow()
            onAction()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: actionSystemImage)
                    .font(.system(size: 22, weight: .semibold))
                Text(actionTitle)
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: actionCornerRadius, style: .continuous)
                    .fill(Color.red)
            )
            .overlay(
                RoundedRectangle(cornerRadius: actionCornerRadius, style: .continuous)
                    .stroke(.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: Color.red.opacity(0.14), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isOpen)
    }

    // MARK: - Gesture

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .local)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 1.2 else { return }
                if !gestureActive {
                    gestureStartOffset = offsetX
                    gestureActive = true
                }
                offsetX = rubberBand(gestureStartOffset + value.translation.width)
            }
            .onEnded { value in
                gestureActive = false
                guard abs(value.translation.width) > abs(value.translation.height) * 1.2
                        || offsetX < -totalRevealWidth * 0.3 else {
                    closeRow()
                    openSwipeId = nil
                    return
                }
                let predicted = gestureStartOffset + value.predictedEndTranslation.width
                let startedOpen = gestureStartOffset <= -totalRevealWidth * 0.5
                let shouldOpen = startedOpen
                    ? (offsetX < -totalRevealWidth * 0.62 && predicted < -totalRevealWidth * 0.25)
                    : (offsetX < -totalRevealWidth * 0.42 || predicted < -totalRevealWidth * 0.65)
                withAnimation(swipeSpring) {
                    offsetX = shouldOpen ? -totalRevealWidth : 0
                    gestureStartOffset = offsetX
                }
                openSwipeId = shouldOpen ? id : nil
            }
    }

    private func closeRow() {
        withAnimation(swipeSpring) {
            offsetX = 0
            gestureStartOffset = 0
        }
    }

    private func rubberBand(_ proposed: CGFloat) -> CGFloat {
        if proposed >= 0 {
            return proposed * 0.25
        }
        if proposed >= -totalRevealWidth {
            return proposed
        }
        let extra = min(abs(proposed + totalRevealWidth), overshootMax)
        return -totalRevealWidth - extra * 0.3
    }
}
