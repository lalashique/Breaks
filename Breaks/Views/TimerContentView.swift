//
//  TimerContentView.swift
//  Breaks
//
//  Main timer page: dashboard, reflection panel, idle prompt, controls.
//

import SwiftUI
import AppKit

// MARK: - Timer View

struct TimerContent: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var journal: FocusJournal
    @ObservedObject var settings: TimerSettings
    @ObservedObject var projects: FocusProjectLibrary
    @ObservedObject var tasks: FocusTaskLibrary
    @ObservedObject var profiles: FocusProfileLibrary
    @ObservedObject var notes: DailyNoteExporter
    @Binding var showingStats: Bool
    @Binding var showingTasks: Bool
    @State private var showResetConfirm = false

    private var phaseColor: Color { settings.phaseColor(for: timer.mode) }

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .top) {
                TimerRing(timer: timer, clock: timer.clock, accentColor: phaseColor)
                    .padding(.top, 10)
                toolbar
            }

            if journal.needsCheckIn {
                MorningCheckIn(journal: journal, accentColor: settings.accentColor)
            } else {
                TodayDashboard(
                    journal: journal,
                    projects: projects,
                    tasks: tasks,
                    completed: timer.history.totalToday(),
                    accentColor: settings.accentColor,
                    openTasks: { showingTasks = true },
                    openProjectSettings: { SettingsWindowOpener.open() },
                    resetToday: { timer.resetToday() }
                )
            }

            if journal.pendingBlock != nil {
                ReflectionPanel(timer: timer, settings: settings, accentColor: settings.accentColor)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if timer.idlePrompt != nil {
                IdlePromptPanel(timer: timer, settings: settings, accentColor: settings.accentColor)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if timer.history.totalToday() >= journal.dailyGoal {
                DailyRecap(journal: journal, settings: settings, completed: timer.history.totalToday(), accentColor: settings.accentColor)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            ModeSegmentedPicker(
                selectedMode: timer.isFlowBreak ? .flow : timer.mode,
                durations: BreakTimer.Mode.allCases.map { ($0, settings.minutes(for: $0)) },
                accentColor: phaseColor
            ) { mode in
                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                    timer.setMode(mode)
                }
            }

            if timer.mode == .flow {
                FlowBudgetView(timer: timer, clock: timer.clock)
            }

            if timer.mode.isBreak {
                BreakSuggestionView(mode: timer.mode, library: timer.suggestions)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            controls

            Rectangle()
                .fill(Color.ink.opacity(0.08))
                .frame(height: 0.5)
                .padding(.top, 2)

            NoteSavingStatus(profiles: profiles, notes: notes)
            UpdateNotice()

            if showResetConfirm {
                HStack(spacing: 8) {
                    Text("Reset today's blocks, focus, and cycle?")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Cancel") {
                        withAnimation(.breaksQuick) {
                            showResetConfirm = false
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    Button("Reset") {
                        timer.resetToday()
                        withAnimation(.breaksQuick) {
                            showResetConfirm = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(.red)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                HStack(spacing: 12) {
                    FooterLink(title: "Reset day", systemImage: "arrow.counterclockwise") {
                        withAnimation(.breaksQuick) {
                            showResetConfirm = true
                        }
                    }
                    Spacer()
                    if !profiles.profiles.isEmpty {
                        ProfileMenu(timer: timer, profiles: profiles)
                        Spacer()
                    }
                    FooterLink(title: "Quit", systemImage: "power") {
                        NSApp.terminate(nil)
                    }
                    .keyboardShortcut("q")
                }
                .transition(.opacity)
            }
        }
        .padding(16)
        .tint(settings.accentColor)
        .animation(.breaksDefault, value: timer.idlePrompt?.id)
        .animation(.breaksDefault, value: journal.pendingBlock?.id)
        .animation(.breaksDefault, value: timer.history.totalToday() >= journal.dailyGoal)
        .animation(.easeInOut(duration: 0.25), value: timer.mode)
    }

    private var toolbar: some View {
        HStack {
            Button { showingStats = true } label: {
                Image(systemName: "chart.bar")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(ToolbarIconStyle())
            .help("Statistics")
            .accessibilityLabel("Statistics")
            Button { showingTasks = true } label: {
                Image(systemName: "checklist")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(ToolbarIconStyle())
            .help("Tasks")
            .accessibilityLabel("Tasks")
            Spacer()
            settingsButton
                .buttonStyle(ToolbarIconStyle())
                .help("Settings")
                .keyboardShortcut(",", modifiers: [.command])
        }
    }

    @ViewBuilder
    private var settingsButton: some View {
        let icon = Image(systemName: "gearshape")
            .foregroundStyle(.secondary)
            .font(.system(size: 13, weight: .medium))
        if #available(macOS 14.0, *) {
            SettingsLink { icon }
        } else {
            Button { SettingsWindowOpener.open() } label: { icon }
        }
    }

    private var controls: some View {
        HStack(spacing: 22) {
            Button { timer.reset() } label: {
                Image(systemName: "arrow.counterclockwise")
            }
            .keyboardShortcut("r", modifiers: [])
            .help("Reset")
            .accessibilityLabel("Reset")
            .buttonStyle(RoundIconButtonStyle())

            Button { timer.isRunning ? timer.pause() : timer.start() } label: {
                Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(height: 18)
            }
            .keyboardShortcut(.space, modifiers: [])
            .disabled(!timer.isRunning && !timer.canStart)
            .help(timer.isRunning ? "Pause" : startButtonTitle)
            .accessibilityLabel(timer.isRunning ? "Pause" : startButtonTitle)
            .buttonStyle(HapticPrimaryButtonStyle())
            .frame(width: 84)
            .animation(.spring(response: 0.32, dampingFraction: 0.78), value: timer.isRunning)

            if timer.mode == .flow {
                FlowBreakButton(timer: timer, clock: timer.clock)
            } else {
                Button { timer.skip() } label: {
                    Image(systemName: "forward.end")
                }
                .help(timer.isFlowBreak ? "End break and keep the rest" : "Skip phase")
                .accessibilityLabel(timer.isFlowBreak ? "End break and keep the rest" : "Skip phase")
                .buttonStyle(RoundIconButtonStyle())
            }
        }
        .padding(.vertical, 2)
    }

    private var startButtonTitle: String {
        if journal.needsCheckIn { return "Start my day" }
        if timer.history.totalToday() == 0 { return "Start first block" }
        return "Start next block"
    }
}

// MARK: - Morning Check-In

struct MorningCheckIn: View {
    @ObservedObject var journal: FocusJournal
    let accentColor: Color
    @State private var focusText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            TextField("What are you focusing on today?", text: $focusText)
                .textFieldStyle(.roundedBorder)
                .onSubmit { startDay() }
            HStack(spacing: 8) {
                Button {
                    startDay()
                } label: {
                    Label("Start my day", systemImage: "sun.max.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(focusText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if journal.previousFocus != nil {
                    Button("Resume") {
                        journal.continuePreviousFocus()
                    }
                    .buttonStyle(.bordered)
                    .help("Resume yesterday's focus")
                }
            }
            .tint(accentColor.controlTint)
            if let previousFocus = journal.previousFocus {
                Text("Pick up: \(previousFocus)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .onAppear {
            if focusText.isEmpty {
                focusText = journal.previousFocus ?? ""
            }
        }
    }

    private func startDay() {
        journal.startDay(with: focusText)
    }
}

// MARK: - Today Dashboard

struct TodayDashboard: View {
    @ObservedObject var journal: FocusJournal
    @ObservedObject var projects: FocusProjectLibrary
    @ObservedObject var tasks: FocusTaskLibrary
    let completed: Int
    let accentColor: Color
    let openTasks: () -> Void
    let openProjectSettings: () -> Void
    let resetToday: () -> Void
    @State private var expanded = false
    @State private var focusDraft = ""
    @State private var editingToday = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let task = tasks.active {
                HStack(spacing: 8) {
                    SessionDots(completed: task.completedSessions, total: task.estimate)
                    Text("Today \(completed)/\(journal.dailyGoal)")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(completed >= journal.dailyGoal ? accentColor : .secondary)
                        .help("Focus blocks completed today")
                }
                .frame(maxWidth: .infinity)
            } else {
                goalDots
            }
            if expanded {
                expandedControls
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.breaksDefault, value: expanded)
        .animation(.breaksDefault, value: editingToday)
    }

    private var header: some View {
        HStack(spacing: 8) {
            // Balances the "More" button so the title stays centred.
            Color.clear.frame(width: 22, height: 22)
            Spacer(minLength: 0)
            Button(action: openTasks) {
                Text(journal.primaryFocus.isEmpty ? "Untitled" : journal.primaryFocus)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(journal.primaryFocus.isEmpty ? .secondary : .primary)
            }
            .buttonStyle(.plain)
            .help("Open tasks")
            if let project = projects.project(for: journal.currentProjectID) {
                ProjectBadge(name: project.name, color: project.color ?? accentColor)
            }
            Spacer(minLength: 0)
            Button {
                expanded.toggle()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle()
                            .fill(Color.ink.opacity(expanded ? 0.14 : 0.05))
                    )
            }
            .buttonStyle(.plain)
            .help("More")
            .accessibilityLabel("More")
        }
    }

    private var goalDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<journal.dailyGoal, id: \.self) { index in
                Circle()
                    .fill(index < completed ? Color.ink : Color.ink.opacity(0.18))
                    .frame(width: 5, height: 5)
                    .animation(.spring(response: 0.4, dampingFraction: 0.75).delay(Double(index) * 0.03),
                               value: completed)
            }
            Text("\(min(completed, journal.dailyGoal))/\(journal.dailyGoal)")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(completed >= journal.dailyGoal ? accentColor : .secondary)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.4, dampingFraction: 0.75), value: completed)
        }
        .frame(maxWidth: .infinity)
        .help("Focus blocks completed today")
    }

    @ViewBuilder
    private var expandedControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if editingToday {
                HStack(spacing: 6) {
                    TextField("Today focus", text: $focusDraft)
                        .textFieldStyle(.roundedBorder)
                    Button("Save") {
                        // A different focus is no longer this task.
                        if focusDraft.nilIfBlank != tasks.active?.title { tasks.setActive(nil) }
                        journal.setPrimaryFocus(focusDraft)
                        editingToday = false
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        editingToday = false
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.bordered)
                    .help("Cancel")
                }
                .controlSize(.small)
                .tint(accentColor.controlTint)
            }

            HStack {
                Text("Goal")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(journal.dailyGoal) blocks")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Stepper("", value: $journal.dailyGoal, in: 1...12)
                    .labelsHidden()
            }
            .font(.caption)

            TextField("This block is for…", text: $journal.currentBlockLabel)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)

            HStack(spacing: 6) {
                Text("Project")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button {
                        journal.currentProjectID = nil
                    } label: {
                        if journal.currentProjectID == nil {
                            Label("No Project", systemImage: "checkmark")
                        } else {
                            Text("No Project")
                        }
                    }
                    if !projects.activeProjects.isEmpty {
                        Divider()
                        ForEach(projects.activeProjects) { project in
                            Button {
                                journal.currentProjectID = project.id
                            } label: {
                                if journal.currentProjectID == project.id {
                                    Label(project.name, systemImage: "checkmark")
                                } else {
                                    Text(project.name)
                                }
                            }
                        }
                    }
                    Divider()
                    if #available(macOS 14.0, *) {
                        SettingsLink {
                            Text("Manage Projects…")
                        }
                    } else {
                        Button("Manage Projects…") {
                            openProjectSettings()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        if let project = projects.project(for: journal.currentProjectID) {
                            if let color = project.color {
                                Circle().fill(color).frame(width: 8, height: 8)
                            }
                            Text(project.name)
                        } else {
                            Text("No Project")
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            HStack {
                Button {
                    focusDraft = journal.primaryFocus
                    editingToday = true
                } label: {
                    Label("Edit focus", systemImage: "pencil")
                }
                Spacer()
                Button(role: .destructive) {
                    resetToday()
                } label: {
                    Label("Reset day", systemImage: "arrow.counterclockwise")
                }
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.top, 2)
    }
}

// MARK: - Project Badge

struct ProjectBadge: View {
    let name: String
    let color: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(name)
            .font(.system(size: 9, weight: .bold))
            .textCase(.uppercase)
            .tracking(1)
            .lineLimit(1)
            // Project colours are picked for dark themes; keep the small text readable on light ones.
            .foregroundStyle(colorScheme == .dark ? color : color.darkened(toContrast: 6))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(color.opacity(0.18))
            )
    }
}

// MARK: - Reflection Panel

struct ReflectionPanel: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var settings: TimerSettings
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How was that block?")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            HStack(spacing: 6) {
                outcomeButton(.good)
                outcomeButton(.messy)
                Button {
                    timer.resolvePendingBlock(as: .skipped)
                } label: {
                    Label("Skip", systemImage: FocusOutcome.skipped.systemImage)
                        .labelStyle(.iconOnly)
                        .frame(maxWidth: .infinity)
                }
                .help("Skip logging")
            }
            .buttonStyle(.bordered)
            .tint(accentColor)
        }
        .padding(10)
        .glassCard(tint: accentColor)
    }

    private func outcomeButton(_ outcome: FocusOutcome) -> some View {
        Button {
            timer.resolvePendingBlock(as: outcome)
        } label: {
            Label(outcome.rawValue, systemImage: outcome.systemImage)
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Idle Prompt Panel

struct IdlePromptPanel: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var settings: TimerSettings
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(accentColor)
                Text("Paused while away")
                    .font(.caption.weight(.semibold))
                Spacer()
                if let idlePrompt = timer.idlePrompt {
                    Text("\(Int(idlePrompt.idleSeconds / 60))m away")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            Text("Time restored. Resume when you're ready.")
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                Button {
                    timer.resumeAfterIdle()
                } label: {
                    Label("Resume", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    timer.resetAfterIdle()
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                        .labelStyle(.iconOnly)
                        .frame(width: 38)
                }
                .help("Reset this block")
            }
            .buttonStyle(.bordered)
            .tint(accentColor)
        }
        .padding(10)
        .glassCard()
    }
}

// MARK: - Daily Recap

struct DailyRecap: View {
    @ObservedObject var journal: FocusJournal
    @ObservedObject var settings: TimerSettings
    let completed: Int
    let accentColor: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily goal hit")
                    .font(.caption.weight(.semibold))
                Text("\(completed) blocks, \(journal.focusedMinutesToday())m focused")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(9)
        .glassCard()
    }
}
