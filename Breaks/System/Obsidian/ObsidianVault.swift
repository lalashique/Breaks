//
//  ObsidianVault.swift
//  Breaks
//
//  Finds, reads and writes the daily notes of one vault.
//

import Foundation

enum VaultError: LocalizedError {
    case unavailable
    case unreadableSettings
    case notDownloaded(String)
    case notText(String)
    case missingTemplate(String)
    case needsTemplater
    case invalidPath(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: return "The vault folder can't be opened. Check that it still exists, or choose it again."
        case .unreadableSettings: return "The vault's daily note settings can't be read."
        case .notDownloaded(let name): return "\(name) is still downloading from iCloud."
        case .notText(let name): return "\(name) isn't plain text, so it was left alone."
        case .missingTemplate(let name): return "The daily note template \(name) can't be found."
        case .needsTemplater: return "The daily template uses Templater, so the note has to be created in Obsidian."
        case .invalidPath(let path): return "\(path) isn't a usable note name."
        }
    }
}

struct ObsidianVault {
    static let defaultFormat = "YYYY-MM-DD"

    struct DailyNotes: Equatable {
        var folder = ""
        var format = ObsidianVault.defaultFormat
        var template: String?
    }

    enum AppendResult: Equatable { case saved, noteMissing }

    let root: URL

    var hasObsidianFolder: Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent(".obsidian").path)
    }

    // MARK: Daily note settings

    /// Obsidian only writes this file once the defaults have been changed.
    func dailyNotes() throws -> DailyNotes {
        struct Stored: Decodable { var folder: String?; var format: String?; var template: String? }
        let url = root.appendingPathComponent(".obsidian/daily-notes.json")
        guard try isPresent(url) else { return DailyNotes() }
        guard let stored = try? JSONDecoder().decode(Stored.self, from: Data(contentsOf: url)) else {
            throw VaultError.unreadableSettings
        }
        return DailyNotes(folder: stored.folder ?? "",
                          format: stored.format?.nilIfBlank ?? Self.defaultFormat,
                          template: stored.template?.nilIfBlank)
    }

    func dailyNotes(for profile: FocusProfile) throws -> DailyNotes {
        var notes = try dailyNotes()
        if !profile.usesVaultSettings {
            notes.folder = profile.customFolder
            notes.format = profile.customFormat.nilIfBlank ?? Self.defaultFormat
        }
        return notes
    }

    /// Path inside the vault, such as "Daily/2026-12-26.md".
    func notePath(for date: Date, in notes: DailyNotes) throws -> String {
        let path = notes.folder + "/" + MomentFormat(pattern: notes.format).string(from: date)
        let parts = path.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !parts.isEmpty, !parts.contains(".."), !parts.contains(".") else { throw VaultError.invalidPath(path) }
        return parts.joined(separator: "/") + ".md"
    }

    // MARK: Writing

    func append(_ lines: [String], under heading: NoteHeading, on date: Date,
                notes: DailyNotes, createIfMissing: Bool) throws -> AppendResult {
        guard FileManager.default.fileExists(atPath: root.path) else { throw VaultError.unavailable }
        // A linked note must be written through the link, not replaced by a copy.
        let url = root.appendingPathComponent(try notePath(for: date, in: notes)).resolvingSymlinksInPath()
        var starting: Data?
        if try !isPresent(url) {
            guard createIfMissing else { return .noteMissing }
            starting = try newNote(named: url.deletingPathExtension().lastPathComponent, on: date, template: notes.template)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }

        var coordinationError: NSError?
        var result: Result<Void, Error> = .success(())
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { url in
            result = Result { try insert(lines, under: heading, into: url, starting: starting) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
        return .saved
    }

    private func insert(_ lines: [String], under heading: NoteHeading, into url: URL, starting: Data?) throws {
        let original = try starting ?? Data(contentsOf: url)
        let document: DailyNoteDocument
        do { document = try DailyNoteDocument(data: original) } catch { throw VaultError.notText(url.lastPathComponent) }
        guard let updated = document.adding(lines, under: heading) else { return }
        if starting != nil {
            // Never replaces a note that appeared in the meantime.
            try updated.write(to: url, options: .withoutOverwriting)
            return
        }
        // An atomic write makes a new file, so carry over what belongs to the
        // old one. The text is saved by then, so problems here are only logged.
        let created = try FileManager.default.attributesOfItem(atPath: url.path)[.creationDate]
        let extended = Self.extendedAttributes(of: url)
        try updated.write(to: url, options: .atomic)
        if let created {
            do { try FileManager.default.setAttributes([.creationDate: created], ofItemAtPath: url.path) }
            catch { NSLog("ObsidianVault: creation date not kept: %@", String(describing: error)) }
        }
        for (name, value) in extended {
            let status = value.withUnsafeBytes { setxattr(url.path, name, $0.baseAddress, value.count, 0, 0) }
            if status != 0 { NSLog("ObsidianVault: attribute %@ not kept, errno %d", name, errno) }
        }
    }

    /// Finder tags and similar metadata.
    private static func extendedAttributes(of url: URL) -> [String: Data] {
        let size = listxattr(url.path, nil, 0, 0)
        guard size > 0 else { return [:] }
        var names = [UInt8](repeating: 0, count: size)
        let listed = names.withUnsafeMutableBytes {
            listxattr(url.path, $0.baseAddress?.assumingMemoryBound(to: CChar.self), size, 0)
        }
        guard listed > 0 else { return [:] }
        var result: [String: Data] = [:]
        for name in names.prefix(listed).split(separator: 0).map({ String(decoding: $0, as: UTF8.self) }) {
            let length = getxattr(url.path, name, nil, 0, 0, 0)
            guard length >= 0 else { continue }
            var value = Data(count: length)
            let read = value.withUnsafeMutableBytes { getxattr(url.path, name, $0.baseAddress, length, 0, 0) }
            if read == length { result[name] = value }
        }
        return result
    }

    /// Fills in the placeholders of Obsidian's own daily note templates.
    private func newNote(named title: String, on date: Date, template: String?) throws -> Data {
        guard let template else { return Data() }
        let name = template.hasSuffix(".md") ? template : template + ".md"
        let url = root.appendingPathComponent(name)
        guard try isPresent(url) else { throw VaultError.missingTemplate(name) }
        guard var text = String(data: try Data(contentsOf: url), encoding: .utf8) else { throw VaultError.notText(name) }
        guard !text.contains("<%") else { throw VaultError.needsTemplater }
        let pattern = try NSRegularExpression(pattern: #"\{\{\s*(title|date|time)\s*(?::([^}]*))?\}\}"#, options: .caseInsensitive)
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let key = Range(match.range(at: 1), in: text) else { continue }
            let format = Range(match.range(at: 2), in: text).map { String(text[$0]) }
            let value: String
            switch text[key].lowercased() {
            case "title": value = title
            case "time": value = MomentFormat(pattern: format ?? "HH:mm").string(from: Date())
            default: value = MomentFormat(pattern: format ?? Self.defaultFormat).string(from: date)
            }
            text.replaceSubrange(whole, with: value)
        }
        return Data(text.utf8)
    }

    /// Reading a file that only exists in iCloud would block the app, so ask
    /// for the download and try again later.
    private func isPresent(_ url: URL) throws -> Bool {
        let fm = FileManager.default
        let placeholder = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).icloud")
        let exists = fm.fileExists(atPath: url.path)
        let status = exists
            ? try url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
            : nil
        if status == .notDownloaded || (!exists && fm.fileExists(atPath: placeholder.path)) {
            try fm.startDownloadingUbiquitousItem(at: url)
            throw VaultError.notDownloaded(url.lastPathComponent)
        }
        return exists
    }
}

// MARK: - Folder access

extension ObsidianVault {
    static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Opens the profile's vault for the duration of `body`. The second
    /// argument is a new bookmark when the stored one is out of date.
    static func open<T>(_ profile: FocusProfile, _ body: (ObsidianVault, Data?) throws -> T) throws -> T {
        guard let bookmark = profile.vaultBookmark else { throw VaultError.unavailable }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI],
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { throw VaultError.unavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try body(ObsidianVault(root: url), stale ? try? Self.bookmark(for: url) : nil)
    }
}
