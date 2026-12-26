# Changelog

All notable changes to Breaks will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses semantic versioning.

## [Unreleased]

## [1.6.0] - 2026-12-26

- Themes for the popover: Ember (the current look), Midnight, Forest, Mono, Black and Light, in Settings → Appearance. Match system switches between one for light mode and one for dark mode.
- The welcome pages now offer to connect an Obsidian vault. See them again with Settings → More → "Show welcome again".
- Each theme has its own focus color. A color you picked yourself is kept until you choose "Use theme color".

## [1.5.1] - 2026-12-26

- Fixed: the popover text was black on a dark background when the Mac was in light mode.

## [1.5.0] - 2026-12-26

First release of this fork.

- Updates: Breaks checks for a new version once a day, shows a quiet line in the popover, and installs it only after you agree. Check by hand or turn the daily check off in Settings → More → Updates.
- Profiles, such as Work and Personal: each one can save finished focus blocks to the daily note of its own Obsidian vault, under a heading you choose. Set them up in Settings → Profiles and switch in the popover. Text already in a note is never changed.
- Tasks: a list with project tags and estimated sessions. Pick a task to focus on it; finished sessions count toward it. Reorder tasks from their "…" menu.
- History is no longer trimmed. Daily counts used to be kept for 120 days and focus blocks for 30. Focus blocks now live in their own file.
- A block you never rate is logged as Good when the next one finishes or the app quits, instead of losing its minutes.
- Flow: a count-up timer that earns break time (one minute per five by default, set in Settings → General). Unused break time is kept until midnight.
- The old "Flow mode" display option is now called "Icon only in the menu bar". It works as before.
- New popover look: dark phase-tinted gradient, thin draining ring, white pill control. Replaces the Liquid Glass background.
- Breaks have their own colors. The default focus color is now coral (`#EC6A5E`); a custom accent is kept.
- Popover motion is now off by default to save CPU. Turn it on in Settings → Appearance → Animations.
- Global hotkeys work right after launch, before the popover is first opened.
- The ring names the running break instead of always saying "Focus".

## [1.4.1] - 2026-05-07

This release changes nothing about the app itself. It's about how you get it.

Breaks is now **[live on the Mac App Store](https://apps.apple.com/xk/app/breaks-pomodoro-timer/id6766944942?mt=12)** and ships as a **signed, notarized DMG** for direct download. No more "unidentified developer" prompt, no more right-click to open. Just download, drag, done.

### Distribution
- First notarized DMG release. Developer ID signed, stapled — Gatekeeper clears it on first launch with no manual override needed.
- **Approved and live on the Mac App Store.** One-click install, automatic updates.
- Install section updated to reflect App Store as the primary install path.

## [1.4.0] - 2026-05-03

A visual pass to make Breaks look and feel the way it's supposed to. The brand is amber, the ring is the hero, and the app stops shouting at you when you're already looking at it.

### The brand finally matches
- The default accent is now amber (`#E8B56B`), the same color as the website. Anyone who already picked a custom accent keeps theirs untouched.
- The timer ring is bigger and calmer. The dial went from 144pt to 172pt, the time text from 34pt to 42pt, and the progress sweep eases instead of jumping.
- macOS 26 users get a real Liquid Glass popover background. Older systems fall back to ultra-thin material so it still looks right.

### Stats stops looking broken on day one
- New users no longer open Stats to a wall of zeroes. Until you finish your first focus block, you see a single empty-state card explaining what shows up where.
- Streak copy is in plain English now. "Decay, not reset" is "Miss a day, keep going" with a tooltip if you want the rules. "0/2 rest days used" reads as "1 rest day this week" or "0 of 2 rest days left." "Focus days" is "Days with focus."

### Quiet popover
- Notifications stop popping when you can already see the timer. Open the popover and the next session-end stays silent — no banner, no sound. Close it and notifications resume immediately.

### Smaller polish
- Settings → More → Break suggestions: the raw `symbol` text field is gone. Each row gets a curated 12-icon picker — Eyes, Stretch, Walk, Cooldown, Mindful, Hydrate, Outside, Breathe, Sun, Tea, Reset, Other.
- The Start button stays legible on any accent. It picks black or white text based on the tint's luminance, so light accents like amber don't end up white-on-white.
- Animation timings and spacing values are now named tokens (`breaksQuick`, `breaksDefault`, `breaksGentle`, `BreakSpacing`) instead of scattered magic numbers. The app feels a little more rhythmically consistent because of it.

## [1.3.2] - 2026-05-03

### Changed
- Breaks AI now answers basic questions about the Breaks app itself (made by Gjin Prelvukaj, Swift/SwiftUI, MIT licensed, runs locally, where the source code lives, etc.) instead of dodging with an identity statement when the question is about the app rather than your journal.

## [1.3.1] - 2026-05-03

### Changed
- Breaks AI now knows the app was made by Gjin Prelvukaj and answers questions about the creator/author directly instead of dodging.

## [1.3.0] - 2026-05-03

### Added
- **Breaks AI**: on-device weekly review and conversational journal Q&A. Reads your focus journal locally via Apple Foundation Models — no servers, no telemetry, no API keys. Available on macOS 26 with Apple Intelligence enabled.
  - **Weekly summary**: a 3-sentence reflection plus one specific suggestion, generated once per ISO week and cached.
  - **Ask Breaks AI**: collapsible chat. Ask things like "when did I focus best?" or "which project took the most time?". Suggestion chips, multi-turn context, off-topic refusal.
- **Per-project stats**: tap any project in the weekly review to expand a card with week / month / all-time minutes, a 7-day mini chart, and good / messy / skipped outcome counts.
- **Cycle templates**: three new presets — 52/17, Flowtime (90/20), Ultradian (90/30) — alongside Pomodoro, Deep Work, and Quick.
- **Markdown export**: Settings → More → Data → "Export focus journal as Markdown…" dumps your full journal grouped by day with outcomes, projects, and totals to a file you choose. Stays on your machine.

### Changed
- Sandbox file entitlement upgraded from user-selected read-only to read-write, scoped to user-picked save destinations only (needed for Markdown export).

## [1.2.1] - 2026-04-30

### Removed
- Focus / Do Not Disturb shortcut automation. The Shortcuts URL bridge was a workaround — macOS has no public API for an app to toggle Focus directly, so the feature is gone rather than papered over.

## [1.2.0] - 2026-04-29

### Added
- Per-project focus tracking. Tag focus blocks with a project; weekly review breaks time down by project.
- Optional Focus / Do Not Disturb automation via user-configured Shortcuts. Starting a work session can run a "Focus On" shortcut; ending/skipping/pausing can run a "Focus Off" shortcut.
- `CHANGELOG.md` at repo root.

### Changed
- Settings moved from a popover panel into a native macOS Settings window (`NavigationSplitView`) with sidebar grouping, glass titlebar, page-level title and caption per tab, and scroll-blur titlebar.
- Sidebar shows app icon, version, About / Help / Feedback, and Quit pinned at the bottom.
- Project rows redesigned as cards with color stripe, drag-to-reorder, and right-click context menu.
- Settings window switches the dock icon on while open so the window is reachable via Cmd-Tab.
- Custom About panel with app credits and copyright.

## [1.1.0] - 2026-04-28

### Added
- Editable break suggestion library.
- Optional Calendar export for completed focus sessions.
- Website link in the app footer.

### Changed
- App and website version metadata updated for v1.1.

## [1.0.0] - 2026-04-28

### Added
- Initial menu-bar Pomodoro release.
- Focus journal, streaks, idle detection, sleep/wake recovery, global hotkeys.
