//
//  FocusTaskLibrary.swift
//  Breaks
//
//  Tasks with an estimated number of focus sessions. Persisted as JSON.
//

import Foundation
import Combine

struct FocusTask: Identifiable, Codable, Equatable {
    static let estimateRange = 1...12

    var id = UUID()
    var title: String
    var projectID: UUID?
    var estimate: Int
    var completedSessions = 0
    var isDone = false
}

@MainActor
final class FocusTaskLibrary: ObservableObject {
    @Published private(set) var tasks: [FocusTask] { didSet { save() } }
    /// The task credited when a focus session completes.
    @Published private(set) var activeID: UUID? { didSet { save() } }

    private struct Stored: Codable {
        var tasks: [FocusTask]
        var activeID: UUID?
    }

    private let ud = UserDefaults.shared
    private let key = "focusTaskLibrary"

    init() {
        let stored = ud.data(forKey: key).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        tasks = stored?.tasks ?? []
        activeID = stored?.activeID
    }

    var openTasks: [FocusTask] { tasks.filter { !$0.isDone } }
    var doneTasks: [FocusTask] { tasks.filter(\.isDone) }
    var active: FocusTask? { task(for: activeID) }

    func task(for id: UUID?) -> FocusTask? {
        guard let id else { return nil }
        return tasks.first { $0.id == id }
    }

    @discardableResult
    func add(title: String, projectID: UUID?, estimate: Int) -> FocusTask? {
        guard let title = title.nilIfBlank else { return nil }
        let task = FocusTask(title: title, projectID: projectID, estimate: Self.clamp(estimate))
        tasks.append(task)
        return task
    }

    func update(_ id: UUID, title: String, projectID: UUID?, estimate: Int) {
        guard let title = title.nilIfBlank else { return }
        modify(id) {
            $0.title = title
            $0.projectID = projectID
            $0.estimate = Self.clamp(estimate)
        }
    }

    func setActive(_ id: UUID?) {
        activeID = task(for: id)?.id
    }

    func setDone(_ id: UUID, _ done: Bool) {
        modify(id) { $0.isDone = done }
        if done, activeID == id { activeID = nil }
    }

    func addSessions(_ count: Int, to id: UUID?) {
        guard let id else { return }
        modify(id) { $0.completedSessions = max(0, $0.completedSessions + count) }
    }

    func remove(_ id: UUID) {
        tasks.removeAll { $0.id == id }
        if activeID == id { activeID = nil }
    }

    /// Swaps a task with its open neighbour; -1 moves it up, 1 down.
    func move(_ id: UUID, by offset: Int) {
        let open = openTasks.map(\.id)
        guard let from = open.firstIndex(of: id), open.indices.contains(from + offset),
              let a = tasks.firstIndex(where: { $0.id == id }),
              let b = tasks.firstIndex(where: { $0.id == open[from + offset] }) else { return }
        tasks.swapAt(a, b)
    }

    func clearDone() {
        tasks.removeAll(where: \.isDone)
    }

    private static func clamp(_ estimate: Int) -> Int {
        min(max(estimate, FocusTask.estimateRange.lowerBound), FocusTask.estimateRange.upperBound)
    }

    private func modify(_ id: UUID, _ change: (inout FocusTask) -> Void) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        change(&tasks[index])
    }

    private func save() {
        if let data = try? JSONEncoder().encode(Stored(tasks: tasks, activeID: activeID)) {
            ud.set(data, forKey: key)
        }
    }
}
