import AppKit
import PetKit
import SwiftUI

/// A menu bar app with no Dock icon: the pet window, a menu bar extra and
/// Settings. Started from main.swift.
struct NotchPetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        Preferences.register()
    }

    var body: some Scene {
        MenuBarExtra("NotchPet", systemImage: "pawprint.fill") {
            MenuView(model: delegate.model, store: delegate.model.store, sensor: delegate.model.sensor)
        }
        Settings {
            SettingsView(model: delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = PetModel()
    private var window: NotchWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement covers the bundle; this covers `swift run`.
        NSApp.setActivationPolicy(.accessory)
        model.start()
        window = NotchWindow(model: model)
        window?.show()
        // Development aid: `NOTCHPET_OPEN_SETTINGS=1` opens Settings at launch.
        if ProcessInfo.processInfo.environment["NOTCHPET_OPEN_SETTINGS"] == "1" {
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
