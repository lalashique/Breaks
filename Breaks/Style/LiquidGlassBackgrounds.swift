import SwiftUI

extension View {
    /// Flat low-opacity card background that reads cleanly on top of the
    /// popover gradient.
    func glassCard(tint: Color = .clear, cornerRadius: CGFloat = 8) -> some View {
        self.background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(tint == .clear ? Color.secondary.opacity(0.08) : tint.opacity(0.10))
        )
    }
}

/// Dark backdrop warmed by the current phase colour. A static, opaque gradient
/// so it costs nothing to keep on screen, unlike a live blur or glass effect.
struct PhaseGradientBackground: ViewModifier {
    let tint: Color

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                Color.popoverBase
                LinearGradient(
                    stops: [
                        .init(color: tint.opacity(0.03), location: 0),
                        .init(color: tint.opacity(0.22), location: 0.62),
                        .init(color: tint.opacity(0.10), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .ignoresSafeArea()
        }
    }
}
