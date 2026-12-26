# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Breaks is a macOS menu-bar Pomodoro app written in SwiftUI. The codebase is organized into focused files across `Models/`, `Views/`, `Style/`, and `System/` directories. There is no Swift Package Manager, no test target, no lint config.

- Bundle ID: `com.gjinprelvukaj.Breaks`
- Deployment target: macOS 13.0
- Swift version: 5.0
- Sandboxed (`Breaks/Breaks.entitlements`): `com.apple.security.app-sandbox` + `com.apple.security.files.user-selected.read-write` + `com.apple.security.files.bookmarks.app-scope` (keeps access to chosen vaults)

## Build / run

Open in Xcode and Cmd+R, or from CLI:

```sh
xcodebuild -project Breaks.xcodeproj -scheme Breaks -configuration Debug build
xcodebuild -project Breaks.xcodeproj -scheme Breaks clean
open Breaks.xcodeproj
```

To wipe persisted state during development (settings, timer state, session history, focus journal — all stored in `UserDefaults`):

```sh
defaults delete com.gjinprelvukaj.Breaks
```

There are no automated tests. UI is exercised manually via the menu-bar popover.

## Architecture

The codebase is organized into four directories under `Breaks/`:

### File structure

```
Breaks/
├── BreaksApp.swift              — @main entry point, MenuBarLabel, BreaksAppDelegate
├── SharedStorage.swift          — UserDefaults keys, TimerSnapshot for widget
├── Models/
│   ├── BreakTimer.swift         — Core timer controller (TickClock, IdlePrompt, mode cycling)
│   ├── TimerSettings.swift      — All user-tunable settings + DurationPreset
│   ├── SessionHistory.swift     — Daily completed-Pomodoro counts, streak calculation
│   └── FocusJournal.swift       — Today's focus, per-block labels, FocusBlockLog entries
├── Views/
│   ├── TimerPopover.swift       — Popover root, routes between onboarding/stats/settings/timer
│   ├── TimerContentView.swift   — Main timer page, MorningCheckIn, TodayDashboard, panels
│   ├── TimerRing.swift          — Circular progress ring, BreakSuggestionView
│   ├── OnboardingView.swift     — Three-step onboarding, PermissionRow
│   ├── StatsView.swift          — Statistics, StreakHeroCard, StreakHeatmap, WeeklyReview
│   ├── SettingsPanel.swift      — All settings sections, CollapsibleSection
│   └── ReusableComponents.swift — ModeSegmentedPicker, FooterLink, MinuteRow, etc.
├── Style/
│   ├── ButtonStyles.swift       — PressableButtonStyle, HapticPrimaryButtonStyle, etc.
│   ├── ColorExtensions.swift    — Color(hex:), toHex(), nilIfBlank
│   └── LiquidGlassBackgrounds.swift — .glassCard() modifier
└── System/
    ├── Hotkeys.swift            — HotkeyManager (Carbon RegisterEventHotKey)
    ├── Obsidian/               — Vault access, daily note editing, save queue
    ├── Updates/                — AppUpdater (Sparkle)
    ├── LoginItemController.swift — SMAppService wrapper
    └── NotificationPermissions.swift — UNUserNotificationCenter authorization
```

### Entry point and shell
- `BreaksApp` (`@main`) declares a `MenuBarExtra` with `.menuBarExtraStyle(.window)` so the popover is a SwiftUI view, not an `NSMenu`.
- `MenuBarLabel` renders the status-bar icon + countdown. It observes `BreakTimer` for the icon and a separate `TickClock` for the remaining seconds (see "Tick decoupling" below).
- `BreaksAppDelegate` owns reopen handling and is the `UNUserNotificationCenterDelegate`.

### Core domain object: `BreakTimer`
`BreakTimer` (`Models/BreakTimer.swift`) is the main controller. It owns:
- `settings: TimerSettings` — all user-tunable values, persisted to `UserDefaults` per `@Published` property via `didSet`.
- `history: SessionHistory` — daily completed-Pomodoro counts, decay-aware streak calculation with per-ISO-week pause-day budget (`streakSnapshot(pauseDayBudget:)`).
- `journal: FocusJournal` — today's primary focus, per-block labels, `FocusBlockLog` entries with `FocusOutcome` (good/messy/skipped), weekly aggregations.
- `clock: TickClock` — see below.

Modes are `Mode.work | .shortBreak | .longBreak`; the cycle advances based on `completedWorkSessions` and `settings.sessionsPerCycle`.

### Flow and tasks
- `Mode.flow` counts up: `remaining` holds the elapsed seconds and `flowStart` replaces `endDate`. Leaving flow banks break time in `FlowBudget`; a break paid from it runs as `.shortBreak` with `isFlowBreak` set.
- Change the active task through `BreakTimer.selectTask/updateTask/setTask(done:)`, not the library, so the journal's focus and project stay in sync.
- `settings.flowMode` is unrelated: it hides the time in the menu bar.
- `BreakTimer(now:)` takes a clock, so timer logic can be tested with simulated time.

### Profiles and Obsidian daily notes
- `FocusProfileLibrary` (`Models/FocusProfile.swift`) holds profiles; each one points to a vault through a security-scoped bookmark. They are independent of projects.
- A block belongs to the profile that was active when it started (`BreakTimer.blockStart`, `blockProfileID`; both survive a relaunch). `clearBlock()` must run wherever a block ends or is discarded.
- `FocusJournal.onBlockLogged` hands finished blocks to `DailyNoteExporter`, which queues the line in `UserDefaults` (`dailyNoteQueue`) and removes it once it is in the note. It retries on new blocks, launch, wake, popover open and every 5 minutes while something waits.
- `DailyNoteDocument` works on bytes and only inserts. Keep it that way: users' notes must not be rewritten. `ObsidianVault` does the file access; `MomentFormat` handles note name patterns.

### Welcome pages
- `OnboardingState.shared` holds the page and the draft profile, because the folder picker can close the popover. `saveProfile` adds the profile only if a vault was chosen. `VaultPicker` is shared with Settings; `BreaksAppDelegate.withPopoverHidden` closes the popover for the picker, which it would otherwise cover, and reopens it.

### Themes
- `PopoverTheme` (`Style/PopoverTheme.swift`) holds the palettes; `TimerSettings.theme` picks one, following the system if `matchesSystemTheme` is on. An empty `accentColorHex` means "use the theme's focus colour".
- In popover views use `Color.ink` (with an opacity) instead of white, `Color.onInk` on top of it, and `settings.phaseColor(for:)`. Filled buttons use `controlTint`, which keeps white text readable. The Settings window follows the Mac, not the theme.
- The theme sets `\.colorScheme` on the popover's contents. `preferredColorScheme` does not work in the menu bar window.

### Updates (Sparkle)
- `AppUpdater` (`System/Updates/`) wraps Sparkle; `UpdateViews.swift` has the popover line and the Settings section. Scheduled checks never open a window. Code compiles without Sparkle (`#if canImport`), which is what the Xcode project does: it has no Sparkle package, so those builds can't update.
- `scripts/release/build.sh <version> <folder>` builds and signs without Xcode; `release.sh` also makes the signed zip and `appcast.xml`, and uploads only with `--publish`. Settings are in `config.sh`; an empty `REPO` means no update address.
- The Sparkle key (Keychain account `breaksfork`) and the "Breaks Fork Signing" certificate live only in the login Keychain. Without them, installed copies can't be updated. Never change the bundle id: data and vault access are tied to it.
- Extra entitlements (network, Sparkle's mach-lookup names) are added by `build.sh`, not in `Breaks.entitlements`.

### Tick decoupling (important when editing timer UI)
`BreakTimer.remaining` is a `@Published` property that **only updates at action boundaries** (start/pause/reset/setMode/fire). Per-second tick updates go to `clock.remaining` (a separate `ObservableObject`). This is intentional: it prevents the entire `TimerPopover` view tree from re-rendering every second. When adding UI that needs the live countdown, observe `TickClock`, not `BreakTimer`. The `didSet` on `remaining` mirrors action-boundary changes into `clock.remaining` so the two stay in sync.

### Persistence
State lives in `UserDefaults.standard`, except the focus-block history (see below):
- Scalar settings — keyed individually (`workMinutes`, `soundName`, hotkey codes, etc.).
- Timer state — `timerMode`, `timerRemaining`, `timerIsRunning`, `timerEndDate`, `completedWorkSessions`. On launch, if `isRunning` was true and `endDate` is still in the future, the timer auto-resumes; otherwise it restores remaining seconds or resets.
- JSON-encoded — `sessionHistory` (`[SessionRecord]`, one per day), `focusJournalState` (today's focus and goal), `focusTaskLibrary` (tasks and the active one) and `flowBudget` (earned break time, expires at midnight).
- Focus-block history — `FocusLogStore` writes `focus-log.json` in Application Support. It is never trimmed. If a write fails, logs fall back to `focusJournalState` and are merged on the next launch.

`SessionHistory.streakSnapshot` is the non-trivial logic here: it walks day-by-day from the earliest record forward, decaying the streak by 1 per missed day, except the first N missed days each ISO week are absorbed by the pause budget instead.

### System integration
- **Global hotkeys** — `HotkeyManager` (`System/Hotkeys.swift`) uses Carbon's `RegisterEventHotKey` / `InstallEventHandler`. Three actions: start/pause, skip, resetCycle. Re-register via `reloadHotkeys(settings:)` whenever the user rebinds a key. The Carbon API is intentional — `NSEvent` global monitors don't fire when the app has no key window, but Carbon hotkeys do.
- **Launch at login** — `LoginItemController` wraps `SMAppService.mainApp` (`register`/`unregister`). Status changes can throw; `TimerSettings.setLaunchAtLogin` surfaces the error string in `loginItemError`.
- **Sleep / wake** — `BreakTimer` observes `NSWorkspace.willSleepNotification` / `didWakeNotification` to keep `endDate`-driven remaining-time accurate across system sleep.
- **Notifications** — `NotificationPermissions` wraps `UNUserNotificationCenter` authorization status. New users grant from the onboarding screen; legacy users (`hasCompletedOnboarding == true`) get an auto-request on launch.
- **Idle detection** — `BreakTimer` observes user idle time (threshold from `settings.idleThresholdMinutes`) and surfaces an `IdlePrompt` so the user can decide whether the just-elapsed time still counts.

### View layer
- `TimerPopover` (`Views/TimerPopover.swift`) is the popover root and routes between four pages via `currentPage`: `.onboarding | .stats | .tasks | .timer`.
- `TimerContent` (`Views/TimerContentView.swift`) is the main timer page with MorningCheckIn, TodayDashboard, ReflectionPanel, IdlePromptPanel, and DailyRecap.
- `OnboardingView` (`Views/OnboardingView.swift`) and `StatsView` (`Views/StatsView.swift`) are separate pages.
- `SettingsPanel` (`Views/SettingsPanel.swift`) contains all settings with collapsible sections.
- `StreakHeroCard` + `StreakHeatmap` consume `SessionHistory.streakSnapshot`.
- Reusable bits in `Views/ReusableComponents.swift`: `ModeSegmentedPicker`, `FooterLink`, `MinuteRow`, `HotkeyEditorRow`, `DurationPresetButton`, `AppInfoFooter`.
- `TimerRing` (`Views/TimerRing.swift`) and `BreakSuggestionView`.

## Conventions worth keeping

- Settings are persisted via per-property `didSet`, not a single save call. New settings should follow the same pattern (init from `UserDefaults.object(forKey:) as? T ?? default`, write on `didSet`).
- `@MainActor` is applied to ObservableObjects that touch UI state (`TimerSettings`, `NotificationPermissions`, `FocusJournal`, `SessionHistory`, `TickClock`). Keep this when adding new state holders.
- When adding state that needs to drive per-second UI, route it through `TickClock` (or a similar dedicated object) rather than adding more `@Published` properties to `BreakTimer`.
- History is not trimmed. Filter by date before doing calendar work on it (see `FocusJournal.logs(since:)`), and keep it out of `UserDefaults`.
- Hotkey IDs are hard-coded (`1` start, `2` skip, `3` reset). If adding a fourth, also extend `HotkeyAction` and `reloadHotkeys`.
- The project uses `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` — every file must explicitly import the modules it needs (e.g. `import Combine` for `@Published`/`ObservableObject`). Transitive imports from `SwiftUI` are not enough.
- The Xcode project uses `PBXFileSystemSynchronizedRootGroup`, so new files added to the `Breaks/` directory are automatically discovered by the build system — no `.pbxproj` edits needed.
