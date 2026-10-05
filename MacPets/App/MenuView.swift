import PetKit
import SwiftUI

/// The menu bar extra: how the pet is doing, its level, a few switches, the
/// account, and the way into Settings. Signed out, only the way to sign in.
struct MenuView: View {
    @ObservedObject var model: PetModel
    @ObservedObject var store: PetStore
    @ObservedObject var sensor: LightSensor
    @ObservedObject var account: Account
    @ObservedObject var sync: PetSync
    @AppStorage(Preferences.showPetKey) private var showPet = true
    @AppStorage(Preferences.purrKey) private var purr = false
    @AppStorage(Preferences.petPositionKey) private var petPosition = ""
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if account.state == .signedIn {
            signedIn
        } else {
            Text("Sign in to wake your pet")
            Button("Sign In…") { SignInWindow.show(account) }
            Divider()
            Button("Quit NotchPet") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    @ViewBuilder private var signedIn: some View {
        Text("\(model.sprite.name) is \(model.moodLabel)")
        Text(Self.hearts(model.happiness))
        if let level = sync.level(forActivePet: model.activePetID) {
            Text(Self.levelLine(level))
        }
        Text(SensorStatusText.short(sensor.status))
        Divider()
        Toggle("Show Pet", isOn: $showPet)
        Toggle(model.sprite.species == .dog ? "Sounds" : "Purr", isOn: $purr)
        Button("Back Under the Notch") { petPosition = "" }
            .disabled(petPosition.isEmpty)
        Picker("Pet", selection: Binding(get: { model.activePetID }, set: { model.choose($0) })) {
            Text(DefaultPet.name).tag(UUID?.none)
            ForEach(store.pets) { pet in
                Text(pet.name).tag(UUID?.some(pet.id))
            }
        }
        Button(model.importing ? "Cutting Out…" : "Import a Photo…") { model.importWithPanel() }
            .disabled(model.importing)
        Divider()
        Text(signedInAs)
        Button("Sign Out") { Task { await account.signOut() } }
        Divider()
        Button("Settings…") { SettingsWindow.show(openSettings) }
            .keyboardShortcut(",")
        Button("Quit Mac Pets") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var signedInAs: String {
        if let username = account.username { return "Signed in as @\(username)" }
        return account.email.map { "Signed in as \($0)" } ?? "Signed in"
    }

    /// "Level 3  ▰▰▰▰▰▱▱▱▱▱  150/300 XP": the level, and a bar of the way
    /// through it.
    static func levelLine(_ level: Level) -> String {
        let filled = min(9, Int((level.progress * 10).rounded(.down)))
        let bar = String(repeating: "▰", count: filled) + String(repeating: "▱", count: 10 - filled)
        return "Level \(level.number)  \(bar)  \(level.xpIntoLevel)/\(level.xpForLevel) XP"
    }

    /// Five hearts, filled to the nearest half.
    static func hearts(_ happiness: Double) -> String {
        let filled = Int((happiness * 5).rounded())
        return String(repeating: "♥", count: filled) + String(repeating: "♡", count: 5 - filled)
    }
}

/// Opening Settings from a menu bar app with no Dock icon. `SettingsLink`
/// alone only orders the window front within Mac Pets, and Mac Pets is not
/// the active app, so a second visit lands behind whatever you were using.
/// Wait for the menu to close, force Mac Pets active (the cooperative
/// `activate()` can be refused while another app holds focus), open, then
/// pull the window above everything else.
@MainActor
enum SettingsWindow {
    static let identifier = "com_apple_SwiftUI_Settings_window"

    static func show(_ open: OpenSettingsAction) {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            open()
            DispatchQueue.main.async {
                for window in NSApp.windows where window.identifier?.rawValue == identifier {
                    if window.isMiniaturized { window.deminiaturize(nil) }
                    window.makeKeyAndOrderFront(nil)
                    window.orderFrontRegardless()
                }
            }
        }
    }

    static func close() {
        for window in NSApp.windows where window.identifier?.rawValue == identifier {
            window.close()
        }
    }
}

/// Words for the sensor's state, shared by the menu and Settings.
enum SensorStatusText {
    static func short(_ status: LightSensor.Status) -> String {
        switch status {
        case .off: return "Hand petting off"
        case .calibrating: return "Calibrating the light sensor…"
        case .armed: return "Cover the notch to pet"
        case .covered: return "Being petted"
        case .fault: return "Too dark to feel your hand"
        case .unavailable: return "No light sensor"
        }
    }

    static func detail(_ status: LightSensor.Status) -> String? {
        switch status {
        case .fault(let why), .unavailable(let why): return why
        case .calibrating: return "Keep your hand away from the screen for a moment."
        default: return nil
        }
    }
}
