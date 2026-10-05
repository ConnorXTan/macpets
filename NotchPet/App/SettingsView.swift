import PetKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings as the pet's own room: the pet itself, alive, across the top
/// (it reacts as you pet it), then four tabs of cards on cream paper.
struct SettingsView: View {
    @ObservedObject var model: PetModel
    let account: Account
    let sync: PetSync
    @AppStorage("settingsTab") private var tab = Tab.general

    enum Tab: String, CaseIterable {
        case general, pets, sensor, account

        var title: String {
            switch self {
            case .general: return "General"
            case .pets: return "Pets"
            case .sensor: return "Sensor"
            case .account: return "Account"
            }
        }

        var symbol: String {
            switch self {
            case .general: return "heart.fill"
            case .pets: return "pawprint.fill"
            case .sensor: return "hand.raised.fill"
            case .account: return "person.crop.circle.fill"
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
                    case .pets: PetsRoom(model: model, store: model.store, hands: model.hands)
                    case .sensor: SensorRoom(sensor: model.sensor)
                    case .account: AccountRoom(model: model, account: account, sync: sync)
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
            .accessibilityLabel(model.sprite.name)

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
        case .awake: return "Cup a hand over the notch to give a stroke."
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
    @AppStorage(Preferences.purrSoundKey) private var purrSound = PurrSound.sgerbic.rawValue
    @AppStorage(Preferences.dogSoundKey) private var dogSound = DogSound.pant.rawValue
    @AppStorage(Preferences.petHeightKey) private var petHeight = 100.0
    @AppStorage(Preferences.petOpacityKey) private var petOpacity = 1.0
    @AppStorage(Preferences.petPositionKey) private var petPosition = ""
    @AppStorage(Preferences.stillKey) private var still = false

    /// A dog pants rather than purrs; the sound rows follow the active pet.
    private var isDog: Bool { model.sprite.species == .dog }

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
                RoomRow(symbol: "circle.lefthalf.filled", title: "Opacity",
                        caption: "\(Int((petOpacity * 100).rounded()))%") {
                    HStack(spacing: 8) {
                        Image(systemName: "circle.dotted").font(.system(size: 11))
                        Slider(value: Binding(get: { petOpacity }, set: { petOpacity = ($0 * 20).rounded() / 20 }),
                               in: 0.3...1).frame(width: 130)
                        Image(systemName: "circle.fill").font(.system(size: 11))
                    }
                    .foregroundStyle(Theme.inkSoft)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "pause.circle", title: "Only move when petted",
                        caption: "No idle breathing, hopping or dozing off.") {
                    Toggle("", isOn: $still).labelsHidden().toggleStyle(.switch)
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
                        caption: "Sweep the pointer back and forth across \(model.sprite.name).") {
                    Toggle("", isOn: $pointerPetting).labelsHidden().toggleStyle(.switch)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "waveform", title: isDog ? "Sounds while petted" : "Purr while petted",
                        caption: isDog ? "Happy dog noises, only while a hand is on them."
                                       : "A soft rumble, only while a hand is on them.") {
                    Toggle("", isOn: $purr).labelsHidden().toggleStyle(.switch)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "speaker.wave.2.fill", title: isDog ? "Volume" : "Purr volume",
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
                Divider().overlay(Theme.line)
                RoomRow(symbol: "music.note", title: isDog ? "Dog sound" : "Purr sound",
                        caption: isDog ? "Recorded from real dogs." : "Four real cats to choose from.") {
                    Group {
                        if isDog {
                            Picker("", selection: Binding(get: { dogSound },
                                                          set: { dogSound = $0; model.previewPurr() })) {
                                ForEach(DogSound.allCases) { Text($0.label).tag($0.rawValue) }
                            }
                        } else {
                            Picker("", selection: Binding(get: { purrSound },
                                                          set: { purrSound = $0; model.previewPurr() })) {
                                ForEach(PurrSound.allCases) { Text($0.label).tag($0.rawValue) }
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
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
    @ObservedObject var hands: HandStore
    @AppStorage(Preferences.handKey) private var handPreference = ""
    @State private var dropTargeted = false
    @State private var renaming: Pet?
    @State private var renamingHand: Hand?
    @State private var handDropTargeted = false
    @State private var newName = ""

    private let columns = [GridItem(.adaptive(minimum: 132), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: columns, spacing: 12) {
                PetTile(art: .image(DefaultPetImage.shared), name: DefaultPet.name,
                        selected: model.activePetID == nil) { model.choose(nil) }
                ForEach(store.pets) { pet in
                    PetTile(art: .image(store.image(for: pet.id)), name: pet.name,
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
            }

            handPicker.padding(.top, 10)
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
        .alert("Rename \(renamingHand?.name ?? "")",
               isPresented: Binding(get: { renamingHand != nil }, set: { if !$0 { renamingHand = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") {
                if let hand = renamingHand { model.renameHand(hand.id, to: newName) }
                renamingHand = nil
            }
            Button("Cancel", role: .cancel) { renamingHand = nil }
        }
    }

    /// Which hand strokes the pet while it is petted: none, the emoji, or
    /// one of yours from the camera.
    private var handPicker: some View {
        // Read the stored string so the tiles follow the preference.
        let chosen = hands.resolve(HandChoice(rawValue: handPreference))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Hand")
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.inkSoft)
            LazyVGrid(columns: columns, spacing: 12) {
                PetTile(art: .symbol("hand.raised.slash"), name: "No hand",
                        selected: chosen == .none) { model.chooseHand(.none) }
                PetTile(art: .emoji("\u{1FAF3}"), name: "Emoji",
                        selected: chosen == .emoji) { model.chooseHand(.emoji) }
                ForEach(hands.hands) { hand in
                    PetTile(art: .image(hands.image(for: hand.id)), name: hand.name,
                            selected: chosen == .captured(hand.id)) {
                        model.chooseHand(.captured(hand.id))
                    }
                    .contextMenu {
                        Button("Rename…") {
                            newName = hand.name
                            renamingHand = hand
                        }
                        Button("Delete \(hand.name)", role: .destructive) { model.deleteHand(hand.id) }
                    }
                }
                AdoptTile(importing: false, targeted: false, symbol: "camera.fill", title: "Add your hand",
                          detail: "with the camera") { model.captureHand() }
                AdoptTile(importing: model.importingHand, targeted: handDropTargeted, symbol: "photo.fill",
                          title: "Add from a photo", detail: "or drop one here") { model.importHandWithPanel() }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                model.importHandPhoto(url)
                return true
            } isTargeted: { handDropTargeted = $0 }
        }
    }
}

/// Mochi drawn once, not on every render.
private enum DefaultPetImage {
    static let shared = DefaultPet.image(size: 240)
}

/// A pet, or a hand, to choose: its picture on a peach card, its name, and
/// a berry heart on the one in use.
private struct PetTile: View {
    enum Art {
        case image(CGImage?)
        case emoji(String)
        case symbol(String)
    }

    let art: Art
    let name: String
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.wash)
                    switch art {
                    case .image(let image?):
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .padding(10)
                    case .image(nil):
                        Image(systemName: "questionmark").foregroundStyle(Theme.inkSoft)
                    case .emoji(let emoji):
                        Text(emoji).font(.system(size: 52))
                    case .symbol(let symbol):
                        Image(systemName: symbol)
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(Theme.inkSoft)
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
                Text(name).font(Theme.rounded(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            }
            .padding(10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Theme.berry : Theme.line, lineWidth: selected ? 2 : 1))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selected ? "\(name), selected" : name)
    }
}

/// The dashed "add one" tile at the end of a grid.
private struct AdoptTile: View {
    let importing: Bool
    let targeted: Bool
    var symbol = "plus.circle.fill"
    var title = "Add from a photo"
    var detail = "or drop one here"
    let adopt: () -> Void

    var body: some View {
        Button(action: adopt) {
            VStack(spacing: 8) {
                ZStack {
                    if importing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: targeted ? "arrow.down.circle.fill" : symbol)
                            .font(.system(size: 30))
                            .foregroundStyle(Theme.berry)
                    }
                }
                .frame(height: 96)
                VStack(spacing: 1) {
                    Text(importing ? "Cutting out…" : title)
                        .font(Theme.rounded(13, .semibold)).foregroundStyle(Theme.ink)
                    Text(importing ? "Lifting them off the background" : detail)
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

// MARK: Account

private struct AccountRoom: View {
    @ObservedObject var model: PetModel
    @ObservedObject var account: Account
    @ObservedObject var sync: PetSync
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDelete = false

    var body: some View {
        VStack(spacing: 14) {
            Card(title: "You") {
                RoomRow(symbol: "envelope.fill", title: "Email", caption: account.email ?? "Not known yet") {
                    EmptyView()
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "at", title: "Username",
                        caption: account.username.map { "@\($0)" } ?? "Not picked yet") {
                    Button("Change…") {
                        newName = account.username ?? ""
                        renaming = true
                    }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(account.working)
                }
            }

            Card(title: "Level") {
                if let level = sync.level(forActivePet: model.activePetID) {
                    LevelMeter(name: model.sprite.name, level: level)
                } else {
                    RoomRow(symbol: "sparkles", title: "\(model.sprite.name) earns XP while petted",
                            caption: "Levels show up once NotchPet reaches the server.") { EmptyView() }
                }
            }

            Card(title: "Leaving") {
                RoomRow(symbol: "rectangle.portrait.and.arrow.right", title: "Sign out",
                        caption: "\(model.sprite.name) waits here until you sign back in.") {
                    Button("Sign Out") { Task { await account.signOut() } }
                        .buttonStyle(SoftButtonStyle())
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "trash.fill", title: "Delete account",
                        caption: "Removes your username, XP and pet pictures from the server.") {
                    Button("Delete…") { confirmingDelete = true }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(account.working)
                }
            }

            if let error = account.error {
                Label(error, systemImage: "exclamationmark.bubble.fill")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.alarm)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .alert("Change your username", isPresented: $renaming) {
            TextField("Username", text: $newName)
            Button("Change") { Task { await account.claim(username: newName) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("3 to 20 letters, numbers or underscores.")
        }
        .alert("Delete your account?", isPresented: $confirmingDelete) {
            Button("Delete Account", role: .destructive) { Task { await account.deleteAccount() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your username, your pets' XP and their pictures are removed from the server for good. "
                + "Pets on this Mac stay.")
        }
    }
}

/// The pet on screen's level, and a bar of the way to the next.
private struct LevelMeter: View {
    let name: String
    let level: Level

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(name) is level \(level.number)")
                    .font(Theme.rounded(14, .medium)).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(level.xpIntoLevel) / \(level.xpForLevel) XP")
                    .font(Theme.rounded(12).monospacedDigit()).foregroundStyle(Theme.inkSoft)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.wash)
                    Capsule()
                        .fill(Theme.berry)
                        .frame(width: max(10, geo.size.width * level.progress))
                        .animation(.easeOut(duration: 0.3), value: level.progress)
                }
            }
            .frame(height: 10)
            Text("\(level.next - level.xp) XP to level \(level.number + 1). Earned while you pet them.")
                .font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name) is level \(level.number), \(level.xpIntoLevel) of \(level.xpForLevel) XP")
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
                           threshold: (sensor.config.coverRatio + sensor.config.uncoverRatio) / 2,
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
/// The light against the room, and the line a pet happens below. The bar
/// is coloured by what the sensor decided, so it turns the moment the pet
/// does.
private struct LightMeter: View {
    let ratio: Double
    let threshold: Double
    let petting: Bool
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                let fill = active ? min(1, max(0, ratio)) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.wash)
                    Capsule()
                        .fill(petting ? Theme.berry : Theme.honey)
                        .frame(width: max(12, w * fill))
                        .animation(.easeOut(duration: 0.25), value: fill)
                    Rectangle().fill(Theme.ink.opacity(0.55))
                        .frame(width: 2, height: 18)
                        .offset(x: w * threshold - 1)
                }
            }
            .frame(height: 12)
            GeometryReader { geo in
                Text("pet below here")
                    .font(Theme.rounded(10, .medium))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize()
                    .offset(x: max(0, geo.size.width * threshold - 40))
            }
            .frame(height: 12)
        }
        .accessibilityElement()
        .accessibilityLabel("Light at \(Int(ratio * 100)) percent of the room; a pet registers below "
            + "\(Int(threshold * 100)) percent. " + (petting ? "Petting now." : "Not petting."))
    }
}
