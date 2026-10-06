import PetKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings as the pet's own room: the pet itself, alive, across the top
/// with its mood and level (it reacts as you pet it), then three tabs of
/// cards on cream paper: the pet, how you pet it, and you.
struct SettingsView: View {
    @ObservedObject var model: PetModel
    let account: Account
    let sync: PetSync
    @AppStorage("settingsTab") private var tab = Tab.pet

    enum Tab: String, CaseIterable {
        case pet, petting, account

        var title: String {
            switch self {
            case .pet: return "Pet"
            case .petting: return "Petting"
            case .account: return "Account"
            }
        }

        var symbol: String {
            switch self {
            case .pet: return "pawprint.fill"
            case .petting: return "hand.raised.fill"
            case .account: return "person.crop.circle.fill"
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            PetHero(model: model, sync: sync)
            TabPills(selection: $tab)
            ScrollView {
                Group {
                    switch tab {
                    case .pet: PetRoom(model: model, store: model.store, sync: sync)
                    case .petting: PettingRoom(model: model, sensor: model.sensor, hands: model.hands)
                    case .account: AccountRoom(account: account)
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
    @ObservedObject var sync: PetSync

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

            VStack(alignment: .leading, spacing: 8) {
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
                if let level = sync.level(forActivePet: model.activePetID) {
                    LevelBar(level: level)
                }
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
}

/// The pet's level and its way to the next, filling live as it's petted.
private struct LevelBar: View {
    let level: Level

    var body: some View {
        HStack(spacing: 8) {
            Text("Level \(level.number)")
                .font(Theme.rounded(12, .bold))
                .foregroundStyle(Theme.berry)
                .fixedSize()
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surface)
                    Capsule()
                        .fill(Theme.berry)
                        .frame(width: max(8, geo.size.width * level.progress))
                        .animation(.easeOut(duration: 0.3), value: level.progress)
                }
            }
            .frame(height: 8)
            Text("\(level.xpIntoLevel)/\(level.xpForLevel) XP")
                .font(Theme.rounded(11, .medium).monospacedDigit())
                .foregroundStyle(Theme.inkSoft)
                .fixedSize()
        }
        .accessibilityElement()
        .accessibilityLabel("Level \(level.number), \(level.xpIntoLevel) of \(level.xpForLevel) XP")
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

// MARK: Pet

/// The pet itself: which one is out, and how it sits on screen.
private struct PetRoom: View {
    @ObservedObject var model: PetModel
    @ObservedObject var store: PetStore
    @ObservedObject var sync: PetSync
    @AppStorage(Preferences.showPetKey) private var showPet = true
    @AppStorage(Preferences.petHeightKey) private var petHeight = 100.0
    @AppStorage(Preferences.petOpacityKey) private var petOpacity = 1.0
    @AppStorage(Preferences.petPositionKey) private var petPosition = ""
    @AppStorage(Preferences.stillKey) private var still = false
    @State private var dropTargeted = false
    @State private var renaming: Pet?
    @State private var newName = ""

    private let columns = [GridItem(.adaptive(minimum: 132), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: columns, spacing: 12) {
                PetTile(art: .image(DefaultPetImage.shared), name: DefaultPet.name, level: level(of: nil),
                        selected: model.activePetID == nil) { model.choose(nil) }
                ForEach(store.pets) { pet in
                    PetTile(art: .image(store.image(for: pet.id)), name: pet.name, level: level(of: pet.id),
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

            Card(title: "On screen") {
                RoomRow(symbol: "eye.fill", title: "Show \(model.sprite.name)",
                        caption: "Switch off to tuck them out of sight for a while.") {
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
                Divider().overlay(Theme.line)
                RoomRow(symbol: "sunrise.fill", title: "Open at login", caption: model.loginItemError) {
                    Toggle("", isOn: Binding(get: { model.launchesAtLogin },
                                             set: { model.setLaunchesAtLogin($0) }))
                        .labelsHidden().toggleStyle(.switch)
                }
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

    /// A pet's level for its tile (nil for Mochi); the one on screen counts
    /// the XP it's earning right now.
    private func level(of id: UUID?) -> Level? {
        if id == model.activePetID { return sync.level(forActivePet: id) }
        return sync.pet(sync.serverID(forActivePet: id))?.level
    }
}

// MARK: Petting

/// How you pet: the ways that count as a pet, and what you see and hear
/// while you do.
private struct PettingRoom: View {
    @ObservedObject var model: PetModel
    @ObservedObject var sensor: LightSensor
    @ObservedObject var hands: HandStore
    @AppStorage(Preferences.sensorEnabledKey) private var handPetting = true
    @AppStorage(Preferences.sensitivityKey) private var sensitivity = Sensitivity.normal.rawValue
    @AppStorage(Preferences.pointerPettingKey) private var pointerPetting = false
    @AppStorage(Preferences.handKey) private var handPreference = ""
    @AppStorage(Preferences.purrKey) private var purr = false
    @AppStorage(Preferences.purrVolumeKey) private var purrVolume = 0.5
    @AppStorage(Preferences.purrSoundKey) private var purrSound = PurrSound.sgerbic.rawValue
    @AppStorage(Preferences.dogSoundKey) private var dogSound = DogSound.pant.rawValue
    @State private var renamingHand: Hand?
    @State private var handDropTargeted = false
    @State private var newName = ""

    private var level: Sensitivity { Sensitivity(rawValue: sensitivity) ?? .normal }
    /// A dog pants rather than purrs; the sound rows follow the pet on screen.
    private var isDog: Bool { model.sprite.species == .dog }
    private let handColumns = [GridItem(.adaptive(minimum: 92), spacing: 10)]

    var body: some View {
        VStack(spacing: 14) {
            Card(title: "Ways to pet") {
                RoomRow(symbol: "hand.raised.fill", title: "Cover the notch",
                        caption: "The light sensor sits beside the camera.") {
                    Toggle("", isOn: $handPetting).labelsHidden().toggleStyle(.switch)
                }
                if handPetting {
                    sensorDetail
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "cursorarrow.motionlines", title: "Stroke with the pointer",
                        caption: "Sweep it back and forth across \(model.sprite.name).") {
                    Toggle("", isOn: $pointerPetting).labelsHidden().toggleStyle(.switch)
                }
            }

            Card(title: "While you pet") {
                handPicker
                Divider().overlay(Theme.line)
                RoomRow(symbol: "waveform", title: isDog ? "Happy sounds" : "Purr",
                        caption: isDog ? "Real dogs, only while a hand is on them."
                                       : "Real cats, only while a hand is on them.") {
                    Toggle("", isOn: $purr).labelsHidden().toggleStyle(.switch)
                }
                if purr {
                    HStack(spacing: 10) {
                        soundPicker
                        Spacer(minLength: 8)
                        Image(systemName: "speaker.fill").font(.system(size: 10))
                        Slider(value: Binding(get: { purrVolume }, set: { purrVolume = $0; model.previewPurr() }),
                               in: 0...1).frame(width: 130)
                        Image(systemName: "speaker.wave.3.fill").font(.system(size: 12))
                    }
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.leading, 42)
                    .accessibilityElement(children: .contain)
                }
            }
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

    /// Under "Cover the notch": how firm a cover counts, and what the
    /// sensor sees right now.
    private var sensorDetail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Sensitivity", selection: $sensitivity) {
                ForEach(Sensitivity.allCases) { Text($0.rawValue.capitalized).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            Text(caption(level))
                .font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
            HStack(spacing: 8) {
                Circle().fill(statusColor).frame(width: 9, height: 9)
                Text(SensorStatusText.short(sensor.status))
                    .font(Theme.rounded(13, .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Recalibrate") { sensor.restart() }
                    .buttonStyle(SoftButtonStyle())
            }
            .padding(.top, 4)
            if let detail = SensorStatusText.detail(sensor.status) {
                Text(detail).font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
            }
            LightMeter(ratio: sensor.baseline > 0 ? sensor.lux / sensor.baseline : 0,
                       threshold: (sensor.config.coverRatio + sensor.config.uncoverRatio) / 2,
                       petting: sensor.status == .covered, active: sensor.isRunning)
        }
        .padding(.leading, 42)
    }

    /// Which hand strokes the pet on screen while it's petted: none, the
    /// emoji, or one of yours.
    private var handPicker: some View {
        // Read the stored string so the tiles follow the preference.
        let chosen = hands.resolve(HandChoice(rawValue: handPreference))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Hand on screen")
                .font(Theme.rounded(14, .medium)).foregroundStyle(Theme.ink)
            LazyVGrid(columns: handColumns, spacing: 10) {
                PetTile(art: .symbol("hand.raised.slash"), name: "None", compact: true,
                        selected: chosen == .none) { model.chooseHand(.none) }
                PetTile(art: .emoji("\u{1FAF3}"), name: "Emoji", compact: true,
                        selected: chosen == .emoji) { model.chooseHand(.emoji) }
                ForEach(hands.hands) { hand in
                    PetTile(art: .image(hands.image(for: hand.id)), name: hand.name, compact: true,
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
                AdoptTile(importing: false, targeted: false, symbol: "camera.fill", title: "Camera",
                          detail: "your own hand", compact: true) { model.captureHand() }
                AdoptTile(importing: model.importingHand, targeted: handDropTargeted, symbol: "photo.fill",
                          title: "Photo", detail: "or drop one", compact: true) { model.importHandWithPanel() }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                model.importHandPhoto(url)
                return true
            } isTargeted: { handDropTargeted = $0 }
        }
    }

    @ViewBuilder private var soundPicker: some View {
        Group {
            if isDog {
                Picker("Sound", selection: Binding(get: { dogSound }, set: { dogSound = $0; model.previewPurr() })) {
                    ForEach(DogSound.allCases) { Text($0.label).tag($0.rawValue) }
                }
            } else {
                Picker("Sound", selection: Binding(get: { purrSound }, set: { purrSound = $0; model.previewPurr() })) {
                    ForEach(PurrSound.allCases) { Text($0.label).tag($0.rawValue) }
                }
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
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

/// Mochi drawn once, not on every render.
private enum DefaultPetImage {
    static let shared = DefaultPet.image(size: 240)
}

/// A pet, or a hand, to choose: its picture on a peach card, its name, a
/// berry heart on the one in use, and a pet's level in the corner.
private struct PetTile: View {
    enum Art {
        case image(CGImage?)
        case emoji(String)
        case symbol(String)
    }

    let art: Art
    let name: String
    var level: Level?
    /// Smaller, for the hands.
    var compact = false
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: compact ? 6 : 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: compact ? 12 : 14, style: .continuous).fill(Theme.wash)
                    switch art {
                    case .image(let image?):
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .padding(compact ? 6 : 10)
                    case .image(nil):
                        Image(systemName: "questionmark").foregroundStyle(Theme.inkSoft)
                    case .emoji(let emoji):
                        Text(emoji).font(.system(size: compact ? 32 : 52))
                    case .symbol(let symbol):
                        Image(systemName: symbol)
                            .font(.system(size: compact ? 20 : 30, weight: .medium))
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
                .frame(height: compact ? 56 : 96)
                .overlay(alignment: .topLeading) {
                    if let level {
                        Text("Lv \(level.number)")
                            .font(Theme.rounded(11, .bold).monospacedDigit())
                            .foregroundStyle(Theme.berry)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Theme.surface, in: Capsule())
                            .padding(6)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "heart.fill")
                            .font(.system(size: compact ? 9 : 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: compact ? 20 : 24, height: compact ? 20 : 24)
                            .background(Theme.berry, in: Circle())
                            .offset(x: 6, y: -6)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                Text(name).font(Theme.rounded(compact ? 12 : 13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            }
            .padding(compact ? 8 : 10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous)
                .strokeBorder(selected ? Theme.berry : Theme.line, lineWidth: selected ? 2 : 1))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityName)
    }

    private var accessibilityName: String {
        var words = name
        if let level { words += ", level \(level.number)" }
        return selected ? words + ", selected" : words
    }
}

/// The dashed "add one" tile at the end of a grid.
private struct AdoptTile: View {
    let importing: Bool
    let targeted: Bool
    var symbol = "plus.circle.fill"
    var title = "Add from a photo"
    var detail = "or drop one here"
    /// Smaller, for the hands.
    var compact = false
    let adopt: () -> Void

    var body: some View {
        Button(action: adopt) {
            VStack(spacing: compact ? 6 : 8) {
                ZStack {
                    if importing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: targeted ? "arrow.down.circle.fill" : symbol)
                            .font(.system(size: compact ? 20 : 30))
                            .foregroundStyle(Theme.berry)
                    }
                }
                .frame(height: compact ? 56 : 96)
                VStack(spacing: 1) {
                    Text(importing ? "Cutting out…" : title)
                        .font(Theme.rounded(compact ? 12 : 13, .semibold)).foregroundStyle(Theme.ink)
                    Text(importing ? "Lifting them off the background" : detail)
                        .font(Theme.rounded(compact ? 10 : 11)).foregroundStyle(Theme.inkSoft)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(compact ? 8 : 10)
            .frame(maxWidth: .infinity)
            .background(targeted ? Theme.wash : Color.clear,
                        in: RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous)
                .strokeBorder(targeted ? Theme.berry : Theme.inkSoft.opacity(0.5),
                              style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(importing)
    }
}

// MARK: Account

/// You: your name on the server, and the way out.
private struct AccountRoom: View {
    @ObservedObject var account: Account
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Card {
                RoomRow(symbol: "at", title: account.username.map { "@\($0)" } ?? "No username yet",
                        caption: "How friends find you.") {
                    Button("Change…") {
                        newName = account.username ?? ""
                        renaming = true
                    }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(account.working)
                }
                Divider().overlay(Theme.line)
                RoomRow(symbol: "envelope.fill", title: account.email ?? "Email not known yet",
                        caption: "Where your sign-in codes go.") { EmptyView() }
            }

            HStack {
                Button("Sign Out") { Task { await account.signOut() } }
                    .buttonStyle(SoftButtonStyle())
                Spacer()
                Button("Delete Account…") { confirmingDelete = true }
                    .buttonStyle(.plain)
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.alarm)
                    .disabled(account.working)
            }
            .padding(.horizontal, 4)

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
