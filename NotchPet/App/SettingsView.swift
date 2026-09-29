import PetKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings as the pet's own room: the pet itself, alive, across the top
/// (stroke it and it responds), then three tabs of cards on cream paper.
struct SettingsView: View {
    @ObservedObject var model: PetModel
    @AppStorage("settingsTab") private var tab = Tab.general

    enum Tab: String, CaseIterable {
        case general, pets, sensor

        var title: String {
            switch self {
            case .general: return "General"
            case .pets: return "Pets"
            case .sensor: return "Sensor"
            }
        }

        var symbol: String {
            switch self {
            case .general: return "heart.fill"
            case .pets: return "pawprint.fill"
            case .sensor: return "hand.raised.fill"
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            PetHero(model: model)
            TabPills(selection: $tab)
            ScrollView {
                Group {
                    switch tab {
                    case .general: GeneralRoom(model: model)
                    case .pets: PetsRoom(model: model, store: model.store)
                    case .sensor: SensorRoom(sensor: model.sensor)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 20)
                .transition(.opacity)
                .id(tab)
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 22)
        .padding(.top, 34)
        .frame(width: 500, height: 690)
        .background(Theme.paper)
        .background(RoomWindowChrome())
        .tint(Theme.berry)
        .onAppear { NSApp.activate() }
    }
}

// MARK: The pet, at home

private struct PetHero: View {
    @ObservedObject var model: PetModel
    @State private var lastHover: CGPoint?

    var body: some View {
        HStack(spacing: 18) {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(Theme.ink.opacity(0.10))
                    .frame(width: 96, height: 12)
                    .offset(y: -2)
                PetView(model: model, petHeight: 104)
            }
            .frame(width: 150, height: 128)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard case .active(let p) = phase else { lastHover = nil; return }
                if let last = lastHover, hypot(p.x - last.x, p.y - last.y) > 1.5 {
                    model.strokeInRoom()
                }
                lastHover = p
            }
            .accessibilityLabel("\(model.sprite.name). Move the pointer across to stroke.")

            VStack(alignment: .leading, spacing: 6) {
                Text(model.sprite.name)
                    .font(Theme.rounded(24, .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 3) {
                    let filled = Int((model.happiness * 5).rounded())
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: i < filled ? "heart.fill" : "heart")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.berry)
                    }
                    Text(model.moodLabel)
                        .font(Theme.rounded(13, .medium))
                        .foregroundStyle(Theme.inkSoft)
                        .padding(.leading, 6)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Mood: \(model.moodLabel)")
                Text(caption)
                    .font(Theme.rounded(12))
                    .foregroundStyle(Theme.inkSoft)
                    .animation(.easeOut(duration: 0.2), value: model.activity)
            }
            Spacer(minLength: 0)
        }
        .padding(.trailing, 16)
        .background(
            LinearGradient(colors: [Theme.wash, Theme.surface], startPoint: .bottom, endPoint: .top),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.12), radius: 10, y: 4)
    }

    private var caption: String {
        switch model.activity {
        case .petted: return "Loving this."
        case .glowing: return "That was nice."
        case .awake where model.gloom > 0.5: return "Feeling lonely. A stroke would help."
        case .awake: return "Move the pointer across to give a stroke."
        case .sleepy: return "Fast asleep. A stroke will wake them."
        }
    }
}

private struct TabPills: View {
    @Binding var selection: SettingsView.Tab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(SettingsView.Tab.allCases.enumerated()), id: \.element) { index, tab in
                let selected = tab == selection
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = tab }
                } label: {
                    Label(tab.title, systemImage: tab.symbol)
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(selected ? Theme.berry : Theme.inkSoft)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background {
                            if selected {
                                Capsule().fill(Theme.surface)
                                    .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.12), radius: 4, y: 2)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.wash.opacity(0.7), in: Capsule())
    }
}

// MARK: General

private struct GeneralRoom: View {
    @ObservedObject var model: PetModel
    @AppStorage(Preferences.showPetKey) private var showPet = true
    @AppStorage(Preferences.purrKey) private var purr = false
    @AppStorage(Preferences.pointerPettingKey) private var pointerPetting = false
    @AppStorage(Preferences.purrVolumeKey) private var purrVolume = 0.5
    @AppStorage(Preferences.petHeightKey) private var petHeight = 100.0
    @AppStorage(Preferences.petPositionKey) private var petPosition = ""

    var body: some View {
        VStack(spacing: 14) {
            Card(title: "Looks") {
                RoomRow(symbol: "rectangle.topthird.inset.filled", title: "Visible",
                        caption: "Switch off to tuck \(model.sprite.name) out of sight for a while.") {
                    Toggle("", isOn: $showPet).labelsHidden().toggleStyle(.switch)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "arrow.up.and.down", title: "Size",
                        caption: "\(Int(petHeight)) points tall") {
                    HStack(spacing: 8) {
                        Image(systemName: "pawprint.fill").font(.system(size: 9))
                        Slider(value: Binding(get: { petHeight }, set: { petHeight = ($0 / 10).rounded() * 10 }),
                               in: 60...160).frame(width: 130)
                        Image(systemName: "pawprint.fill").font(.system(size: 15))
                    }
                    .foregroundStyle(Theme.inkSoft)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "hand.draw", title: "Place",
                        caption: petPosition.isEmpty
                            ? "Drag \(model.sprite.name) anywhere on screen."
                            : "\(model.sprite.name) has wandered off.") {
                    Button("Back to the notch") { petPosition = "" }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(petPosition.isEmpty)
                }
            }
            Card(title: "Touch & sound") {
                RoomRow(symbol: "cursorarrow.motionlines", title: "Stroke with the pointer",
                        caption: "Sweep the pointer across the pet under the notch.") {
                    Toggle("", isOn: $pointerPetting).labelsHidden().toggleStyle(.switch)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "waveform", title: "Purr while petted",
                        caption: "A soft rumble, only while a hand is on them.") {
                    Toggle("", isOn: $purr).labelsHidden().toggleStyle(.switch)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "speaker.wave.2.fill", title: "Purr volume",
                        caption: "\(Int((purrVolume * 100).rounded()))%") {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").font(.system(size: 10))
                        Slider(value: Binding(get: { purrVolume },
                                              set: { purrVolume = $0; model.previewPurr() }),
                               in: 0...1).frame(width: 130)
                        Image(systemName: "speaker.wave.3.fill").font(.system(size: 12))
                    }
                    .foregroundStyle(Theme.inkSoft)
                }
                .disabled(!purr)
                .opacity(purr ? 1 : 0.5)
            }
            Card(title: "Waking up") {
                RoomRow(symbol: "sunrise.fill", title: "Open at login",
                        caption: model.loginItemError) {
                    Toggle("", isOn: Binding(get: { model.launchesAtLogin },
                                             set: { model.setLaunchesAtLogin($0) }))
                        .labelsHidden().toggleStyle(.switch)
                }
            }
        }
    }
}

// MARK: Pets

private struct PetsRoom: View {
    @ObservedObject var model: PetModel
    @ObservedObject var store: PetStore
    @State private var dropTargeted = false
    @State private var renaming: Pet?
    @State private var newName = ""

    private let columns = [GridItem(.adaptive(minimum: 132), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: columns, spacing: 12) {
                PetTile(image: DefaultPetImage.shared, name: DefaultPet.name, detail: "The original",
                        selected: model.activePetID == nil) { model.choose(nil) }
                ForEach(store.pets) { pet in
                    PetTile(image: store.image(for: pet.id), name: pet.name,
                            detail: pet.isCutout ? "Cut out" : "Whole photo",
                            selected: model.activePetID == pet.id) { model.choose(pet.id) }
                        .contextMenu {
                            Button("Rename…") {
                                newName = pet.name
                                renaming = pet
                            }
                            Button("Delete \(pet.name)", role: .destructive) { model.delete(pet.id) }
                        }
                }
                AdoptTile(importing: model.importing, targeted: dropTargeted) { model.importWithPanel() }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                model.importPhoto(url)
                return true
            } isTargeted: { dropTargeted = $0 }

            if let error = model.importError {
                Label(error, systemImage: "exclamationmark.bubble.fill")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.alarm)
            } else {
                Text("Click a pet to bring them to the notch. Right-click to rename or say goodbye.")
                    .font(Theme.rounded(12))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .alert("Rename \(renaming?.name ?? "")", isPresented: Binding(get: { renaming != nil },
                                                                     set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") {
                if let pet = renaming { model.rename(pet.id, to: newName) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }
}

/// Mochi drawn once, not on every render.
private enum DefaultPetImage {
    static let shared = DefaultPet.image(size: 240)
}

private struct PetTile: View {
    let image: CGImage?
    let name: String
    let detail: String
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.wash)
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .padding(10)
                    } else {
                        Image(systemName: "questionmark").foregroundStyle(Theme.inkSoft)
                    }
                }
                .frame(height: 96)
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Theme.berry, in: Circle())
                            .offset(x: 6, y: -6)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                VStack(spacing: 1) {
                    Text(name).font(Theme.rounded(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    Text(selected ? "Under the notch" : detail)
                        .font(Theme.rounded(11)).foregroundStyle(selected ? Theme.berry : Theme.inkSoft)
                }
            }
            .padding(10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Theme.berry : Theme.line, lineWidth: selected ? 2 : 1))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selected ? "\(name), under the notch" : name)
    }
}

private struct AdoptTile: View {
    let importing: Bool
    let targeted: Bool
    let adopt: () -> Void

    var body: some View {
        Button(action: adopt) {
            VStack(spacing: 8) {
                ZStack {
                    if importing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: targeted ? "arrow.down.circle.fill" : "plus.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(Theme.berry)
                    }
                }
                .frame(height: 96)
                VStack(spacing: 1) {
                    Text(importing ? "Cutting out…" : "Add from a photo")
                        .font(Theme.rounded(13, .semibold)).foregroundStyle(Theme.ink)
                    Text(importing ? "Lifting them off the background" : "or drop one here")
                        .font(Theme.rounded(11)).foregroundStyle(Theme.inkSoft)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(targeted ? Theme.wash : Color.clear,
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(targeted ? Theme.berry : Theme.inkSoft.opacity(0.5),
                              style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(importing)
    }
}

// MARK: Sensor

private struct SensorRoom: View {
    @ObservedObject var sensor: LightSensor
    @AppStorage(Preferences.sensorEnabledKey) private var enabled = true
    @AppStorage(Preferences.sensitivityKey) private var sensitivity = Sensitivity.normal.rawValue

    private var level: Sensitivity { Sensitivity(rawValue: sensitivity) ?? .normal }

    var body: some View {
        VStack(spacing: 14) {
            Card(title: "Petting by hand") {
                RoomRow(symbol: "hand.raised.fill", title: "Pet with your hand",
                        caption: "The light sensor sits beside the camera. A cupped hand is a pet.") {
                    Toggle("", isOn: $enabled).labelsHidden().toggleStyle(.switch)
                }
                Divider().overlay(Theme.line)
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Sensitivity", selection: $sensitivity) {
                        ForEach(Sensitivity.allCases) { Text($0.rawValue.capitalized).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Text(caption(level))
                        .font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
                }
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.5)
            }

            Card(title: "Right now") {
                HStack(spacing: 8) {
                    Circle().fill(statusColor).frame(width: 9, height: 9)
                    Text(SensorStatusText.short(sensor.status))
                        .font(Theme.rounded(14, .semibold)).foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Recalibrate") { sensor.restart() }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(!enabled)
                }
                if let detail = SensorStatusText.detail(sensor.status) {
                    Text(detail).font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
                }
                LightMeter(ratio: sensor.baseline > 0 ? sensor.lux / sensor.baseline : 0,
                           cover: sensor.config.coverRatio, uncover: sensor.config.uncoverRatio,
                           petting: sensor.status == .covered, active: sensor.isRunning)
                HStack {
                    Text("Light \(Int(sensor.lux)) lux")
                    Spacer()
                    Text("Room \(Int(sensor.baseline)) lux")
                }
                .font(Theme.rounded(12).monospacedDigit())
                .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private func caption(_ level: Sensitivity) -> String {
        switch level {
        case .low: return "Needs a firm, full cover. Best in a room with moving shadows."
        case .normal: return "A cupped hand over the notch."
        case .high: return "Even a passing shadow counts."
        }
    }

    private var statusColor: Color {
        switch sensor.status {
        case .armed: return Theme.mint
        case .covered: return Theme.berry
        case .calibrating: return Theme.honey
        case .fault, .unavailable: return Theme.alarm
        case .off: return Theme.inkSoft
        }
    }
}

/// How much of the room's light reaches the sensor, with the line a hand
/// has to push it under to count as a pet.
/// The light against the room, with both of the detector's lines: petting
/// starts when the light drops below `cover` and only stops once it is
/// back above `uncover`. In between, the pet stays however it was, so the
/// bar is coloured by what the sensor decided, not by where it sits.
private struct LightMeter: View {
    let ratio: Double
    let cover: Double
    let uncover: Double
    let petting: Bool
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                let fill = active ? min(1, max(0, ratio)) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.wash)
                    // The in-between zone, where nothing changes.
                    Rectangle().fill(Theme.inkSoft.opacity(0.18))
                        .frame(width: w * (uncover - cover), height: 12)
                        .offset(x: w * cover)
                    Capsule()
                        .fill(petting ? Theme.berry : Theme.honey)
                        .frame(width: max(12, w * fill))
                        .animation(.easeOut(duration: 0.25), value: fill)
                    tick(at: w * cover)
                    tick(at: w * uncover)
                }
            }
            .frame(height: 12)
            GeometryReader { geo in
                label("starts", at: geo.size.width * cover)
                label("stops", at: geo.size.width * uncover)
            }
            .frame(height: 12)
            Text(petting
                 ? "Petting. It stops once the light is back above \(Int(uncover * 100))%."
                 : "Not petting. It starts when the light drops below \(Int(cover * 100))%.")
                .font(Theme.rounded(12))
                .foregroundStyle(Theme.inkSoft)
                .padding(.top, 2)
        }
        .accessibilityElement()
        .accessibilityLabel("Light at \(Int(ratio * 100)) percent of the room. "
            + "Petting starts below \(Int(cover * 100)) percent and stops above \(Int(uncover * 100)) percent. "
            + (petting ? "Petting now." : "Not petting."))
    }

    private func tick(at x: CGFloat) -> some View {
        Rectangle().fill(Theme.ink.opacity(0.55))
            .frame(width: 2, height: 18)
            .offset(x: x - 1)
    }

    private func label(_ text: String, at x: CGFloat) -> some View {
        Text(text)
            .font(Theme.rounded(10, .medium))
            .foregroundStyle(Theme.inkSoft)
            .fixedSize()
            .frame(width: 60)
            .offset(x: x - 30)
    }
}
