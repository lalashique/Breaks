//
//  ProfileViews.swift
//  Breaks
//
//  Profile switcher and save status for the popover, and the Profiles
//  settings page.
//

import SwiftUI
import AppKit

// MARK: - Popover

struct ProfileMenu: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var profiles: FocusProfileLibrary

    var body: some View {
        Menu {
            ForEach(profiles.profiles) { profile in
                Button { profiles.setActive(profile.id) } label: {
                    if profile.id == profiles.activeID {
                        Label(profile.name, systemImage: "checkmark")
                    } else {
                        Text(profile.name)
                    }
                }
            }
            if let block = profiles.profile(for: timer.blockProfileID), block.id != profiles.activeID {
                Divider()
                Text("The current block stays in \(block.name)")
            }
        } label: {
            Label(profiles.active?.name ?? "Profile", systemImage: "person.crop.circle")
                .font(.caption2)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
        .tint(.secondary)
        .frame(maxWidth: 130)
        .fixedSize()
        .help("Profile for the next focus block")
    }
}

/// Only takes up space while a block could not be saved to its daily note.
struct NoteSavingStatus: View {
    @ObservedObject var profiles: FocusProfileLibrary
    @ObservedObject var notes: DailyNoteExporter

    var body: some View {
        ForEach(profiles.profiles.filter { notes.status[$0.id] != nil }) { profile in
            NoteStatusLabel(profile: profile, status: notes.status[profile.id]!,
                            count: notes.waitingCount(for: profile.id))
                .font(.caption2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct NoteStatusLabel: View {
    let profile: FocusProfile
    let status: DailyNoteExporter.Status
    let count: Int

    private var blocks: String { count == 1 ? "1 block" : "\(count) blocks" }

    var body: some View {
        Group {
            switch status {
            case .waitingForNote(let path):
                Label("\(profile.name): \(blocks) waiting until \(path) exists", systemImage: "clock")
                    .foregroundStyle(.secondary)
            case .failed(let reason):
                Label("\(profile.name): \(blocks) not saved. \(reason)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Settings

struct ProfilesTab: View {
    @ObservedObject var profiles: FocusProfileLibrary
    @ObservedObject var notes: DailyNoteExporter

    var body: some View {
        Section {
            if profiles.profiles.isEmpty {
                Text("Add a profile such as Work or Personal and choose its vault. Finished focus blocks are then added to that vault's daily note.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Picker("Profile for the next block", selection: Binding(
                    get: { profiles.activeID },
                    set: { if let id = $0 { profiles.setActive(id) } }
                )) {
                    ForEach(profiles.profiles) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            Button {
                profiles.add(name: profiles.profiles.isEmpty ? "Work" : "New profile")
            } label: {
                Label("Add profile", systemImage: "plus")
            }
        } footer: {
            Text("Projects, tasks and statistics are shared by all profiles.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }

        ForEach(profiles.profiles) { profile in
            ProfileSection(profile: profile, profiles: profiles, notes: notes)
        }
    }
}

private struct ProfileSection: View {
    let profile: FocusProfile
    @ObservedObject var profiles: FocusProfileLibrary
    @ObservedObject var notes: DailyNoteExporter
    @State private var problem: String?
    @State private var todayPath: Result<String, Error>?
    @State private var confirmsDelete = false

    var body: some View {
        Section {
            CommitTextField(title: "Name", value: profile.name) { text in
                if let name = text.nilIfBlank { change { $0.name = name } }
            }
            Toggle("Save focus blocks to Obsidian", isOn: binding(\.savesToNotes))
            if profile.savesToNotes { savingControls }
            Button("Delete profile…", role: .destructive) { confirmsDelete = true }
                .confirmationDialog("Delete the profile \(profile.name)?", isPresented: $confirmsDelete) {
                    Button("Delete", role: .destructive) {
                        profiles.remove(profile.id)
                        notes.discard(for: profile.id)
                    }
                } message: {
                    Text(waiting == 0
                         ? "Your notes and statistics are kept."
                         : "\(waiting) waiting to be saved will not be added to a note. Your notes and statistics are kept.")
                }
        } header: {
            Text(profile.name)
        }
        .onAppear(perform: refreshPath)
        .onChange(of: profile) { _ in
            refreshPath()
            notes.flush()
        }
    }

    private var waiting: Int { notes.waitingCount(for: profile.id) }

    @ViewBuilder
    private var savingControls: some View {
        LabeledContent("Vault") {
            HStack {
                Text(profile.vaultPath.map { ($0 as NSString).lastPathComponent } ?? "None")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(profile.vaultPath ?? "")
                Button("Choose…", action: chooseVault)
            }
        }
        if let problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
        CommitTextField(title: "Heading", value: profile.heading) { text in
            change { $0.heading = NoteHeading(text.nilIfBlank ?? FocusProfile.defaultHeading).markdown }
        }
        Toggle("Use the vault's daily note settings", isOn: binding(\.usesVaultSettings))
        if !profile.usesVaultSettings {
            CommitTextField(title: "Folder", value: profile.customFolder) { text in
                change { $0.customFolder = text.trimmingCharacters(in: .whitespaces) }
            }
            CommitTextField(title: "Date format", value: profile.customFormat) { text in
                change { $0.customFormat = text.nilIfBlank ?? ObsidianVault.defaultFormat }
            }
        }
        if profile.vaultBookmark != nil, let todayPath {
            switch todayPath {
            case .success(let path):
                LabeledContent("Today's note") {
                    Text(path).foregroundStyle(.secondary).textSelection(.enabled)
                }
            case .failure(let error):
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        Toggle(isOn: binding(\.createsMissingNote)) {
            Text("Create the note if missing")
            Text("Off: blocks wait until you create the note in Obsidian.")
        }
        if let status = notes.status[profile.id] {
            NoteStatusLabel(profile: profile, status: status, count: waiting)
                .font(.caption)
            HStack {
                if case .waitingForNote = status {
                    Button("Create missing notes") { notes.flush(creatingNotesFor: profile.id) }
                } else {
                    Button("Try again") { notes.flush() }
                }
                Button("Discard waiting blocks", role: .destructive) { notes.discard(for: profile.id) }
            }
        }
    }

    private func change(_ edit: (inout FocusProfile) -> Void) {
        guard var current = profiles.profile(for: profile.id) else { return }
        edit(&current)
        profiles.update(current)
    }

    private func binding(_ key: WritableKeyPath<FocusProfile, Bool>) -> Binding<Bool> {
        Binding(get: { profile[keyPath: key] }, set: { value in change { $0[keyPath: key] = value } })
    }

    private func refreshPath() {
        todayPath = profile.vaultBookmark == nil ? nil : notes.todayPath(for: profile)
    }

    private func chooseVault() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use Vault"
        panel.message = "Choose the Obsidian vault for \(profile.name)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bookmark = try ObsidianVault.bookmark(for: url)
            problem = ObsidianVault(root: url).hasObsidianFolder
                ? nil
                : "This folder has no Obsidian settings. Choose the vault's top folder unless this is intended."
            change {
                $0.vaultBookmark = bookmark
                $0.vaultPath = url.path
            }
        } catch {
            problem = "Access to the folder could not be kept: \(error.localizedDescription)"
        }
    }
}

/// Reports the text on Return or when the field loses focus, so a half-typed
/// heading or folder is never used for saving.
private struct CommitTextField: View {
    let title: String
    let value: String
    let commit: (String) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $draft)
            .focused($focused)
            .onAppear { draft = value }
            .onChange(of: value) { draft = $0 }
            .onSubmit(finish)
            .onChange(of: focused) { if !$0 { finish() } }
            .onDisappear { if draft != value { commit(draft) } }
    }

    private func finish() {
        guard draft != value else { return }
        commit(draft)
        // Back to the stored value; `onChange` follows if the text was accepted.
        draft = value
    }
}
