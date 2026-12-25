//
//  FocusLogStore.swift
//  Breaks
//
//  Full focus-block history in its own file. It grows without a cap, so it
//  stays out of UserDefaults, which is rewritten on every small journal change.
//

import Foundation

struct FocusLogStore {
    let url: URL

    init(directory: URL? = nil) {
        let folder = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Breaks", isDirectory: true)
        url = folder.appendingPathComponent("focus-log.json")
    }

    /// Returns nil when no history has been written yet.
    func load() throws -> [FocusBlockLog]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode([FocusBlockLog].self, from: Data(contentsOf: url))
    }

    func save(_ logs: [FocusBlockLog]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(logs).write(to: url, options: .atomic)
    }

    /// Moves an unreadable file aside so the next save cannot overwrite it.
    func quarantine() throws -> URL {
        let target = url.deletingLastPathComponent()
            .appendingPathComponent("focus-log-unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }
}
