//
//  TimerSettings.swift
//  Breaks
//
//  User-tunable settings, persisted to UserDefaults via per-property didSet.
//

import SwiftUI
import Combine
import Carbon
import AppKit

// MARK: - Settings Model

@MainActor
final class TimerSettings: ObservableObject {
    static let availableSounds = [
        "Glass", "Tink", "Pop", "Hero", "Submarine", "Ping",
        "Funk", "Frog", "Blow", "Bottle", "Morse", "Purr", "Sosumi"
    ]

    @Published var workMinutes: Int       { didSet { ud.set(workMinutes, forKey: "workMinutes") } }
    @Published var shortMinutes: Int      { didSet { ud.set(shortMinutes, forKey: "shortMinutes") } }
    @Published var longMinutes: Int       { didSet { ud.set(longMinutes, forKey: "longMinutes") } }
    @Published var sessionsPerCycle: Int  { didSet { ud.set(sessionsPerCycle, forKey: "sessionsPerCycle") } }
    @Published var autoCycle: Bool        { didSet { ud.set(autoCycle, forKey: "autoCycle") } }
    @Published var soundName: String      { didSet { ud.set(soundName, forKey: "soundName") } }
    @Published var volume: Double         { didSet { ud.set(volume, forKey: "volume") } }
    @Published var lastMode: String       { didSet { ud.set(lastMode, forKey: "lastMode") } }
    @Published var flowMode: Bool         { didSet { ud.set(flowMode, forKey: "flowMode") } }
    /// Minutes of flow that earn one minute of break.
    @Published var flowFocusPerBreak: Int { didSet { ud.set(flowFocusPerBreak, forKey: "flowFocusPerBreak") } }
    /// Popover motion. Off saves most of the CPU used while the popover is open.
    @Published var animationsEnabled: Bool { didSet { ud.set(animationsEnabled, forKey: "animationsEnabled") } }
    /// The popover theme when `matchesSystemTheme` is off.
    @Published var singleTheme: PopoverTheme { didSet { ud.set(singleTheme.rawValue, forKey: "theme") } }
    @Published var matchesSystemTheme: Bool { didSet { ud.set(matchesSystemTheme, forKey: "matchesSystemTheme") } }
    @Published var lightModeTheme: PopoverTheme { didSet { ud.set(lightModeTheme.rawValue, forKey: "lightModeTheme") } }
    @Published var darkModeTheme: PopoverTheme { didSet { ud.set(darkModeTheme.rawValue, forKey: "darkModeTheme") } }
    @Published private(set) var systemIsDark = true
    /// A focus colour the user picked, or empty to use the theme's.
    @Published var accentColorHex: String { didSet { ud.set(accentColorHex, forKey: "accentColorHex") } }
    @Published var hasCompletedOnboarding: Bool { didSet { ud.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") } }
    @Published var idleDetectionEnabled: Bool { didSet { ud.set(idleDetectionEnabled, forKey: "idleDetectionEnabled") } }
    @Published var idleThresholdMinutes: Int { didSet { ud.set(idleThresholdMinutes, forKey: "idleThresholdMinutes") } }
    @Published var pauseDaysPerWeek: Int { didSet { ud.set(pauseDaysPerWeek, forKey: "pauseDaysPerWeek") } }
    @Published var startHotkeyKeyCode: Int { didSet { ud.set(startHotkeyKeyCode, forKey: "startHotkeyKeyCode") } }
    @Published var startHotkeyModifiers: Int { didSet { ud.set(startHotkeyModifiers, forKey: "startHotkeyModifiers") } }
    @Published var skipHotkeyKeyCode: Int { didSet { ud.set(skipHotkeyKeyCode, forKey: "skipHotkeyKeyCode") } }
    @Published var skipHotkeyModifiers: Int { didSet { ud.set(skipHotkeyModifiers, forKey: "skipHotkeyModifiers") } }
    @Published var resetHotkeyKeyCode: Int { didSet { ud.set(resetHotkeyKeyCode, forKey: "resetHotkeyKeyCode") } }
    @Published var resetHotkeyModifiers: Int { didSet { ud.set(resetHotkeyModifiers, forKey: "resetHotkeyModifiers") } }
    @Published var calendarExportEnabled: Bool { didSet { ud.set(calendarExportEnabled, forKey: "calendarExportEnabled") } }
    @Published var calendarExportIdentifier: String { didSet { ud.set(calendarExportIdentifier, forKey: "calendarExportIdentifier") } }
    @Published private(set) var launchAtLogin: Bool
    @Published private(set) var loginItemError: String?

    private let ud = UserDefaults.shared
    private var appearanceObserver: AnyCancellable?

    init() {
        let ud = UserDefaults.shared
        workMinutes      = (ud.object(forKey: "workMinutes") as? Int) ?? 25
        shortMinutes     = (ud.object(forKey: "shortMinutes") as? Int) ?? 5
        longMinutes      = (ud.object(forKey: "longMinutes") as? Int) ?? 10
        sessionsPerCycle = (ud.object(forKey: "sessionsPerCycle") as? Int) ?? 4
        autoCycle        = (ud.object(forKey: "autoCycle") as? Bool) ?? true
        soundName        = (ud.object(forKey: "soundName") as? String) ?? "Glass"
        volume           = (ud.object(forKey: "volume") as? Double) ?? 0.7
        lastMode         = (ud.object(forKey: "lastMode") as? String) ?? BreakTimer.Mode.work.rawValue
        flowMode         = (ud.object(forKey: "flowMode") as? Bool) ?? false
        flowFocusPerBreak = max(1, (ud.object(forKey: "flowFocusPerBreak") as? Int) ?? 5)
        animationsEnabled = (ud.object(forKey: "animationsEnabled") as? Bool) ?? false
        let storedAccent = ud.object(forKey: "accentColorHex") as? String
        // "#EC6A5E" was the default before themes existed, so it follows the theme now.
        accentColorHex   = (storedAccent == nil || storedAccent == "AccentColor" || storedAccent == "#EC6A5E") ? "" : storedAccent!
        func theme(_ key: String, _ fallback: PopoverTheme) -> PopoverTheme {
            (ud.string(forKey: key)).flatMap(PopoverTheme.init(rawValue:)) ?? fallback
        }
        singleTheme      = theme("theme", .ember)
        matchesSystemTheme = (ud.object(forKey: "matchesSystemTheme") as? Bool) ?? false
        lightModeTheme   = theme("lightModeTheme", .light)
        darkModeTheme    = theme("darkModeTheme", .ember)
        hasCompletedOnboarding = (ud.object(forKey: "hasCompletedOnboarding") as? Bool) ?? false
        idleDetectionEnabled = (ud.object(forKey: "idleDetectionEnabled") as? Bool) ?? true
        idleThresholdMinutes = (ud.object(forKey: "idleThresholdMinutes") as? Int) ?? 5
        pauseDaysPerWeek = (ud.object(forKey: "pauseDaysPerWeek") as? Int) ?? 1
        startHotkeyKeyCode = (ud.object(forKey: "startHotkeyKeyCode") as? Int) ?? Int(kVK_ANSI_B)
        startHotkeyModifiers = (ud.object(forKey: "startHotkeyModifiers") as? Int) ?? Int(cmdKey + optionKey)
        skipHotkeyKeyCode = (ud.object(forKey: "skipHotkeyKeyCode") as? Int) ?? Int(kVK_ANSI_S)
        skipHotkeyModifiers = (ud.object(forKey: "skipHotkeyModifiers") as? Int) ?? Int(cmdKey + optionKey)
        resetHotkeyKeyCode = (ud.object(forKey: "resetHotkeyKeyCode") as? Int) ?? Int(kVK_ANSI_R)
        resetHotkeyModifiers = (ud.object(forKey: "resetHotkeyModifiers") as? Int) ?? Int(cmdKey + optionKey)
        calendarExportEnabled = (ud.object(forKey: "calendarExportEnabled") as? Bool) ?? false
        calendarExportIdentifier = (ud.object(forKey: "calendarExportIdentifier") as? String) ?? ""
        launchAtLogin    = LoginItemController.isEnabled
        followSystemAppearance()
    }

    /// NSApp isn't ready while the app struct is being created, so wait for launch.
    private func followSystemAppearance() {
        appearanceObserver = NotificationCenter.default
            .publisher(for: NSApplication.didFinishLaunchingNotification)
            .first()
            .flatMap { _ in NSApplication.shared.publisher(for: \.effectiveAppearance, options: [.initial, .new]) }
            .map { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
            .removeDuplicates()
            .sink { [weak self] isDark in self?.systemIsDark = isDark }
    }

    func minutes(for mode: BreakTimer.Mode) -> Int {
        switch mode {
        case .work: return workMinutes
        case .flow: return 0 // open-ended
        case .shortBreak: return shortMinutes
        case .longBreak: return longMinutes
        }
    }

    var theme: PopoverTheme {
        guard matchesSystemTheme else { return singleTheme }
        return systemIsDark ? darkModeTheme : lightModeTheme
    }

    var customAccentColor: Color? { Color(hex: accentColorHex) }

    /// The focus colour: the user's own, or the theme's. A light colour picked for
    /// a dark theme is darkened on a light one so text in it stays readable.
    var accentColor: Color {
        guard let custom = customAccentColor else { return theme.palette.focus }
        return theme.palette.isDark ? custom : custom.darkened(toContrast: 5, against: theme.palette.base)
    }

    /// The focus colour for switches and filled buttons.
    var controlTint: Color { accentColor.controlTint }

    /// Focus uses the user's accent; breaks have their own colours so the
    /// current phase is recognisable at a glance.
    func phaseColor(for mode: BreakTimer.Mode) -> Color {
        mode == .work ? accentColor : theme.color(for: mode)
    }

    func setAccentColor(_ color: Color) {
        guard let hex = color.toHex() else { return }
        accentColorHex = hex
    }

    func useThemeAccentColor() { accentColorHex = "" }

    func completeOnboarding() {
        hasCompletedOnboarding = true
    }

    func applyPreset(_ preset: DurationPreset) {
        workMinutes = preset.workMinutes
        shortMinutes = preset.shortMinutes
        longMinutes = preset.longMinutes
        sessionsPerCycle = preset.sessionsPerCycle
    }

    func setHotkey(_ action: HotkeyAction, keyCode: Int? = nil, modifiers: Int? = nil) {
        switch action {
        case .startPause:
            startHotkeyKeyCode = keyCode ?? startHotkeyKeyCode
            startHotkeyModifiers = modifiers ?? startHotkeyModifiers
        case .skip:
            skipHotkeyKeyCode = keyCode ?? skipHotkeyKeyCode
            skipHotkeyModifiers = modifiers ?? skipHotkeyModifiers
        case .resetCycle:
            resetHotkeyKeyCode = keyCode ?? resetHotkeyKeyCode
            resetHotkeyModifiers = modifiers ?? resetHotkeyModifiers
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItemController.setEnabled(enabled)
            launchAtLogin = LoginItemController.isEnabled
            loginItemError = nil
        } catch {
            launchAtLogin = LoginItemController.isEnabled
            loginItemError = "Could not update login item: \(error.localizedDescription)"
        }
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLogin = LoginItemController.isEnabled
    }
}

// MARK: - Duration Presets

struct DurationPreset: Identifiable, Equatable {
    let id: String
    let title: String
    let workMinutes: Int
    let shortMinutes: Int
    let longMinutes: Int
    let sessionsPerCycle: Int

    static let all: [DurationPreset] = [
        DurationPreset(id: "pomodoro", title: "Pomodoro", workMinutes: 25, shortMinutes: 5, longMinutes: 10, sessionsPerCycle: 4),
        DurationPreset(id: "fiftytwo", title: "52/17", workMinutes: 52, shortMinutes: 17, longMinutes: 30, sessionsPerCycle: 3),
        DurationPreset(id: "deep", title: "Deep Work", workMinutes: 50, shortMinutes: 10, longMinutes: 20, sessionsPerCycle: 3),
        DurationPreset(id: "flowtime", title: "Flowtime", workMinutes: 90, shortMinutes: 20, longMinutes: 30, sessionsPerCycle: 2),
        DurationPreset(id: "ultradian", title: "Ultradian", workMinutes: 90, shortMinutes: 30, longMinutes: 30, sessionsPerCycle: 2),
        DurationPreset(id: "quick", title: "Quick", workMinutes: 15, shortMinutes: 3, longMinutes: 10, sessionsPerCycle: 4)
    ]
}
