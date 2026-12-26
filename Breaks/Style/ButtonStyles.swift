import SwiftUI
import AppKit

struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct HapticPrimaryButtonStyle: ButtonStyle {
    var tint: Color = .ink
    var foreground: Color = .onInk
    var pulse: Bool = false
    @State private var pulsing = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 14)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background(
                Capsule()
                    .fill(tint)
                    .shadow(color: .black.opacity(configuration.isPressed ? 0.45 : 0.28),
                            radius: configuration.isPressed ? 10 : 6,
                            y: configuration.isPressed ? 3 : 2)
            )
            .foregroundStyle(foreground)
            .scaleEffect(configuration.isPressed ? 0.92 : (pulsing ? 1.04 : 1.0))
            .animation(.spring(response: 0.18, dampingFraction: 0.55), value: configuration.isPressed)
            .animation(.spring(response: 0.32, dampingFraction: 0.62), value: pulsing)
            .onChange(of: configuration.isPressed) { pressed in
                if !pressed {
                    pulsing = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { pulsing = false }
                }
            }
    }
}

/// Quiet circular button flanking the primary control.
struct RoundIconButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(hovering ? .primary : .secondary)
            .frame(width: 42, height: 42)
            .background(Circle().fill(Color.ink.opacity(hovering ? 0.10 : 0.05)))
            .overlay(Circle().strokeBorder(Color.ink.opacity(0.08), lineWidth: 1))
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
            .animation(.breaksQuick, value: configuration.isPressed)
    }
}

struct ToolbarIconStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 30, height: 30)
            .background(
                Circle()
                    .fill(Color.ink.opacity(hovering ? 0.14 : 0.05))
            )
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
