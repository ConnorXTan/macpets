import AppKit
import PetKit
import SwiftUI

/// The first thing after signing in on a Mac for the first time: how to pet,
/// tried for real. The pet on the cushion is the live one, a meter fills as
/// the sensor is covered, and the guide cheers once the pet is petted. Where
/// the sensor can't help (none, hand petting off, or the lid shut), pointer
/// petting is offered instead. Shown once per Mac
/// (`Preferences.pettingGuideShownKey`), never on a saved sign-in.
struct PettingGuide: View {
    @ObservedObject var model: PetModel
    @ObservedObject var sensor: LightSensor
    @AppStorage(Preferences.pointerPettingKey) private var pointerPetting = false
    let done: () -> Void
    /// Petted at least once since the guide opened.
    @State private var petted = false

    var body: some View {
        PettingGuideContent(name: model.sprite.name, status: sensor.status, lux: sensor.lux, room: sensor.room,
                            petted: petted, pointerPetting: pointerPetting,
                            turnOnPointer: { pointerPetting = true }, done: done) {
            PetView(model: model, petHeight: 84, isPreview: true)
        }
        .onChange(of: model.activity) {
            if model.activity == .petted { petted = true }
        }
    }
}

/// What the guide shows for a sensor state, apart from the live pieces.
struct PettingGuideContent<Pet: View>: View {
    let name: String
    let status: LightSensor.Status
    let lux: Double
    let room: Double
    let petted: Bool
    let pointerPetting: Bool
    let turnOnPointer: () -> Void
    let done: () -> Void
    @ViewBuilder var pet: Pet

    /// The sensor is reading, so covering it pets.
    private var sensorWorks: Bool {
        switch status {
        case .armed, .covered, .dark: return true
        case .off, .unavailable, .lidClosed: return false
        }
    }

    private var title: String { petted ? "That's it!" : "Pet \(name)" }

    private var caption: String {
        if petted { return "\(name) loves that. Every minute of petting earns XP." }
        if sensorWorks {
            return "Cover the light sensor with your hand. It's at the top of your screen, next to the camera, "
                + "right above \(name)."
        }
        if pointerPetting {
            return "Move the pointer back and forth over \(name), at the top of your screen, to stroke it."
        }
        switch status {
        case .lidClosed:
            return "The light sensor is in the lid, so while it's shut, stroke \(name) with the pointer instead."
        case .off:
            return "Covering the sensor is off in Settings, so stroke \(name) with the pointer instead."
        default:
            return "Mac Pets can't read this Mac's light sensor, so stroke \(name) with the pointer instead."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Circle()
                    .fill(LinearGradient(colors: [Theme.wash, Theme.surface], startPoint: .bottom, endPoint: .top))
                    .frame(width: 128, height: 128)
                    .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.12), radius: 10, y: 4)
                pet
                    .frame(width: 128, height: 110)
                    .offset(y: -14)
            }
            .frame(height: 128)
            .accessibilityHidden(true)
            .padding(.bottom, 18)

            VStack(spacing: 18) {
                Heading(title: title, caption: caption)
                if sensorWorks && !petted {
                    ShadeMeter(lux: lux, room: room, dark: status == .dark)
                        .frame(width: 220)
                }
                if !sensorWorks && !pointerPetting && !petted {
                    PrimaryButton(title: "Turn On Pointer Petting", busyTitle: "", busy: false, action: turnOnPointer)
                } else {
                    PrimaryButton(title: petted ? "Done" : "Got It", busyTitle: "", busy: false, action: done)
                }
                if sensorWorks && !pointerPetting && !petted {
                    LinkButton(title: "Or stroke it with the pointer", action: turnOnPointer)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: petted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
        .padding(.top, 44)
        .padding(.bottom, 26)
        .frame(width: SignInView.size.width, height: SignInView.size.height)
        .background(Theme.paper)
        .background(RoomWindowChrome())
        .tint(Theme.berry)
    }
}

/// The guide's window: shown once, after the first sign-in on this Mac.
@MainActor
enum PettingGuideWindow {
    private static var window: NSWindow?

    /// Shows the guide if this Mac hasn't had it yet.
    static func showOnce(_ model: PetModel) {
        guard !UserDefaults.standard.bool(forKey: Preferences.pettingGuideShownKey) else { return }
        UserDefaults.standard.set(true, forKey: Preferences.pettingGuideShownKey)
        let host = NSHostingController(rootView: PettingGuide(model: model, sensor: model.sensor) { close() })
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.setFrame(NSRect(origin: .zero, size: SignInView.size), display: false)
        window.title = "How to Pet"
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    static func close() {
        window?.close()
        window = nil
    }
}
