//
//  OnboardingState.swift
//  Breaks
//
//  What the user entered on the welcome pages. It lives outside the popover
//  because opening the folder picker can close it.
//

import Foundation
import Combine

@MainActor
final class OnboardingState: ObservableObject {
    enum Step: Int, CaseIterable { case welcome, rhythm, obsidian, permissions }

    static let shared = OnboardingState()

    @Published var step: Step = .welcome
    /// Becomes a real profile only when the user finishes with a vault chosen.
    @Published var profile = FocusProfile(name: "Work")
    @Published var vaultMessage: String?

    func restart() {
        step = .welcome
        profile = FocusProfile(name: "Work")
        vaultMessage = nil
    }

    func use(_ vault: PickedVault) {
        profile.vaultBookmark = vault.bookmark
        profile.vaultPath = vault.path
        vaultMessage = vault.warning
    }

    func removeVault() {
        profile.vaultBookmark = nil
        profile.vaultPath = nil
        vaultMessage = nil
    }

    /// Adds the profile if a vault was chosen, and uses it for the next block.
    func saveProfile(to library: FocusProfileLibrary) {
        guard profile.vaultBookmark != nil else { return }
        profile.name = profile.name.nilIfBlank ?? "Work"
        profile.heading = NoteHeading(profile.heading.nilIfBlank ?? FocusProfile.defaultHeading).markdown
        var saved = library.add(name: profile.name)
        profile.id = saved.id
        saved = profile
        library.update(saved)
        library.setActive(saved.id)
    }
}
