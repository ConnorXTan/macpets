import PetKit
import SwiftUI

/// The menu bar panel, a glance and a few quick switches: the pet itself,
/// alive, with its mood and level; which pet is out; showing it and its
/// purr; and the way into Settings, where everything else lives. Signed
/// out, only the way to sign in.
///
/// A panel rather than a menu: a menu rebuilds its items whenever anything
/// it shows changes, which the sensor and the live XP do many times a
/// second, and every rebuild drops the highlight under the pointer.
struct MenuView: View {
    @ObservedObject var model: PetModel
    @ObservedObject var store: PetStore
    @ObservedObject var sensor: LightSensor
    @ObservedObject var account: Account
    @ObservedObject var sync: PetSync
    @ObservedObject var xp: XPReporter
    @ObservedObject var updates: Updates = .off
    @AppStorage(Preferences.showPetKey) private var showPet = true
    @AppStorage(Preferences.purrKey) private var purr = false
    @AppStorage(Preferences.petPositionKey) private var petPosition = ""
    @Environment(\.openSettings) private var openSettings
    /// The panel this is drawn in, so opening another window can put it away.
    @State private var panel = PanelRef()

    var body: some View {
        Group {
            if account.state == .signedIn {
                signedIn
            } else {
                signedOut
            }
        }
        .frame(width: 300)
        .background(Theme.paper)
        .background(WindowReader { panel.window = $0 })
        .tint(Theme.berry)
    }

    // MARK: Signed in

    private var signedIn: some View {
        VStack(spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 14) {
                if xp.afk {
                    AFKNotice(dark: sensor.status == .dark)
                        .transition(.opacity)
                }
                petPicker
                VStack(alignment: .leading, spacing: 10) {
                    SwitchRow(symbol: "eye.fill", title: "Show \(model.sprite.name)", isOn: $showPet)
                    SwitchRow(symbol: "waveform", title: model.sprite.species == .dog ? "Happy sounds" : "Purr",
                              isOn: $purr)
                    if !petPosition.isEmpty {
                        HStack(spacing: 10) {
                            Bubble(symbol: "hand.draw")
                            Text("Wandered off")
                                .font(Theme.rounded(13, .medium)).foregroundStyle(Theme.ink)
                            Spacer()
                            Button("Recenter") { petPosition = "" }
                                .buttonStyle(SoftButtonStyle())
                                .controlSize(.small)
                        }
                    }
                }
                if let trouble = SensorStatusText.trouble(sensor.status) {
                    Label(trouble, systemImage: "exclamationmark.circle.fill")
                        .font(Theme.rounded(12, .medium))
                        .foregroundStyle(Theme.alarm)
                }
            }
            .padding(16)
            footer
        }
    }

    /// The pet on screen, alive, with its mood and level.
    private var header: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(Theme.ink.opacity(0.10))
                    .frame(width: 52, height: 8)
                PetView(model: model, petHeight: 58, isPreview: true)
            }
            .frame(width: 86, height: 74)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(model.sprite.name)
                    .font(Theme.rounded(18, .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                HStack(spacing: 2) {
                    let filled = Int((model.happiness * 5).rounded())
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: i < filled ? "heart.fill" : "heart")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.berry)
                    }
                    Text(model.moodLabel)
                        .font(Theme.rounded(12, .medium))
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(1)
                        .padding(.leading, 5)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(model.sprite.name) is \(model.moodLabel)")
                if let level = sync.level(forActivePet: model.activePetID) {
                    LevelBar(level: level, stacked: true)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(LinearGradient(colors: [Theme.wash, Theme.paper], startPoint: .top, endPoint: .bottom))
    }

    /// Which pet is out: a row of little portraits, and one to add.
    private var petPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                Avatar(image: DefaultPetPortrait.shared, name: DefaultPet.name,
                       selected: model.activePetID == nil) { model.choose(nil) }
                ForEach(store.pets) { pet in
                    Avatar(image: store.image(for: pet.id), name: pet.name,
                           selected: model.activePetID == pet.id) { model.choose(pet.id) }
                }
                Button {
                    model.importWithPanel()
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().strokeBorder(Theme.inkSoft.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            if model.importing {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.berry)
                            }
                        }
                        .frame(width: 44, height: 44)
                        Text("Add").font(Theme.rounded(11, .medium)).foregroundStyle(Theme.inkSoft)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.importing)
                .help("Import a photo of your pet")
                .accessibilityLabel("Add a pet from a photo")
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.never)
    }

    private var footer: some View {
        HStack {
            Button("Settings") {
                MenuPanel.close(panel.window)
                SettingsWindow.show(openSettings)
            }
            .buttonStyle(SoftButtonStyle())
            .keyboardShortcut(",")
            Spacer()
            if updates.isEnabled {
                Button {
                    MenuPanel.close(panel.window)
                    updates.check()
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!updates.canCheck)
                .help("Check for Updates…")
                .accessibilityLabel("Check for Updates")
                .padding(.trailing, 6)
            }
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.inkSoft)
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    // MARK: Signed out

    private var signedOut: some View {
        VStack(spacing: 12) {
            if let mochi = DefaultPetPortrait.shared {
                Image(decorative: mochi, scale: 1)
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(height: 64)
                    .saturation(0.2)
                    .opacity(0.8)
            }
            Text("Sign in to wake your pet")
                .font(Theme.rounded(15, .semibold))
                .foregroundStyle(Theme.ink)
            Button("Sign In…") {
                MenuPanel.close(panel.window)
                SignInWindow.show(account)
            }
            .buttonStyle(SoftButtonStyle(prominent: true))
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(Theme.rounded(12, .semibold))
                .foregroundStyle(Theme.inkSoft)
                .keyboardShortcut("q")
        }
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
    }
}

/// Petted five minutes without a break: XP comes at a tenth until the hand
/// lifts. Amber, not alarm red: nothing's wrong, it's just a heads-up. In a
/// room too dark to feel a hand, the dark is the hand, so light lifts it.
private struct AFKNotice: View {
    let dark: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 13, weight: .semibold))
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("AFK detected, XP cut to 1/10")
                    .font(Theme.rounded(12, .bold))
                Text(dark ? "Turn a light on to reset."
                          : "Lift your hand for 3 seconds to reset.")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.caution)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(Theme.honey.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A switch in the panel: a symbol in a peach bubble, a label, a small switch.
private struct SwitchRow: View {
    let symbol: String
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Bubble(symbol: symbol)
            Text(title).font(Theme.rounded(13, .medium)).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A row's symbol in a small peach bubble.
private struct Bubble: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.berry)
            .frame(width: 26, height: 26)
            .background(Theme.wash, in: Circle())
    }
}

/// A pet's portrait to pick: round, on peach, ringed in berry when it's out.
private struct Avatar: View {
    let image: CGImage?
    let name: String
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(Theme.wash)
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable().interpolation(.high).scaledToFit()
                            .padding(5)
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(selected ? Theme.berry : Color.clear, lineWidth: 2))
                .padding(2)
                .overlay(Circle().strokeBorder(selected ? Theme.berry.opacity(0.25) : Color.clear, lineWidth: 2))
                Text(name)
                    .font(Theme.rounded(11, selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Theme.ink : Theme.inkSoft)
                    .lineLimit(1)
                    .frame(maxWidth: 56)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: selected)
        .accessibilityLabel(selected ? "\(name), out now" : name)
    }
}

/// Mochi drawn once, small, for the panel.
private enum DefaultPetPortrait {
    static let shared = DefaultPet.image(size: 160)
}

/// Puts the menu bar panel away when another window takes over. A panel
/// opened from the paw doesn't close by itself when Settings opens, and
/// there's no call to close it; pressing the paw's button again does, just
/// like a second click, so the paw and the panel stay in step and the next
/// click opens it as usual.
@MainActor
enum MenuPanel {
    static func close(_ panel: NSWindow?) {
        guard let panel, panel.isVisible else { return }
        if let paw = pawButton() {
            paw.performClick(nil)
        } else {
            panel.orderOut(nil)
        }
    }

    /// The paw: the app's one status bar button.
    static func pawButton() -> NSStatusBarButton? {
        for window in NSApp.windows where window.className.contains("StatusBar") {
            if let button = find(in: window.contentView) { return button }
        }
        return nil
    }

    private static func find(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let button = view as? NSStatusBarButton { return button }
        for subview in view.subviews {
            if let button = find(in: subview) { return button }
        }
        return nil
    }
}

/// Where the panel's window is kept: a reference, so finding it doesn't
/// count as a change to the view.
final class PanelRef {
    weak var window: NSWindow?
}

/// Hands back the window a view is in, once it has one.
private struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            if let window = view?.window { found(window) }
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if let window = view.window { found(window) }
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
            DispatchQueue.main.async { bringFront() }
        }
    }

    /// The same from AppKit, with no SwiftUI environment to hand: through the
    /// Settings… item SwiftUI puts in the app menu.
    static func showFromMenu() {
        let item = NSApp.mainMenu?.items.first?.submenu?.items.first { $0.keyEquivalent == "," }
        guard let item, let action = item.action else { return }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(action, to: item.target, from: item)
        DispatchQueue.main.async { bringFront() }
    }

    private static func bringFront() {
        for window in NSApp.windows where window.identifier?.rawValue == identifier {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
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
        case .armed: return "Cover the sensor to pet"
        case .covered: return "Being petted"
        case .dark: return "Petted in the dark"
        case .unavailable: return "No light sensor"
        case .lidClosed: return "Lid closed"
        }
    }

    /// The status, only when it needs you: no sensor, or a shut lid.
    static func trouble(_ status: LightSensor.Status) -> String? {
        switch status {
        case .unavailable, .lidClosed: return short(status)
        case .off, .armed, .covered, .dark: return nil
        }
    }

    static func detail(_ status: LightSensor.Status) -> String? {
        switch status {
        case .unavailable(let why): return why
        case .lidClosed: return "The light sensor is in the lid, so it can't feel a hand while the lid is shut. "
            + "Stroke with the pointer still works."
        default: return nil
        }
    }
}
