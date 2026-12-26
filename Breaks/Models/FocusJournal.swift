import Foundation
import Combine

enum FocusOutcome: String, CaseIterable, Codable, Identifiable {
    case good = "Good"
    case messy = "Messy"
    case skipped = "Skipped"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .messy: return "scribble"
        case .skipped: return "xmark.circle"
        }
    }
}

struct FocusBlockLog: Codable, Identifiable {
    let id: UUID
    let date: Date
    let label: String
    let minutes: Int
    var outcome: FocusOutcome
    let projectID: UUID?
    let projectName: String?
    /// Missing in blocks logged by older versions.
    let start: Date?
    let profileID: UUID?

    init(id: UUID = UUID(),
         date: Date,
         label: String,
         minutes: Int,
         outcome: FocusOutcome,
         projectID: UUID? = nil,
         projectName: String? = nil,
         start: Date? = nil,
         profileID: UUID? = nil) {
        self.id = id
        self.date = date
        self.label = label
        self.minutes = minutes
        self.outcome = outcome
        self.projectID = projectID
        self.projectName = projectName
        self.start = start
        self.profileID = profileID
    }
}

struct ProjectBreakdown: Identifiable, Equatable {
    let projectID: UUID?
    let projectName: String
    let minutes: Int
    let blocks: Int
    var id: String { projectID?.uuidString ?? "__no_project__" }
}

struct WeeklyFocusDay: Identifiable {
    let date: Date
    let blocks: Int
    let minutes: Int
    var id: Date { date }
}

private struct FocusJournalState: Codable {
    var day: Date
    var priorities: [String]
    var dailyGoal: Int
    var currentBlockLabel: String
    var previousFocus: String?
    /// Only set by older versions, or when the log file could not be written.
    var blockLogs: [FocusBlockLog]?
    var currentProjectID: UUID?
}

@MainActor
final class FocusJournal: ObservableObject {
    @Published var day: Date { didSet { save() } }
    @Published var priorities: [String] { didSet { save() } }
    @Published var dailyGoal: Int { didSet { save() } }
    @Published var currentBlockLabel: String { didSet { save() } }
    @Published var previousFocus: String? { didSet { save() } }
    @Published private(set) var blockLogs: [FocusBlockLog] { didSet { saveLogs() } }
    /// Shown in Statistics when the history file cannot be read or written.
    @Published private(set) var storageError: String?
    @Published private(set) var pendingBlock: FocusBlockLog?
    @Published var currentProjectID: UUID? { didSet { save() } }
    weak var projectLibrary: FocusProjectLibrary?
    /// Called once a block is final, after rating or when it is kept unrated.
    var onBlockLogged: ((FocusBlockLog) -> Void)?

    private let ud = UserDefaults.shared
    private let key = "focusJournalState"
    private let logStore: FocusLogStore
    private var logsAreOnDisk = false

    init(logStore: FocusLogStore? = nil) {
        self.logStore = logStore ?? FocusLogStore()
        var legacyLogs: [FocusBlockLog]?
        let today = Calendar.current.startOfDay(for: Date())
        if let data = ud.data(forKey: key),
           let state = try? JSONDecoder().decode(FocusJournalState.self, from: data) {
            legacyLogs = state.blockLogs
            let savedDay = Calendar.current.startOfDay(for: state.day)
            if Calendar.current.isDate(savedDay, inSameDayAs: today) {
                day = savedDay
                priorities = state.priorities
                dailyGoal = state.dailyGoal
                currentBlockLabel = state.currentBlockLabel
                previousFocus = state.previousFocus
                currentProjectID = state.currentProjectID
            } else {
                let lastFocus = state.priorities.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                    ?? state.currentBlockLabel.nilIfBlank
                day = today
                priorities = []
                dailyGoal = state.dailyGoal
                currentBlockLabel = lastFocus ?? ""
                previousFocus = lastFocus
                currentProjectID = state.currentProjectID
            }
        } else {
            day = today
            priorities = []
            dailyGoal = 4
            currentBlockLabel = ""
            previousFocus = nil
            currentProjectID = nil
        }
        blockLogs = legacyLogs ?? []
        loadLogs(legacy: legacyLogs)
    }

    var primaryFocus: String {
        priorities.first ?? ""
    }

    var effectiveBlockLabel: String {
        currentBlockLabel.nilIfBlank ?? primaryFocus.nilIfBlank ?? "Focus block"
    }

    var needsCheckIn: Bool {
        priorities.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func startDay(with focus: String) {
        let clean = focus.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        priorities = [clean]
        currentBlockLabel = clean
        previousFocus = nil
    }

    func continuePreviousFocus() {
        guard let previousFocus, !previousFocus.isEmpty else { return }
        startDay(with: previousFocus)
    }

    func setPrimaryFocus(_ focus: String) {
        let clean = focus.trimmingCharacters(in: .whitespacesAndNewlines)
        priorities = clean.isEmpty ? [] : [clean]
        if currentBlockLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            currentBlockLabel = clean
        }
    }

    func resetToday(keepPrevious: Bool = true) {
        let focusToRemember = keepPrevious ? (primaryFocus.nilIfBlank ?? currentBlockLabel.nilIfBlank ?? previousFocus) : previousFocus
        day = Calendar.current.startOfDay(for: Date())
        priorities = []
        currentBlockLabel = ""
        previousFocus = focusToRemember
        pendingBlock = nil
        blockLogs.removeAll { Calendar.current.isDateInToday($0.date) }
    }

    /// Logs a block that was never rated, so its minutes are not lost.
    func keepPendingBlock() {
        resolvePendingBlock(as: .good)
    }

    func recordCompletedWork(minutes: Int, start: Date? = nil, end: Date = Date(), profileID: UUID? = nil) {
        keepPendingBlock()
        let project = projectLibrary?.project(for: currentProjectID)
        pendingBlock = FocusBlockLog(
            date: end,
            label: effectiveBlockLabel,
            minutes: minutes,
            outcome: .good,
            projectID: project?.id,
            projectName: project?.name,
            start: start,
            profileID: profileID
        )
        save()
    }

    func resolvePendingBlock(as outcome: FocusOutcome, keepLog: Bool = true) {
        guard var block = pendingBlock else { return }
        pendingBlock = nil
        block.outcome = outcome
        if keepLog {
            blockLogs.append(block)
            onBlockLogged?(block)
        } else {
            save()
        }
    }

    func logsToday() -> [FocusBlockLog] {
        logs(since: Calendar.current.startOfDay(for: Date()))
    }

    private func logs(since start: Date) -> [FocusBlockLog] {
        blockLogs.filter { $0.date >= start }
    }

    func focusedMinutesToday() -> Int {
        logsToday()
            .filter { $0.outcome != .skipped }
            .reduce(0) { $0 + $1.minutes }
    }

    func focusDaysThisWeek() -> Int {
        guard let startOfWeek = Calendar.current.date(from: Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) else {
            return 0
        }
        let days = blockLogs
            .filter { $0.date >= startOfWeek && $0.outcome != .skipped }
            .map { Calendar.current.startOfDay(for: $0.date) }
        return Set(days).count
    }

    func weeklyReviewDays() -> [WeeklyFocusDay] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let recent = logs(since: calendar.date(byAdding: .day, value: -6, to: today) ?? today)
        return (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let logs = recent.filter { calendar.isDate($0.date, inSameDayAs: day) && $0.outcome != .skipped }
            let minutes = logs.reduce(0) { $0 + $1.minutes }
            return WeeklyFocusDay(date: day, blocks: logs.count, minutes: minutes)
        }
    }

    func topLabelsThisWeek(limit: Int = 3) -> [(label: String, count: Int)] {
        let calendar = Calendar.current
        guard let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) else {
            return []
        }
        let counts = blockLogs
            .filter { $0.date >= startOfWeek && $0.outcome != .skipped }
            .reduce(into: [String: Int]()) { result, log in
                result[log.label, default: 0] += 1
            }
        return counts
            .sorted { lhs, rhs in
                lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
            }
            .prefix(limit)
            .map { (label: $0.key, count: $0.value) }
    }

    func topProjectsThisWeek(limit: Int = 4) -> [(projectName: String, minutes: Int, blocks: Int)] {
        weeklyProjectBreakdown()
            .prefix(limit)
            .map { (projectName: $0.projectName, minutes: $0.minutes, blocks: $0.blocks) }
    }

    func weeklyProjectBreakdown() -> [ProjectBreakdown] {
        let calendar = Calendar.current
        guard let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) else {
            return []
        }
        struct Bucket { var name: String; var minutes: Int = 0; var blocks: Int = 0 }
        var buckets: [UUID?: Bucket] = [:]
        for log in blockLogs where log.date >= startOfWeek && log.outcome != .skipped {
            let resolvedName: String
            if let id = log.projectID, let live = projectLibrary?.project(for: id) {
                resolvedName = live.name
            } else if let pname = log.projectName, !pname.isEmpty {
                resolvedName = pname
            } else {
                resolvedName = "No Project"
            }
            var bucket = buckets[log.projectID] ?? Bucket(name: resolvedName)
            bucket.name = resolvedName
            bucket.minutes += log.minutes
            bucket.blocks += 1
            buckets[log.projectID] = bucket
        }
        return buckets
            .map { ProjectBreakdown(projectID: $0.key, projectName: $0.value.name, minutes: $0.value.minutes, blocks: $0.value.blocks) }
            .sorted { lhs, rhs in
                if lhs.minutes != rhs.minutes { return lhs.minutes > rhs.minutes }
                return lhs.projectName < rhs.projectName
            }
    }

    struct ProjectDetailStats {
        let projectID: UUID?
        let projectName: String
        let weekMinutes: Int
        let monthMinutes: Int
        let allTimeMinutes: Int
        let totalBlocks: Int
        let goodCount: Int
        let messyCount: Int
        let skippedCount: Int
        let dailyMinutes: [WeeklyFocusDay]
    }

    func detailStats(for projectID: UUID?) -> ProjectDetailStats {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) ?? today
        let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? today

        let projectLogs = blockLogs.filter { $0.projectID == projectID }
        let scoring = projectLogs.filter { $0.outcome != .skipped }

        let weekMins = scoring.filter { $0.date >= startOfWeek }.reduce(0) { $0 + $1.minutes }
        let monthMins = scoring.filter { $0.date >= startOfMonth }.reduce(0) { $0 + $1.minutes }
        let allMins = scoring.reduce(0) { $0 + $1.minutes }

        let good = projectLogs.filter { $0.outcome == .good }.count
        let messy = projectLogs.filter { $0.outcome == .messy }.count
        let skipped = projectLogs.filter { $0.outcome == .skipped }.count

        let recentStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let recent = projectLogs.filter { $0.date >= recentStart }
        let daily: [WeeklyFocusDay] = (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let logs = recent.filter { calendar.isDate($0.date, inSameDayAs: day) && $0.outcome != .skipped }
            let minutes = logs.reduce(0) { $0 + $1.minutes }
            return WeeklyFocusDay(date: day, blocks: logs.count, minutes: minutes)
        }

        let resolvedName: String
        if let id = projectID, let live = projectLibrary?.project(for: id) {
            resolvedName = live.name
        } else if let pname = projectLogs.last?.projectName, !pname.isEmpty {
            resolvedName = pname
        } else {
            resolvedName = "No Project"
        }

        return ProjectDetailStats(
            projectID: projectID,
            projectName: resolvedName,
            weekMinutes: weekMins,
            monthMinutes: monthMins,
            allTimeMinutes: allMins,
            totalBlocks: projectLogs.count,
            goodCount: good,
            messyCount: messy,
            skippedCount: skipped,
            dailyMinutes: daily
        )
    }

    func weeklyPromptContext() -> String {
        let calendar = Calendar.current
        guard let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) else {
            return "No data for this week."
        }
        let weekLogs = blockLogs.filter { $0.date >= startOfWeek }
        if weekLogs.isEmpty {
            return "No focus blocks recorded this week."
        }

        var byDay: [Date: [FocusBlockLog]] = [:]
        for log in weekLogs {
            let day = calendar.startOfDay(for: log.date)
            byDay[day, default: []].append(log)
        }

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "EEEE"

        var lines: [String] = []
        if let focus = priorities.first(where: { !$0.isEmpty }) {
            lines.append("Primary focus this week: \(focus)")
        }
        let totalBlocks = weekLogs.count
        let goodCount = weekLogs.filter { $0.outcome == .good }.count
        let messyCount = weekLogs.filter { $0.outcome == .messy }.count
        let skippedCount = weekLogs.filter { $0.outcome == .skipped }.count
        let totalMinutes = weekLogs.filter { $0.outcome != .skipped }.reduce(0) { $0 + $1.minutes }
        lines.append("Totals: \(totalBlocks) blocks, \(totalMinutes) focused minutes, \(goodCount) good, \(messyCount) messy, \(skippedCount) skipped.")

        lines.append("")
        lines.append("Daily breakdown:")
        for day in byDay.keys.sorted() {
            let logs = byDay[day] ?? []
            let dayName = dayFormatter.string(from: day)
            let mins = logs.filter { $0.outcome != .skipped }.reduce(0) { $0 + $1.minutes }
            let outcomes = logs.map { "\($0.label) (\($0.outcome.rawValue.lowercased()), \($0.minutes)m)" }.joined(separator: "; ")
            lines.append("- \(dayName): \(logs.count) blocks, \(mins)m — \(outcomes)")
        }

        let projects = weeklyProjectBreakdown()
        if !projects.isEmpty {
            lines.append("")
            lines.append("By project:")
            for p in projects {
                lines.append("- \(p.projectName): \(p.minutes)m across \(p.blocks) blocks")
            }
        }

        return lines.joined(separator: "\n")
    }

    /// Loads the history file, or moves logs kept in UserDefaults into it.
    private func loadLogs(legacy: [FocusBlockLog]?) {
        do {
            if let stored = try logStore.load() {
                // UserDefaults only holds logs the file may lack: from an
                // older version, or from a write that failed.
                let known = Set(stored.map(\.id))
                let missing = (legacy ?? []).filter { !known.contains($0.id) }
                logsAreOnDisk = true
                blockLogs = missing.isEmpty ? stored : (stored + missing).sorted { $0.date < $1.date }
                saveLogs()
                return
            }
        } catch {
            do {
                let moved = try logStore.quarantine()
                report("Focus history was unreadable. It was kept as \(moved.lastPathComponent).", error)
            } catch {
                report("Focus history is unreadable and could not be moved aside.", error)
                return
            }
        }
        saveLogs()
    }

    private func saveLogs() {
        do {
            try logStore.save(blockLogs)
            logsAreOnDisk = true
        } catch {
            logsAreOnDisk = false
            report("Focus history could not be saved to disk.", error)
        }
        save()
    }

    private func report(_ message: String, _ error: Error) {
        NSLog("FocusJournal: %@ %@", message, String(describing: error))
        storageError = message
    }

    private func save() {
        let state = FocusJournalState(
            day: day,
            priorities: priorities,
            dailyGoal: dailyGoal,
            currentBlockLabel: currentBlockLabel,
            previousFocus: previousFocus,
            blockLogs: logsAreOnDisk ? nil : blockLogs,
            currentProjectID: currentProjectID
        )
        if let data = try? JSONEncoder().encode(state) {
            ud.set(data, forKey: key)
        }
    }
}
