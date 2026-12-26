//
//  TimerPopover.swift
//  Breaks
//
//  Root popover view — routes between onboarding, stats, settings, and timer.
//

import SwiftUI

struct TimerPopover: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var settings: TimerSettings
    @State private var showingStats = false
    @State private var showingTasks = false

    private enum Page: Hashable { case onboarding, stats, tasks, timer }
    private var currentPage: Page {
        if !settings.hasCompletedOnboarding { return .onboarding }
        if showingStats { return .stats }
        if showingTasks { return .tasks }
        return .timer
    }

    var body: some View {
        ZStack {
            switch currentPage {
            case .onboarding:
                OnboardingView(settings: settings, journal: timer.journal, profiles: timer.profiles, notes: timer.notes)
                    .transition(pageTransition(forward: true))
            case .stats:
                StatsView(history: timer.history, journal: timer.journal, settings: settings, projects: timer.projects, showing: $showingStats)
                    .transition(pageTransition(forward: false))
            case .tasks:
                TasksView(timer: timer, tasks: timer.tasks, projects: timer.projects,
                          accentColor: settings.accentColor, showing: $showingTasks)
                    .transition(pageTransition(forward: false))
            case .timer:
                TimerContent(timer: timer,
                             journal: timer.journal,
                             settings: settings,
                             projects: timer.projects,
                             tasks: timer.tasks,
                             profiles: timer.profiles,
                             notes: timer.notes,
                             showingStats: $showingStats,
                             showingTasks: $showingTasks)
                    .transition(pageTransition(forward: false))
            }
        }
        .animation(.breaksGentle, value: currentPage)
        .frame(width: 320)
        // The gradient is opaque, so opt out of the window's vibrancy: with it,
        // text colors are blended against a material that is not visible.
        .environment(\.backgroundMaterial, nil)
        .background(ThemeBackground(palette: settings.theme.palette, tint: settings.phaseColor(for: timer.mode)).ignoresSafeArea())
        .tint(settings.accentColor)
        .animationsEnabled(settings.animationsEnabled)
        // The theme decides light or dark, not the Mac. preferredColorScheme only asks
        // the window, and the menu bar window ignores it.
        .environment(\.colorScheme, settings.theme.colorScheme)
        .onAppear {
            PopoverPresence.isOpen = true
            timer.notes.flush()
        }
        .onDisappear {
            PopoverPresence.isOpen = false
        }
    }

    private func pageTransition(forward: Bool) -> AnyTransition {
        let edge: Edge = forward ? .trailing : .leading
        return .asymmetric(
            insertion: .move(edge: edge).combined(with: .opacity),
            removal: .move(edge: edge == .trailing ? .leading : .trailing).combined(with: .opacity)
        )
    }
}
