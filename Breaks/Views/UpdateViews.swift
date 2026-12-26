//
//  UpdateViews.swift
//  Breaks
//
//  The update line in the popover and the Updates section in Settings.
//

import SwiftUI

/// Shown in the popover only while an update is waiting.
struct UpdateNotice: View {
    @ObservedObject var updater: AppUpdater = .shared

    var body: some View {
        if let version = updater.waitingVersion {
            Button { updater.checkNow() } label: {
                Label("Version \(version) is available…", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.plain)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help("See what changed and choose whether to install it")
        }
    }
}

struct UpdatesSection: View {
    @ObservedObject var updater: AppUpdater = .shared

    var body: some View {
        Section("Updates") {
            LabeledContent("Installed version", value: updater.currentVersion)
            if let problem = updater.problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Toggle("Check for updates every day", isOn: Binding(
                    get: { updater.checksAutomatically },
                    set: { updater.checksAutomatically = $0 }
                ))
                .toggleStyle(.switch)
                HStack {
                    Button(updater.waitingVersion.map { "See version \($0)…" } ?? "Check now…") { updater.checkNow() }
                        .disabled(!updater.canCheck)
                    Spacer()
                    if let date = updater.lastCheck {
                        Text("Last checked \(date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Updates are only downloaded and installed after you agree.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
