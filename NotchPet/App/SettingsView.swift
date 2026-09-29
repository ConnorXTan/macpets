import PetKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var model: PetModel

    var body: some View {
        TabView {
            GeneralSettings(model: model)
                .tabItem { Label("General", systemImage: "gearshape") }
            PetsSettings(model: model, store: model.store)
                .tabItem { Label("Pets", systemImage: "pawprint") }
            SensorSettings(sensor: model.sensor)
                .tabItem { Label("Sensor", systemImage: "hand.raised") }
        }
        .frame(width: 460, height: 380)
        .onAppear { NSApp.activate() }
    }
}

private struct GeneralSettings: View {
    @ObservedObject var model: PetModel
    @AppStorage(Preferences.showPetKey) private var showPet = true
    @AppStorage(Preferences.purrKey) private var purr = false
    @AppStorage(Preferences.pointerPettingKey) private var pointerPetting = true
    @AppStorage(Preferences.petHeightKey) private var petHeight = 100.0

    var body: some View {
        Form {
            Toggle("Show the pet under the notch", isOn: $showPet)
            Slider(value: $petHeight, in: 60...160, step: 10) {
                Text("Size")
            }
            Toggle("Purr while petted", isOn: $purr)
            Toggle("Stroke with the pointer", isOn: $pointerPetting)
            Toggle("Open at login", isOn: Binding(get: { model.launchesAtLogin },
                                                  set: { model.setLaunchesAtLogin($0) }))
            if let error = model.loginItemError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            LabeledContent("Mood") {
                Text("\(MenuView.hearts(model.happiness))  \(model.moodLabel)")
            }
        }
        .formStyle(.grouped)
    }
}

private struct PetsSettings: View {
    @ObservedObject var model: PetModel
    @ObservedObject var store: PetStore
    @State private var renaming: UUID?
    @State private var newName = ""
    @State private var dropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            List {
                row(id: nil, name: DefaultPet.name, detail: "Built in")
                ForEach(store.pets) { pet in
                    row(id: pet.id, name: pet.name, detail: pet.isCutout ? "Cut out" : "Whole photo")
                }
            }
            .overlay {
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: 3)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                model.importPhoto(url)
                return true
            } isTargeted: { dropTargeted = $0 }

            HStack {
                Button("Import a Photo…") { model.importWithPanel() }
                    .disabled(model.importing)
                if model.importing {
                    ProgressView().controlSize(.small)
                    Text("Cutting your pet out…").foregroundStyle(.secondary)
                } else if let error = model.importError {
                    Text(error).foregroundStyle(.red)
                } else {
                    Text("or drop a photo on the list").foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        }
        .padding()
    }

    @ViewBuilder
    private func row(id: UUID?, name: String, detail: String) -> some View {
        HStack {
            Image(systemName: model.activePetID == id ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(model.activePetID == id ? Color.accentColor : .secondary)
            if let id, renaming == id {
                TextField("Name", text: $newName)
                    .onSubmit {
                        model.rename(id, to: newName)
                        renaming = nil
                    }
            } else {
                Text(name)
            }
            Spacer()
            Text(detail).foregroundStyle(.secondary).font(.caption)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.choose(id) }
        .contextMenu {
            if let id {
                Button("Rename") {
                    newName = name
                    renaming = id
                }
                Button("Delete", role: .destructive) { model.delete(id) }
            }
        }
    }
}

private struct SensorSettings: View {
    @ObservedObject var sensor: LightSensor
    @AppStorage(Preferences.sensorEnabledKey) private var enabled = true
    @AppStorage(Preferences.sensitivityKey) private var sensitivity = Sensitivity.normal.rawValue

    var body: some View {
        Form {
            Toggle("Pet by covering the notch", isOn: $enabled)
            Picker("Sensitivity", selection: $sensitivity) {
                ForEach(Sensitivity.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .disabled(!enabled)
            Section {
                LabeledContent("Status", value: SensorStatusText.short(sensor.status))
                if let detail = SensorStatusText.detail(sensor.status) {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("Light", value: String(format: "%.0f lux", sensor.lux))
                LabeledContent("Room", value: String(format: "%.0f lux", sensor.baseline))
                ProgressView(value: min(1, max(0, sensor.ratio)))
                Button("Recalibrate") { sensor.restart() }
                    .disabled(!enabled)
            } footer: {
                Text("The ambient light sensor sits beside the camera in the notch. Covering it with your hand is a pet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
