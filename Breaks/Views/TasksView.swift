//
//  TasksView.swift
//  Breaks
//
//  Task page: add/edit form and the task list.
//

import SwiftUI

struct TasksView: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var tasks: FocusTaskLibrary
    @ObservedObject var projects: FocusProjectLibrary
    let accentColor: Color
    @Binding var showing: Bool
    @State private var editing: FocusTask?

    private let rowHeight: CGFloat = 58
    private let rowSpacing: CGFloat = 8
    private var ordered: [FocusTask] { tasks.openTasks + tasks.doneTasks }

    var body: some View {
        VStack(spacing: 12) {
            header
            TaskForm(projects: projects, editing: editing, accentColor: accentColor, onCancel: { editing = nil }) { draft in
                save(draft)
            }
            // A fresh form per target resets its fields.
            .id(editing?.id)

            if ordered.isEmpty {
                Text("No tasks yet. Add one, then pick it to focus on it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 14)
            } else {
                list
            }

            if !tasks.doneTasks.isEmpty {
                HStack {
                    Spacer()
                    FooterLink(title: "Clear completed", systemImage: "checkmark.circle") {
                        if let editing, tasks.task(for: editing.id)?.isDone == true { self.editing = nil }
                        tasks.clearDone()
                    }
                }
            }
        }
        .padding(16)
    }

    private var header: some View {
        HStack {
            Text("Tasks").font(.system(size: 17, weight: .bold))
            Spacer()
            Button { showing = false } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
            }
            .buttonStyle(ToolbarIconStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .help("Close")
            .accessibilityLabel("Close")
        }
    }

    private var list: some View {
        let count = CGFloat(ordered.count)
        return ScrollView {
            VStack(spacing: rowSpacing) {
                ForEach(ordered) { task in
                    TaskRow(
                        task: task,
                        project: projects.project(for: task.projectID),
                        isActive: task.id == tasks.activeID,
                        canMoveUp: !task.isDone && task.id != tasks.openTasks.first?.id,
                        canMoveDown: !task.isDone && task.id != tasks.openTasks.last?.id,
                        accentColor: accentColor,
                        onSelect: { timer.selectTask(task.id == tasks.activeID ? nil : task.id) },
                        onToggleDone: { timer.setTask(task.id, done: !task.isDone) },
                        onMove: { tasks.move(task.id, by: $0) },
                        onEdit: { editing = task },
                        onDelete: {
                            if editing?.id == task.id { editing = nil }
                            tasks.remove(task.id)
                        }
                    )
                    .frame(height: rowHeight)
                }
            }
        }
        // A scroll view has no natural height, so size it to its rows up to a cap.
        .frame(height: min(count * (rowHeight + rowSpacing) - rowSpacing, 256))
    }

    private func save(_ draft: TaskForm.Draft) {
        let projectID = draft.project.nilIfBlank.map { projects.findOrCreate(name: $0).id }
        if let editing {
            timer.updateTask(editing.id, title: draft.title, projectID: projectID, estimate: draft.estimate)
            self.editing = nil
        } else {
            tasks.add(title: draft.title, projectID: projectID, estimate: draft.estimate)
        }
    }
}

// MARK: - Form

private struct TaskForm: View {
    struct Draft {
        var title = ""
        var project = ""
        var estimate = 1
    }

    @ObservedObject var projects: FocusProjectLibrary
    let isEditing: Bool
    let accentColor: Color
    let onCancel: () -> Void
    let onSave: (Draft) -> Void
    @State private var draft: Draft
    @FocusState private var titleFocused: Bool

    init(projects: FocusProjectLibrary, editing: FocusTask?, accentColor: Color,
         onCancel: @escaping () -> Void, onSave: @escaping (Draft) -> Void) {
        self.projects = projects
        self.isEditing = editing != nil
        self.accentColor = accentColor
        self.onCancel = onCancel
        self.onSave = onSave
        _draft = State(initialValue: editing.map {
            Draft(title: $0.title, project: projects.project(for: $0.projectID)?.name ?? "", estimate: $0.estimate)
        } ?? Draft())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Task name…", text: $draft.title)
                .font(.system(size: 14, weight: .medium))
                .focused($titleFocused)
                .onSubmit(submit)
            HStack(spacing: 6) {
                TextField("Project tag (optional)", text: $draft.project)
                    .font(.system(size: 12))
                    .onSubmit(submit)
                if !projects.activeProjects.isEmpty {
                    Menu {
                        ForEach(projects.activeProjects) { project in
                            Button(project.name) { draft.project = project.name }
                        }
                    } label: {
                        Image(systemName: "tag")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Pick a project")
                }
            }
            Rectangle().fill(Color.ink.opacity(0.08)).frame(height: 0.5)
            HStack(spacing: 8) {
                Text("Est. sessions")
                    .font(.system(size: 9, weight: .bold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                stepButton("minus", by: -1)
                Text("\(draft.estimate)")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .frame(width: 20)
                stepButton("plus", by: 1)
                if isEditing {
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(action: submit) {
                    Text(isEditing ? "Save" : "Add")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(canSave ? AnyShapeStyle(Color.onInk) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.ink.opacity(canSave ? 1 : 0.08)))
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(!canSave)
            }
        }
        .textFieldStyle(.plain)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.ink.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ink.opacity(0.07)))
        .onAppear { titleFocused = true }
    }

    private var canSave: Bool { draft.title.nilIfBlank != nil }

    private func stepButton(_ symbol: String, by delta: Int) -> some View {
        let next = draft.estimate + delta
        return Button { draft.estimate = next } label: {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.ink.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!FocusTask.estimateRange.contains(next))
        .accessibilityLabel(delta > 0 ? "More sessions" : "Fewer sessions")
    }

    private func submit() {
        guard canSave else { return }
        onSave(draft)
        draft = Draft()
        titleFocused = true
    }
}

// MARK: - Row

private struct TaskRow: View {
    let task: FocusTask
    let project: FocusProject?
    let isActive: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let accentColor: Color
    let onSelect: () -> Void
    let onToggleDone: () -> Void
    let onMove: (Int) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggleDone) {
                Image(systemName: task.isDone ? "checkmark.square.fill" : "square")
                    .font(.system(size: 17))
                    .foregroundStyle(task.isDone ? AnyShapeStyle(accentColor) : AnyShapeStyle(.secondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isDone ? "Mark as not done" : "Mark as done")

            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .semibold))
                        .strikethrough(task.isDone)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        if let project {
                            ProjectBadge(name: project.name, color: project.color ?? accentColor)
                        }
                        SessionDots(completed: task.completedSessions, total: task.estimate)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(task.isDone)
            .help(isActive ? "Stop focusing on this task" : "Focus on this task")
            .accessibilityAddTraits(isActive ? .isSelected : [])

            Menu {
                Button("Edit", action: onEdit)
                Button("Move up") { onMove(-1) }.disabled(!canMoveUp)
                Button("Move down") { onMove(1) }.disabled(!canMoveDown)
                Divider()
                Button("Delete", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Task options")
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.ink.opacity(isActive ? 0.11 : 0.04)))
        .overlay(alignment: .leading) {
            if isActive {
                Capsule().fill(accentColor).frame(width: 3, height: 20)
            }
        }
        .opacity(task.isDone ? 0.5 : 1)
    }
}

// MARK: - Session Dots

/// Completed sessions against the estimate. Going over shows only in the count,
/// and large estimates drop the dots so the count always fits.
struct SessionDots: View {
    let completed: Int
    let total: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<(total <= 6 ? total : 0), id: \.self) { index in
                Circle()
                    .fill(Color.ink.opacity(index < completed ? 1 : 0.18))
                    .frame(width: 5, height: 5)
            }
            Text("\(completed)/\(total)")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(completed) of \(total) sessions")
    }
}
