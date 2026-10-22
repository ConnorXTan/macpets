import AppKit
import PetKit
import SwiftUI

/// A menu bar app with no Dock icon: the pet window, a menu bar extra and
/// Settings, all behind signing in. Started from main.swift.
struct MacPetsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        Preferences.register()
    }

    var body: some Scene {
        MenuBarExtra("Mac Pets", systemImage: "pawprint.fill") {
            MenuView(model: delegate.model, store: delegate.model.store, sensor: delegate.model.sensor,
                     account: delegate.cloud.account, sync: delegate.cloud.sync, xp: delegate.cloud.xp,
                     updates: delegate.updates)
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView(model: delegate.model, account: delegate.cloud.account, sync: delegate.cloud.sync,
                         friends: delegate.cloud.friends, updates: delegate.updates)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = PetModel()
    /// The account, synced pets and XP; the pet only wakes once signed in.
    private(set) lazy var cloud = Cloud(model: model)
    let updates = Updates()
    private var window: NotchWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement covers the bundle; this covers `swift run`.
        NSApp.setActivationPolicy(.accessory)
        // Opened from the disk image or Downloads: offers to move, and a move
        // reopens the app from Applications.
        if MoveToApplications.offerIfNeeded() { return }
        let window = NotchWindow(model: model)
        self.window = window
        // Shows the pet now if a session was saved, else the sign-in window.
        cloud.start(window: window)
        updates.start()
        // Development aid: `MACPETS_OPEN_SETTINGS=1` opens Settings at launch.
        if ProcessInfo.processInfo.environment["MACPETS_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                SettingsWindow.showFromMenu()
            }
        }
    }

    /// Opened again while it runs (Finder, Spotlight, Launchpad). A full menu
    /// bar on a notch Mac hides the paw, which is otherwise the only way in:
    /// Sign In while signed out, else Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Not started: Move to Applications is still asking.
        guard window != nil else { return true }
        if cloud.account.state == .signedIn {
            SettingsWindow.showFromMenu()
        } else {
            SignInWindow.show(cloud.account)
        }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }
}
