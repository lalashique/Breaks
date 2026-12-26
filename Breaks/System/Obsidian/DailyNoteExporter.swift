//
//  DailyNoteExporter.swift
//  Breaks
//
//  Saves finished focus blocks to the daily note of their profile's vault.
//  Lines wait in a stored queue until they are in the note.
//

import Foundation
import Combine

@MainActor
final class DailyNoteExporter: ObservableObject {
    struct Entry: Codable, Identifiable, Equatable {
        /// Same as the focus block's id.
        let id: UUID
        let profileID: UUID
        let date: Date
        let line: String
    }

    enum Status: Equatable {
        /// Path of the daily note that does not exist yet.
        case waitingForNote(String)
        case failed(String)
    }

    @Published private(set) var entries: [Entry] { didSet { save() } }
    @Published private(set) var status: [UUID: Status] = [:]

    private let profiles: FocusProfileLibrary
    private let ud = UserDefaults.shared
    private let key = "dailyNoteQueue"
    private var retry: Timer?

    init(profiles: FocusProfileLibrary) {
        self.profiles = profiles
        entries = ud.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    deinit { retry?.invalidate() }

    func waitingCount(for profileID: UUID) -> Int {
        entries.filter { $0.profileID == profileID }.count
    }

    func add(_ block: FocusBlockLog) {
        guard let profile = profiles.profile(for: block.profileID), profile.isReadyToSave,
              !entries.contains(where: { $0.id == block.id }) else { return }
        entries.append(Entry(id: block.id, profileID: profile.id, date: block.date, line: Self.line(for: block)))
        flush()
    }

    /// Tries to save everything that waits. `creatingNotesFor` also creates
    /// the missing daily notes of that profile.
    func flush(creatingNotesFor forcedID: UUID? = nil) {
        var results: [UUID: Status] = [:]
        for id in Set(entries.map(\.profileID)) {
            guard let profile = profiles.profile(for: id), profile.isReadyToSave else { continue }
            results[id] = save(profile, creatingNotes: profile.createsMissingNote || id == forcedID)
        }
        if status != results { status = results }
        scheduleRetry()
    }

    func discard(for profileID: UUID) {
        entries.removeAll { $0.profileID == profileID }
        flush()
    }

    func discardToday() {
        entries.removeAll { Calendar.current.isDateInToday($0.date) }
        flush()
    }

    /// "Daily/2026-12-26.md", or the reason it cannot be worked out.
    func todayPath(for profile: FocusProfile) -> Result<String, Error> {
        Result {
            try ObsidianVault.open(profile) { vault, _ in
                try vault.notePath(for: Date(), in: vault.dailyNotes(for: profile))
            }
        }
    }

    private func save(_ profile: FocusProfile, creatingNotes: Bool) -> Status? {
        do {
            return try ObsidianVault.open(profile) { vault, newBookmark in
                if newBookmark != nil || vault.root.path != profile.vaultPath {
                    var moved = profile
                    moved.vaultBookmark = newBookmark ?? profile.vaultBookmark
                    moved.vaultPath = vault.root.path
                    profiles.update(moved)
                }
                let notes = try vault.dailyNotes(for: profile)
                let heading = NoteHeading(profile.heading)
                let days = Dictionary(grouping: entries.filter { $0.profileID == profile.id }) {
                    Calendar.current.startOfDay(for: $0.date)
                }
                var outcome: Status?
                for day in days.keys.sorted() {
                    let waiting = days[day]!.sorted { $0.date < $1.date }
                    do {
                        switch try vault.append(waiting.map(\.line), under: heading, on: day,
                                                notes: notes, createIfMissing: creatingNotes) {
                        case .saved:
                            let saved = Set(waiting.map(\.id))
                            entries.removeAll { saved.contains($0.id) }
                        case .noteMissing:
                            if case .failed = outcome { break }
                            outcome = .waitingForNote(try vault.notePath(for: day, in: notes))
                        }
                    } catch {
                        outcome = failure(error)
                    }
                }
                return outcome
            }
        } catch {
            return failure(error)
        }
    }

    private func failure(_ error: Error) -> Status {
        NSLog("DailyNoteExporter: %@", String(describing: error))
        return .failed(error.localizedDescription)
    }

    /// Runs only while something waits, so it costs nothing otherwise.
    private func scheduleRetry() {
        guard !status.isEmpty else {
            retry?.invalidate()
            retry = nil
            return
        }
        guard retry == nil else { return }
        let timer = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.flush() }
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        retry = timer
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { ud.set(data, forKey: key) }
    }

    // MARK: Line format

    /// "- 09:30–09:55 (25 min) Draft report #project-x, Good"
    static func line(for block: FocusBlockLog) -> String {
        let clock = MomentFormat(pattern: "HH:mm")
        let end = block.date
        // A block resumed on a later day has no meaningful start time.
        let start = block.start.flatMap { Calendar.current.isDate($0, inSameDayAs: end) ? $0 : nil }
            ?? end.addingTimeInterval(-Double(block.minutes * 60))
        let label = block.label.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        let tag = block.projectName.flatMap(tag(for:)).map { " #\($0)" } ?? ""
        return "- \(clock.string(from: start))–\(clock.string(from: end)) (\(block.minutes) min) \(label)\(tag), \(block.outcome.rawValue)"
    }

    /// Obsidian tags allow no spaces and need at least one non-digit.
    static func tag(for name: String) -> String? {
        let words = name.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "_") }
        let tag = words.joined(separator: "-")
        guard !tag.isEmpty else { return nil }
        return tag.allSatisfy { $0.isNumber || $0 == "-" } ? "project-\(tag)" : tag
    }
}
