//
//  VaultPicker.swift
//  Breaks
//
//  Asks for a vault folder. Used by Settings and the welcome pages.
//

import AppKit

struct PickedVault {
    let bookmark: Data
    let path: String
    /// Set when the folder doesn't look like a vault.
    let warning: String?

    init(url: URL) throws {
        bookmark = try ObsidianVault.bookmark(for: url)
        path = url.path
        warning = ObsidianVault(root: url).hasObsidianFolder
            ? nil
            : "This folder has no Obsidian settings. Choose the vault's top folder unless this is intended."
    }
}

enum VaultPicker {
    struct AccessError: LocalizedError {
        let reason: String
        var errorDescription: String? { "Access to the folder could not be kept: \(reason)" }
    }

    /// Nil when the user cancels.
    static func choose(for name: String) throws -> PickedVault? {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use Vault"
        panel.message = "Choose the Obsidian vault for \(name)."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do { return try PickedVault(url: url) }
        catch { throw AccessError(reason: error.localizedDescription) }
    }
}
