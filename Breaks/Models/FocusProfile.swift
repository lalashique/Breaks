//
//  FocusProfile.swift
//  Breaks
//
//  Profiles such as Work or Personal. A profile decides which Obsidian vault
//  a focus block is saved to; projects still describe what the block was about.
//

import Foundation
import Combine

struct FocusProfile: Identifiable, Codable, Equatable {
    static let defaultHeading = "## Focus"

    var id = UUID()
    var name: String
    var savesToNotes = true
    /// Security-scoped bookmark: the sandbox forgets the chosen folder otherwise.
    var vaultBookmark: Data?
    /// For display only; the bookmark follows the folder when it moves.
    var vaultPath: String?
    var heading = FocusProfile.defaultHeading
    var usesVaultSettings = true
    /// Used when `usesVaultSettings` is off.
    var customFolder = ""
    var customFormat = ObsidianVault.defaultFormat
    var createsMissingNote = false

    var isReadyToSave: Bool { savesToNotes && vaultBookmark != nil }
}

@MainActor
final class FocusProfileLibrary: ObservableObject {
    @Published private(set) var profiles: [FocusProfile] { didSet { save() } }
    /// Given to the next focus block that starts. Nil only when there are no profiles.
    @Published private(set) var activeID: UUID? { didSet { save() } }

    private struct Stored: Codable {
        var profiles: [FocusProfile]
        var activeID: UUID?
    }

    private let ud = UserDefaults.shared
    private let key = "focusProfileLibrary"

    init() {
        let stored = ud.data(forKey: key).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        profiles = stored?.profiles ?? []
        activeID = stored?.activeID
    }

    var active: FocusProfile? { profile(for: activeID) }

    func profile(for id: UUID?) -> FocusProfile? {
        guard let id else { return nil }
        return profiles.first { $0.id == id }
    }

    @discardableResult
    func add(name: String) -> FocusProfile {
        let profile = FocusProfile(name: name.nilIfBlank ?? "New profile")
        profiles.append(profile)
        if activeID == nil { activeID = profile.id }
        return profile
    }

    func update(_ profile: FocusProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }),
              profiles[index] != profile else { return }
        profiles[index] = profile
    }

    func setActive(_ id: UUID) {
        guard profile(for: id) != nil else { return }
        activeID = id
    }

    func remove(_ id: UUID) {
        profiles.removeAll { $0.id == id }
        if activeID == id { activeID = profiles.first?.id }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(Stored(profiles: profiles, activeID: activeID)) {
            ud.set(data, forKey: key)
        }
    }
}
