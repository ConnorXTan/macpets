import PetKit
import SwiftUI

/// The menu bar extra: how the pet is doing, a few switches, and the way
/// into Settings.
struct MenuView: View {
    @ObservedObject var model: PetModel
    @ObservedObject var store: PetStore
    @ObservedObject var sensor: LightSensor
    @AppStorage(Preferences.showPetKey) private var showPet = true
    @AppStorage(Preferences.purrKey) private var purr = false

    var body: some View {
        Text("\(model.sprite.name) is \(model.moodLabel)")
        Text(Self.hearts(model.happiness))
        Text(SensorStatusText.short(sensor.status))
        Divider()
        Toggle("Show Pet", isOn: $showPet)
        Toggle("Purr", isOn: $purr)
        Picker("Pet", selection: Binding(get: { model.activePetID }, set: { model.choose($0) })) {
            Text(DefaultPet.name).tag(UUID?.none)
            ForEach(store.pets) { pet in
                Text(pet.name).tag(UUID?.some(pet.id))
            }
        }
        Button(model.importing ? "Cutting Out…" : "Import a Photo…") { model.importWithPanel() }
            .disabled(model.importing)
        Divider()
        SettingsLink { Text("Settings…") }
            .keyboardShortcut(",")
        Button("Quit NotchPet") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Five hearts, filled to the nearest half.
    static func hearts(_ happiness: Double) -> String {
        let filled = Int((happiness * 5).rounded())
        return String(repeating: "♥", count: filled) + String(repeating: "♡", count: 5 - filled)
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
