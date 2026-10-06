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
                     account: delegate.cloud.account, sync: delegate.cloud.sync, xp: delegate.cloud.xp)
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView(model: delegate.model, account: delegate.cloud.account, sync: delegate.cloud.sync,
                         friends: delegate.cloud.friends)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = PetModel()
    /// The account, synced pets and XP; the pet only wakes once signed in.
    private(set) lazy var cloud = Cloud(model: model)
    private var window: NotchWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement covers the bundle; this covers `swift run`.
        NSApp.setActivationPolicy(.accessory)
        let window = NotchWindow(model: model)
        self.window = window
        // Shows the pet now if a session was saved, else the sign-in window.
        cloud.start(window: window)
        // Development aid: `MACPETS_OPEN_SETTINGS=1` opens Settings at launch.
        if ProcessInfo.processInfo.environment["MACPETS_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let settings = NSApp.mainMenu?.items.first?.submenu?.items.first { $0.keyEquivalent == "," }
                if let settings, let action = settings.action {
                    NSApp.sendAction(action, to: settings.target, from: settings)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }
}
