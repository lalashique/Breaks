//
//  PopoverTheme.swift
//  Breaks
//
//  The popover's colour themes. To add one, add a case and its palette; the
//  picker, Match system and the background pick it up from there.
//

import SwiftUI
import AppKit

enum PopoverTheme: String, CaseIterable, Identifiable {
    case ember, midnight, forest, mono, black, light

    struct Palette {
        let base: Color
        let focus: Color
        let flow: Color
        let shortBreak: Color
        let longBreak: Color
        /// How strongly the phase colour warms the background. 0 is flat.
        var glow: Double = 1
        var isDark = true
    }

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme { palette.isDark ? .dark : .light }

    var palette: Palette {
        switch self {
        case .ember:    return Self.emberPalette
        case .midnight: return Self.midnightPalette
        case .forest:   return Self.forestPalette
        case .mono:     return Self.monoPalette
        case .black:    return Self.blackPalette
        case .light:    return Self.lightPalette
        }
    }

    private static let emberPalette = Palette(
        base: Color(red: 0.055, green: 0.05, blue: 0.05),
        focus: Color(rgb: 0xEC6A5E),
        flow: Color(red: 0.69, green: 0.56, blue: 0.95),
        shortBreak: Color(red: 0.36, green: 0.76, blue: 0.66),
        longBreak: Color(red: 0.45, green: 0.62, blue: 0.95))
    private static let midnightPalette = Palette(
        base: Color(rgb: 0x090E1C), focus: Color(rgb: 0x6FA8FF), flow: Color(rgb: 0xB79CFF),
        shortBreak: Color(rgb: 0x5FD0C5), longBreak: Color(rgb: 0x9A9CF8))
    private static let forestPalette = Palette(
        base: Color(rgb: 0x0A120D), focus: Color(rgb: 0x7CCB86), flow: Color(rgb: 0xE8B65A),
        shortBreak: Color(rgb: 0x63CFC6), longBreak: Color(rgb: 0x7FB0F0))
    private static let monoPalette = Palette(
        base: Color(rgb: 0x161618), focus: Color(rgb: 0xE8E8EA), flow: Color(rgb: 0xC4C4C8),
        shortBreak: Color(rgb: 0xA9A9AE), longBreak: Color(rgb: 0x98989E), glow: 0.35)
    private static let blackPalette = Palette(
        base: .black, focus: emberPalette.focus, flow: emberPalette.flow,
        shortBreak: emberPalette.shortBreak, longBreak: emberPalette.longBreak, glow: 0)
    private static let lightPalette = Palette(
        base: Color(rgb: 0xFAF6F1), focus: Color(rgb: 0xAF3325), flow: Color(rgb: 0x6B3FC2),
        shortBreak: Color(rgb: 0x0F6B5C), longBreak: Color(rgb: 0x2A57B8), glow: 0.55, isDark: false)

    func color(for mode: BreakTimer.Mode) -> Color {
        switch mode {
        case .work: return palette.focus
        case .flow: return palette.flow
        case .shortBreak: return palette.shortBreak
        case .longBreak: return palette.longBreak
        }
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }

    /// White on dark themes, near-black on light ones. Use it, with an opacity,
    /// for cards, dividers and dots instead of a fixed white.
    static let ink = dynamic(light: NSColor(srgbRed: 0.10, green: 0.08, blue: 0.07, alpha: 1), dark: .white)
    /// Text or icons on top of solid `ink`.
    static let onInk = dynamic(light: .white, dark: NSColor(srgbRed: 0.04, green: 0.04, blue: 0.04, alpha: 1))

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}
