//
//  ThemePicker.swift
//  Breaks
//
//  Theme choice in Settings → Appearance.
//

import SwiftUI

struct ThemeSection: View {
    @ObservedObject var settings: TimerSettings

    var body: some View {
        Section("Popover theme") {
            Toggle("Match system", isOn: $settings.matchesSystemTheme)
                .toggleStyle(.switch)
            if settings.matchesSystemTheme {
                ThemeGrid(title: "When your Mac is in light mode", selection: $settings.lightModeTheme, tint: settings.controlTint)
                ThemeGrid(title: "When your Mac is in dark mode", selection: $settings.darkModeTheme, tint: settings.controlTint)
            } else {
                ThemeGrid(title: nil, selection: $settings.singleTheme, tint: settings.controlTint)
            }
        }
    }
}

private struct ThemeGrid: View {
    let title: String?
    @Binding var selection: PopoverTheme
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(PopoverTheme.allCases) { theme in
                    Button { selection = theme } label: {
                        ThemeSwatch(theme: theme, selected: theme == selection, tint: tint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(theme.title)
                    .accessibilityAddTraits(theme == selection ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct ThemeSwatch: View {
    let theme: PopoverTheme
    let selected: Bool
    let tint: Color

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 10) {
                Circle()
                    .stroke(theme.palette.focus, lineWidth: 2)
                    .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(Color.ink.opacity(0.85)).frame(width: 30, height: 4)
                    HStack(spacing: 4) {
                        ForEach([BreakTimer.Mode.flow, .shortBreak, .longBreak], id: \.self) { mode in
                            Circle().fill(theme.color(for: mode)).frame(width: 6, height: 6)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(ThemeBackground(palette: theme.palette, tint: theme.palette.focus))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .environment(\.colorScheme, theme.colorScheme)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(selected ? tint : Color.primary.opacity(0.15), lineWidth: selected ? 2 : 1)
            )
            Text(theme.title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? .primary : .secondary)
        }
        .contentShape(Rectangle())
    }
}
