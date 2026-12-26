//
//  AppUpdater.swift
//  Breaks
//
//  Self-updates through Sparkle. Nothing is downloaded or installed until the
//  user presses Install in Sparkle's window. Builds made without Sparkle or
//  without a feed address compile and run, and say why they can't update.
//

import AppKit
import Combine
#if canImport(Sparkle)
import Sparkle
#endif

final class AppUpdater: NSObject, ObservableObject {
    static let shared = AppUpdater()

    /// Set when a scheduled check found an update the user hasn't looked at yet.
    @Published private(set) var waitingVersion: String?
    @Published private(set) var canCheck = false
    /// Why this copy can't update itself, if it can't.
    @Published private(set) var problem: String?

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"

#if canImport(Sparkle)
    private var controller: SPUStandardUpdaterController?

    func start() {
        guard controller == nil else { return }
        guard let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String, !feed.isEmpty else {
            problem = "This copy has no update address, so it can't update itself."
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
        do {
            try controller.updater.start()
        } catch {
            problem = "Updates couldn't start: \(error.localizedDescription)"
            NSLog("Updates couldn't start: %@", String(describing: error))
            return
        }
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    var checksAutomatically: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }

    var lastCheck: Date? { controller?.updater.lastUpdateCheckDate }

    /// Checks now, or brings up the update that is already waiting.
    func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
#else
    func start() { problem = "This copy was built without the updater." }
    var checksAutomatically: Bool { get { false } set {} }
    var lastCheck: Date? { nil }
    func checkNow() {}
#endif
}

#if canImport(Sparkle)
extension AppUpdater: SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Scheduled checks never open a window over someone's focus session. The
    /// popover shows a quiet line instead, and pressing it opens the window.
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { waitingVersion = update.displayVersionString }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { waitingVersion = nil }

    func standardUserDriverWillFinishUpdateSession() { waitingVersion = nil }
}
#endif
