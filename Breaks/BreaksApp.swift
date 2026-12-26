//
//  BreaksApp.swift
//  Breaks
//
//  Pomodoro timer with session history, global hotkeys, persistent state, and more.
//  Made by Gjin Prelvukaj
//

import SwiftUI
import AppKit
import UserNotifications

@main
struct BreaksApp: App {
    @NSApplicationDelegateAdaptor(BreaksAppDelegate.self) private var appDelegate
    @StateObject private var timer: BreakTimer
    @StateObject private var hotkeyManager: HotkeyManager

    init() {
        let timer = BreakTimer()
        let hotkeyManager = HotkeyManager()
        hotkeyManager.activateOnLaunch(for: timer)
        _timer = StateObject(wrappedValue: timer)
        _hotkeyManager = StateObject(wrappedValue: hotkeyManager)
    }

    var body: some Scene {
        MenuBarExtra {
            TimerPopover(timer: timer, settings: timer.settings)
                .tint(timer.settings.accentColor)
        } label: {
            MenuBarLabel(timer: timer, clock: timer.clock)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsWindow(timer: timer, hotkeyManager: hotkeyManager)
                .tint(timer.settings.controlTint)
        }
    }
}

enum SettingsWindowOpener {
    static func open() {
        NSApp.activate(ignoringOtherApps: true)
        if NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) { return }
        NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var timer: BreakTimer
    @ObservedObject var clock: TickClock

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: timer.menuIcon)
            if !timer.flowMode, let title = timer.menuBarTitle(for: clock.remaining) {
                Text(title).monospacedDigit()
            }
        }
    }
}

final class BreaksAppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// SwiftUI wraps the delegate, so `NSApp.delegate` can't be cast to this class.
    private static weak var current: BreaksAppDelegate?

    /// Opens the popover if it isn't already open.
    static func showPopover() {
        DispatchQueue.main.async { current?.openMenuBarPopover() }
    }

    /// Runs something that shows its own window, with the popover out of the way:
    /// it floats above normal windows and closes when another one is clicked.
    static func withPopoverHidden(_ work: () -> Void) {
        if popoverIsVisible { statusBarButton?.performClick(nil) }
        work()
        showPopover()
    }

    /// The button's own state can be out of date after the popover closes itself.
    private static var popoverIsVisible: Bool {
        NSApp.windows.contains { $0.isVisible && String(describing: type(of: $0)).hasPrefix("MenuBarExtraWindow") }
    }

    private static var statusBarButton: NSStatusBarButton? {
        NSApp.windows.lazy.compactMap { findStatusBarButton(in: $0.contentView) }.first
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let me = Bundle.main.bundleIdentifier ?? "com.gjinprelvukaj.Breaks"
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: me)
            .filter { $0.processIdentifier != myPID }
        if let existing = others.first {
            existing.activate(options: [.activateIgnoringOtherApps])
            exit(0)
        }

        UNUserNotificationCenter.current().delegate = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.current = self
        AppUpdater.shared.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMenuBarPopover()
        return false
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // If the user is already looking at the popover, the timer is right
        // there — no need to show a banner or play a sound on top of it.
        Task { @MainActor in
            if PopoverPresence.isOpen {
                completionHandler([])
            } else {
                completionHandler([.banner, .sound])
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            DispatchQueue.main.async { [weak self] in
                self?.openMenuBarPopover()
            }
        }
        completionHandler()
    }

    private func openMenuBarPopover(attemptsLeft: Int = 3) {
        NSApp.activate(ignoringOtherApps: true)
        guard !Self.popoverIsVisible, attemptsLeft > 0 else { return }
        Self.statusBarButton?.performClick(nil)
        // With an out-of-date button the first click only resets it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.openMenuBarPopover(attemptsLeft: attemptsLeft - 1)
        }
    }

    private static func findStatusBarButton(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let btn = view as? NSStatusBarButton { return btn }
        for sub in view.subviews {
            if let found = findStatusBarButton(in: sub) { return found }
        }
        return nil
    }
}
