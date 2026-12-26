//
//  BreakTimer.swift
//  Breaks
//
//  Core timer controller: mode cycling, idle detection, sleep/wake, notifications.
//

import SwiftUI
import Combine
import UserNotifications
import AppKit

// MARK: - Idle Prompt

struct IdlePrompt: Identifiable {
    let id = UUID()
    let idleSeconds: TimeInterval
}

// MARK: - Tick Clock

// `TimerStorageKey` lives in `SharedStorage.swift` so the widget extension
// can read the same keys.

@MainActor
final class TickClock: ObservableObject {
    @Published var remaining: Int = 0
}

// MARK: - Timer Logic

final class BreakTimer: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case work = "Work"
        /// Counts up with no end time and earns break time.
        case flow = "Flow"
        case shortBreak = "Short Break"
        case longBreak = "Long Break"
        var id: String { rawValue }
        var isBreak: Bool { self == .shortBreak || self == .longBreak }
        var icon: String {
            switch self {
            case .work: return "brain.head.profile"
            case .flow: return "water.waves"
            case .shortBreak: return "cup.and.saucer"
            case .longBreak: return "leaf"
            }
        }
        /// Shown under the countdown while the phase is running.
        var phaseLabel: String {
            switch self {
            case .work: return "Focus"
            case .flow: return "Flow"
            case .shortBreak: return "Short break"
            case .longBreak: return "Long break"
            }
        }
        var shortLabel: String {
            switch self {
            case .work: return "Focus"
            case .flow: return "Flow"
            case .shortBreak: return "Short"
            case .longBreak: return "Long"
            }
        }
    }

    let settings: TimerSettings
    let history = SessionHistory()
    let journal = FocusJournal()
    let clock = TickClock()
    let suggestions = BreakSuggestionLibrary()
    let calendarExporter = CalendarExporter()
    let projects = FocusProjectLibrary()
    let tasks = FocusTaskLibrary()
    let profiles: FocusProfileLibrary
    let notes: DailyNoteExporter

    @Published private(set) var mode: Mode
    @Published private(set) var duration: Int
    /// Action-boundary remaining (start/pause/reset/setMode/fire). Per-tick
    /// updates happen on `clock.remaining` so the popover doesn't cascade
    /// re-renders every second. In flow mode this holds the elapsed seconds.
    @Published private(set) var remaining: Int {
        didSet { clock.remaining = remaining }
    }
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var completedWorkSessions: Int = 0 {
        didSet { persistTimerState() }
    }
    @Published var idlePrompt: IdlePrompt?
    @Published private(set) var flowBudget: FlowBudget
    /// True while a break paid for with flow time is active.
    @Published private(set) var isFlowBreak = false

    /// Shortest flow session worth logging and shortest break worth starting.
    static let minimumFlowSeconds = 60

    private let now: () -> Date
    private var flowStart: Date?
    private var lastFlowCheckpoint = 0
    private var pendingBlockCountsTowardCycle = true
    private var pendingTaskID: UUID?
    /// When the current focus block first started, and the profile it belongs to.
    private var blockStart: Date?
    @Published private(set) var blockProfileID: UUID?
    private var ticker: Timer?
    private var endDate: Date?
    private var permissionRequested = false
    private var bag = Set<AnyCancellable>()
    var flowMode: Bool { settings.flowMode }

    init(now: @escaping () -> Date = { Date() }) {
        self.now = now
        let s = TimerSettings()
        self.settings = s
        let profiles = FocusProfileLibrary()
        self.profiles = profiles
        self.notes = DailyNoteExporter(profiles: profiles)
        journal.projectLibrary = projects
        let ud = UserDefaults.shared
        let restoredMode = Mode(rawValue: (ud.object(forKey: TimerStorageKey.mode) as? String) ?? s.lastMode) ?? .work
        self.mode = restoredMode
        self.flowBudget = (ud.data(forKey: TimerStorageKey.flowBudget))
            .flatMap { try? JSONDecoder().decode(FlowBudget.self, from: $0) } ?? FlowBudget(now: now())
        let flowBreakDuration = ud.object(forKey: TimerStorageKey.flowBreakDuration) as? Int
        let d = flowBreakDuration ?? s.minutes(for: restoredMode) * 60
        self.isFlowBreak = flowBreakDuration != nil
        self.duration = d
        self.completedWorkSessions = (ud.object(forKey: TimerStorageKey.completedWorkSessions) as? Int) ?? 0
        self.blockStart = ud.object(forKey: TimerStorageKey.blockStart) as? Date
        self.blockProfileID = ud.string(forKey: TimerStorageKey.blockProfileID).flatMap(UUID.init)

        if restoredMode == .flow {
            // Time while the app was not running is not focus time, so an
            // interrupted session comes back paused.
            self.remaining = max(0, (ud.object(forKey: TimerStorageKey.remaining) as? Int) ?? 0)
        } else if let savedEndDate = ud.object(forKey: TimerStorageKey.endDate) as? Date,
           (ud.object(forKey: TimerStorageKey.isRunning) as? Bool) == true,
           savedEndDate > now() {
            self.remaining = max(1, Int(savedEndDate.timeIntervalSince(now()).rounded()))
            self.isRunning = true
            self.endDate = savedEndDate
            scheduleTicker()
        } else if let savedRemaining = ud.object(forKey: TimerStorageKey.remaining) as? Int,
                  // A flow break that ran out while the app was closed is spent.
                  !(flowBreakDuration != nil && (ud.object(forKey: TimerStorageKey.isRunning) as? Bool) == true),
                  savedRemaining > 0,
                  savedRemaining <= d {
            self.remaining = savedRemaining
        } else {
            self.remaining = d
            clearBlock()
            clearExpiredRunningState()
            if isFlowBreak {
                isFlowBreak = false
                enterFlow()
            }
        }
        clock.remaining = remaining
        journal.onBlockLogged = { [notes] in notes.add($0) }
        notes.flush()
        // Carry the active task into a new day.
        if journal.needsCheckIn { focusOnActiveTask() }

        // Only auto-request for legacy users who already onboarded; new users
        // grant explicitly from the onboarding screen.
        if s.hasCompletedOnboarding {
            Task { await requestPermissionIfNeeded() }
        }

        s.objectWillChange
            .sink { [weak self] in
                DispatchQueue.main.async { self?.refreshIdleDuration() }
            }
            .store(in: &bag)

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(handleSleep),
                       name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(handleWake),
                       name: NSWorkspace.didWakeNotification, object: nil)

        // Save state on quit
        NotificationCenter.default.addObserver(self, selector: #selector(saveStateOnQuit),
                                               name: NSApplication.willTerminateNotification, object: nil)
    }

    deinit {
        ticker?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: Display
    var canStart: Bool { mode == .flow || remaining > 0 }

    /// Break seconds the user could take now, given the live elapsed time.
    func flowBreakSeconds(elapsed: Int) -> Int {
        let running = mode == .flow
            ? FlowBudget.earned(focusSeconds: elapsed, focusPerBreak: settings.flowFocusPerBreak)
            : 0
        return flowBudget.available(now: now()) + running
    }

    var menuIcon: String { isRunning ? mode.icon : "timer" }

    func menuBarTitle(for current: Int) -> String? {
        guard isRunning || current != duration else { return nil }
        return formatted(current)
    }

    func formatted(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: Actions
    func setMode(_ mode: Mode) {
        if mode == .flow, self.mode == .flow { return }
        // Leaving flow by any route keeps what was earned.
        if self.mode == .flow { finishFlowSession() }
        if isFlowBreak { endFlowBreak() }
        stopTicker()
        clearBlock()
        self.mode = mode
        settings.lastMode = mode.rawValue
        let d = settings.minutes(for: mode) * 60
        duration = d
        remaining = d
        persistTimerState()
    }

    func start() {
        guard !isRunning, canStart else { return }
        if journal.needsCheckIn {
            journal.startDay(with: "Focus")
        }
        idlePrompt = nil
        isRunning = true
        if !mode.isBreak, blockStart == nil {
            blockStart = now()
            blockProfileID = profiles.activeID
        }
        if mode == .flow {
            flowStart = now().addingTimeInterval(-TimeInterval(remaining))
            lastFlowCheckpoint = remaining
        } else {
            endDate = now().addingTimeInterval(TimeInterval(remaining))
        }
        scheduleTicker()
        persistTimerState()
    }

    func pause() {
        guard isRunning else { return }
        syncRemaining()
        stopTicker()
        persistTimerState()
    }

    func reset() {
        if isFlowBreak {
            // Refilling the break would hand out time that was not earned.
            endFlowBreak()
            enterFlow()
            persistTimerState()
            return
        }
        stopTicker()
        clearBlock()
        remaining = duration
        persistTimerState()
    }

    func skip() {
        if mode == .flow {
            takeFlowBreak()
            return
        }
        let wasRunning = isRunning
        if isFlowBreak {
            endFlowBreak()
            enterFlow()
            persistTimerState()
            if wasRunning { start() }
            return
        }
        stopTicker()
        advanceMode()
        if wasRunning { start() }
    }

    /// Logs the current flow session and spends all earned time on a break.
    /// With under a minute earned, it only finishes the session.
    func takeFlowBreak() {
        guard mode == .flow else { return }
        finishFlowSession()
        guard flowBudget.available(now: now()) >= Self.minimumFlowSeconds else {
            persistTimerState()
            return
        }
        let seconds = flowBudget.withdrawAll(now: now())
        mode = .shortBreak
        isFlowBreak = true
        duration = seconds
        remaining = seconds
        start()
    }

    func clearFlowBudget() {
        flowBudget = FlowBudget(now: now())
        persistTimerState()
    }

    func resetCycle() {
        completedWorkSessions = 0
        setMode(.work)
        persistTimerState()
    }

    func resetToday() {
        stopTicker()
        completedWorkSessions = 0
        if mode == .flow { remaining = 0 }
        isFlowBreak = false
        flowBudget = FlowBudget(now: now())
        history.clearToday()
        journal.resetToday()
        notes.discardToday()
        tasks.setActive(nil)
        pendingTaskID = nil
        setMode(.work)
        persistTimerState()
    }

    func resolvePendingBlock(as outcome: FocusOutcome) {
        if outcome == .skipped {
            history.removeCompletionToday()
            if pendingBlockCountsTowardCycle {
                completedWorkSessions = max(0, completedWorkSessions - 1)
            }
            tasks.addSessions(-1, to: pendingTaskID)
            journal.resolvePendingBlock(as: outcome, keepLog: false)
        } else {
            journal.resolvePendingBlock(as: outcome)
        }
        pendingTaskID = nil
        if settings.autoCycle, !isRunning, mode.isBreak, remaining > 0 {
            start()
        }
    }

    func resumeAfterIdle() {
        idlePrompt = nil
        start()
    }

    func resetAfterIdle() {
        idlePrompt = nil
        reset()
    }

    // MARK: Tasks
    /// Makes a task the current focus, or clears the selection.
    func selectTask(_ id: UUID?) {
        tasks.setActive(id)
        focusOnActiveTask()
    }

    func updateTask(_ id: UUID, title: String, projectID: UUID?, estimate: Int) {
        tasks.update(id, title: title, projectID: projectID, estimate: estimate)
        if tasks.activeID == id { focusOnActiveTask() }
    }

    /// Finishing the active task moves on to the next open one.
    func setTask(_ id: UUID, done: Bool) {
        let wasActive = tasks.activeID == id
        tasks.setDone(id, done)
        if done, wasActive { selectTask(tasks.openTasks.first?.id) }
    }

    /// Session logs take their label and project from the journal.
    private func focusOnActiveTask() {
        guard let task = tasks.active else { return }
        journal.startDay(with: task.title)
        journal.currentProjectID = task.projectID
    }

    // MARK: Flow
    private func enterFlow() {
        mode = .flow
        settings.lastMode = Mode.flow.rawValue
        duration = 0
        remaining = 0
    }

    /// Stops counting, banks the earned break time and logs the session.
    private func finishFlowSession() {
        syncRemaining()
        let focused = remaining
        stopTicker()
        remaining = 0
        flowBudget.deposit(
            FlowBudget.earned(focusSeconds: focused, focusPerBreak: settings.flowFocusPerBreak),
            now: now()
        )
        defer { clearBlock() }
        guard focused >= Self.minimumFlowSeconds else { return }
        recordFocusBlock(minutes: focused / 60, countsTowardCycle: false)
    }

    /// Ends a flow break, returning the unused part to the budget.
    private func endFlowBreak() {
        syncRemaining()
        stopTicker()
        flowBudget.deposit(remaining, now: now())
        isFlowBreak = false
    }

    private func clearBlock() {
        blockStart = nil
        blockProfileID = nil
    }

    private func recordFocusBlock(minutes: Int, countsTowardCycle: Bool) {
        pendingBlockCountsTowardCycle = countsTowardCycle
        if countsTowardCycle { completedWorkSessions += 1 }
        pendingTaskID = tasks.activeID
        tasks.addSessions(1, to: pendingTaskID)
        history.addCompletion()
        // Without a profile at the start, a profile added meanwhile gets the block.
        journal.recordCompletedWork(minutes: minutes, start: blockStart, end: now(),
                                    profileID: blockProfileID ?? profiles.activeID)
        clearBlock()
        if settings.calendarExportEnabled {
            calendarExporter.exportCompletedSession(
                title: journal.effectiveBlockLabel,
                durationMinutes: minutes,
                calendarIdentifier: settings.calendarExportIdentifier.isEmpty ? nil : settings.calendarExportIdentifier
            )
        }
    }

    // MARK: Internals
    private func refreshIdleDuration() {
        guard !isRunning, mode != .flow, !isFlowBreak else { return }
        let new = settings.minutes(for: mode) * 60
        if duration != new {
            duration = new
            remaining = new
            clearBlock()
            persistTimerState()
        }
    }

    private func syncRemaining() {
        if let flowStart {
            remaining = max(0, Int(now().timeIntervalSince(flowStart)))
        } else if let endDate {
            remaining = max(0, Int(endDate.timeIntervalSince(now()).rounded()))
        }
    }

    private func scheduleTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        t.tolerance = 0.15
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func stopTicker() {
        isRunning = false
        ticker?.invalidate()
        ticker = nil
        endDate = nil
        flowStart = nil
    }

    func tick() {
        if let flowStart {
            tickFlow(since: flowStart)
            return
        }
        guard let endDate else { return }
        let secs = max(0, Int(endDate.timeIntervalSince(now()).rounded()))
        // Per-tick updates write only to `clock` so the popover does not
        // re-render the entire view tree every second. `remaining` is only
        // touched on action boundaries (start/pause/reset/setMode/fire).
        clock.remaining = secs
        detectIdleIfNeeded()
        if secs <= 0 {
            remaining = 0
            fire()
        }
    }

    private func tickFlow(since start: Date) {
        let elapsed = max(0, Int(now().timeIntervalSince(start)))
        clock.remaining = elapsed
        // There is no end date to recover from after a crash, so save the
        // elapsed time once a minute.
        if elapsed - lastFlowCheckpoint >= 60 {
            lastFlowCheckpoint = elapsed
            UserDefaults.shared.set(elapsed, forKey: TimerStorageKey.remaining)
        }
        detectIdleIfNeeded()
    }

    private func detectIdleIfNeeded() {
        guard settings.idleDetectionEnabled,
              idlePrompt == nil,
              isRunning,
              !mode.isBreak else { return }
        let idleSeconds = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: CGEventType(rawValue: ~0)!
        )
        guard idleSeconds >= TimeInterval(settings.idleThresholdMinutes * 60) else { return }
        syncRemaining()
        stopTicker()
        if mode == .flow {
            // Time away is not focus time.
            remaining = max(0, remaining - Int(idleSeconds))
        } else {
            // Restore the wasted seconds so the user doesn't lose timer time while away.
            remaining = max(0, min(duration, remaining + Int(idleSeconds)))
        }
        idlePrompt = IdlePrompt(idleSeconds: idleSeconds)
        persistTimerState()
    }

    private func fire() {
        let finished = mode
        stopTicker()
        remaining = 0
        playSound()
        postNotification(for: finished)

        if isFlowBreak {
            isFlowBreak = false
            enterFlow()
            persistTimerState()
            if settings.autoCycle { start() }
            return
        }

        if finished == .work {
            recordFocusBlock(minutes: settings.workMinutes, countsTowardCycle: true)
        } else if finished == .longBreak {
            completedWorkSessions = 0
        }

        if settings.autoCycle {
            advanceMode()
            start()
        } else {
            persistTimerState()
        }
    }

    private func advanceMode() {
        let next: Mode
        switch mode {
        case .work:
            let done = completedWorkSessions
            next = (done > 0 && done % settings.sessionsPerCycle == 0) ? .longBreak : .shortBreak
        case .shortBreak, .longBreak, .flow:
            next = .work
        }
        clearBlock()
        mode = next
        settings.lastMode = next.rawValue
        let d = settings.minutes(for: next) * 60
        duration = d
        remaining = d
        persistTimerState()
    }

    @objc private func handleSleep() {
        // A sleeping Mac must not keep earning break time.
        if mode == .flow { pause() }
        ticker?.invalidate()
        ticker = nil
    }

    @objc private func handleWake() {
        notes.flush()
        guard isRunning else { return }
        if let endDate, endDate.timeIntervalSince(now()) <= 0 {
            remaining = 0
            fire()
        } else {
            syncRemaining()
            scheduleTicker()
            persistTimerState()
        }
    }

    @objc private func saveStateOnQuit() {
        if isRunning { syncRemaining() }
        journal.keepPendingBlock()
        persistTimerState()
    }

    private func persistTimerState() {
        let ud = UserDefaults.shared
        ud.set(mode.rawValue, forKey: TimerStorageKey.mode)
        ud.set(remaining, forKey: TimerStorageKey.remaining)
        ud.set(isRunning, forKey: TimerStorageKey.isRunning)
        ud.set(completedWorkSessions, forKey: TimerStorageKey.completedWorkSessions)
        ud.set(try? JSONEncoder().encode(flowBudget), forKey: TimerStorageKey.flowBudget)
        if isFlowBreak {
            ud.set(duration, forKey: TimerStorageKey.flowBreakDuration)
        } else {
            ud.removeObject(forKey: TimerStorageKey.flowBreakDuration)
        }
        ud.set(blockStart, forKey: TimerStorageKey.blockStart)
        ud.set(blockProfileID?.uuidString, forKey: TimerStorageKey.blockProfileID)
        if isRunning, let endDate {
            ud.set(endDate, forKey: TimerStorageKey.endDate)
        } else {
            ud.removeObject(forKey: TimerStorageKey.endDate)
        }
    }

    private func clearExpiredRunningState() {
        let ud = UserDefaults.shared
        ud.removeObject(forKey: TimerStorageKey.endDate)
        ud.removeObject(forKey: "savedEndDate")
        ud.removeObject(forKey: "savedRemaining")
    }

    // MARK: Notifications + Sound
    private func requestPermissionIfNeeded() async {
        guard !permissionRequested else { return }
        permissionRequested = true
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])
    }

    private func postNotification(for mode: Mode) {
        let content = UNMutableNotificationContent()
        content.title = "\(mode.rawValue) finished"
        content.body = mode == .work ? "Time for a break." : "Back to focus."
        content.sound = .default
        content.threadIdentifier = "breaks.timer"
        let identifier = "breaks.timer.\(mode.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))"
        let req = UNNotificationRequest(identifier: identifier,
                                        content: content, trigger: nil)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        center.add(req)
    }

    private func playSound() {
        guard let sound = NSSound(named: NSSound.Name(settings.soundName)) else { return }
        sound.volume = Float(settings.volume)
        sound.play()
    }
}
