//
//  ObsidianSetupStep.swift
//  Breaks
//
//  Optional welcome page that connects an Obsidian vault.
//

import SwiftUI

struct ObsidianSetupStep: View {
    @ObservedObject var state: OnboardingState
    @ObservedObject var profiles: FocusProfileLibrary
    @ObservedObject var notes: DailyNoteExporter
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Save to Obsidian")
                    .font(.title3.weight(.semibold))
                Text("Add finished focus blocks to your daily note. Optional: press Continue to skip.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Image(systemName: "folder")
                    .foregroundStyle(accentColor)
                Text(state.profile.vaultPath.map { ($0 as NSString).lastPathComponent } ?? "No vault")
                    .foregroundStyle(state.profile.vaultPath == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(state.profile.vaultPath ?? "")
                Spacer()
                if state.profile.vaultBookmark != nil {
                    Button("Remove", action: state.removeVault)
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(state.profile.vaultBookmark == nil ? "Choose vault…" : "Change…", action: choose)
            }

            if let message = state.vaultMessage {
                warning(message)
            }

            if state.profile.vaultBookmark != nil {
                field("Profile", text: $state.profile.name)
                field("Heading", text: $state.profile.heading)
                Toggle("Create the note if missing", isOn: $state.profile.createsMissingNote)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                switch notes.todayPath(for: state.profile) {
                case .success(let path):
                    Text("Today's note: \(path)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                case .failure(let error):
                    warning(error.localizedDescription)
                }
            }

            Text(footnote)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footnote: String {
        let connected = profiles.profiles.filter(\.isReadyToSave).map(\.name)
        return connected.isEmpty
            ? "Add more vaults, such as Personal, in Settings → Profiles."
            : "Already saving to Obsidian: \(connected.joined(separator: ", ")). A vault chosen here is added as another profile."
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
                .frame(width: 60, alignment: .leading)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func choose() {
        BreaksAppDelegate.withPopoverHidden {
            do {
                if let vault = try VaultPicker.choose(for: state.profile.name) { state.use(vault) }
            } catch {
                state.vaultMessage = error.localizedDescription
            }
        }
    }
}
