import AppKit
import PetKit
import ServiceManagement

/// Everything the app knows about the pet right now, and the one place the
/// sensor, the pointer and the clock meet.
///
/// A 10 Hz tick advances the mood (petted if a hand is over the sensor or the
/// pointer is stroking the pet), picks the activity, and persists the mood
/// now and then. The window draws from here; the menu and Settings read and
/// write the rest.
@MainActor
final class PetModel: ObservableObject {
    /// The picture being drawn.
    struct Sprite {
        var image: CGImage
        var isCutout: Bool
        var name: String
    }

    let store: PetStore
    let sensor: LightSensor
    let purr = Purr()

    @Published private(set) var sprite: Sprite
    @Published private(set) var activity: Mood.Activity = .awake
    @Published private(set) var happiness: Double
    @Published private(set) var moodLabel: String
    @Published private(set) var importing = false
    @Published var importError: String?
    @Published var loginItemError: String?

    /// How glum the pet looks right now; see `Mood.gloom`.
    var gloom: Double { Mood(happiness: happiness).gloom }

    /// Seconds on `Self.clock` when `activity` began, for the animator.
    private(set) var activitySince: Double = PetModel.clock
    /// Particle state, advanced by the view as it draws.
    var floaters = Floaters()
    /// Where the pet is on screen, in screen points, for pointer petting.
    var petScreenRect: NSRect = .zero
    /// The pet is being carried; carrying is not stroking.
    var isDragging = false

    private var mood: Mood
    private var handOn = false
    private var pointerPetting = false
    private var lastMouse: NSPoint = .zero
    private var lastStroke = Date.distantPast
    private var lastRoomStroke = Date.distantPast
    private var purrPreviewUntil = Date.distantPast
    private var awakeSince = Date()
    private var lastSave = Date()
    private var timer: Timer?
    private var applied: (sensor: Bool, sensitivity: Sensitivity)?

    /// The steady clock the animation runs on.
    static var clock: Double { Date().timeIntervalSinceReferenceDate }

    init(store: PetStore? = nil) {
        self.store = store ?? PetStore()
        self.sensor = LightSensor(config: Preferences.sensitivity.config)
        let mood = Preferences.loadMood()
        self.mood = mood
        self.happiness = mood.happiness
        self.moodLabel = mood.label
        self.sprite = Self.defaultSprite
        loadSprite()
    }

    // MARK: Lifecycle

    func start() {
        sensor.onCover = { [weak self] in MainActor.assumeIsolated { self?.handOn = true } }
        sensor.onUncover = { [weak self] in MainActor.assumeIsolated { self?.handOn = false } }
        applyPreferences()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPreferences() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        sensor.stop()
        purr.stop()
        mood.advance(to: Date(), petting: false)
        Preferences.save(mood)
    }

    /// Picks up changes made through `@AppStorage` in the menu or Settings.
    func applyPreferences() {
        let wanted = (sensor: Preferences.sensorEnabled, sensitivity: Preferences.sensitivity)
        guard applied.map({ $0.sensor != wanted.sensor || $0.sensitivity != wanted.sensitivity }) ?? true else { return }
        applied = wanted
        sensor.reconfigure(wanted.sensitivity.config)
        if wanted.sensor {
            sensor.start()
        } else {
            sensor.stop()
            handOn = false
        }
    }

    // MARK: The tick

    private func tick() {
        let now = Date()
        trackPointer(now)

        let roomPetting = now.timeIntervalSince(lastRoomStroke) < 0.5
        mood.advance(to: now, petting: handOn || pointerPetting || roomPetting)
        let next = mood.activity(at: now, awakeSince: awakeSince)
        if next != activity {
            activity = next
            activitySince = Self.clock
        }
        if abs(mood.happiness - happiness) >= 0.005 || mood.label != moodLabel {
            happiness = mood.happiness
            moodLabel = mood.label
        }

        let previewing = now < purrPreviewUntil
        if previewing || (Preferences.purr && activity == .petted && Preferences.showPet) {
            purr.start(volume: Preferences.purrVolume)
        } else {
            purr.stop()
        }

        if now.timeIntervalSince(lastSave) > 30 {
            Preferences.save(mood)
            lastSave = now
        }
    }

    /// Pointer petting: moving the pointer across the pet strokes it, and
    /// resting it there wakes it. Polled rather than tracked, so it works
    /// while the window is click-through.
    private func trackPointer(_ now: Date) {
        let mouse = NSEvent.mouseLocation
        defer { lastMouse = mouse }
        guard Preferences.pointerPetting, Preferences.showPet, !isDragging, petScreenRect.contains(mouse) else {
            pointerPetting = false
            return
        }
        if activity == .sleepy || !petScreenRect.contains(lastMouse) {
            awakeSince = now
        }
        if hypot(mouse.x - lastMouse.x, mouse.y - lastMouse.y) > 1.5 {
            lastStroke = now
        }
        pointerPetting = now.timeIntervalSince(lastStroke) < 0.5
    }

    /// A stroke on the pet in the Settings window: pets it (and wakes it)
    /// whatever the pointer-petting setting says, since it is so deliberate.
    func strokeInRoom() {
        let now = Date()
        lastRoomStroke = now
        awakeSince = now
    }

    /// A moment of purr at the current volume, so the volume slider can
    /// be heard while it moves.
    func previewPurr() {
        purrPreviewUntil = Date().addingTimeInterval(1.2)
    }

    // MARK: The pet library

    var activePetID: UUID? { store.pet(Preferences.activePet)?.id }

    func choose(_ id: UUID?) {
        Preferences.activePet = id
        loadSprite()
    }

    func rename(_ id: UUID, to name: String) {
        try? store.rename(id, to: name)
        loadSprite()
    }

    func delete(_ id: UUID) {
        try? store.delete(id)
        if Preferences.activePet == id { Preferences.activePet = nil }
        loadSprite()
    }

    /// Asks for a photo and imports it.
    func importWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose a photo of your pet"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importPhoto(url)
    }

    /// Cuts the pet out of `url` off the main thread, saves it to the
    /// library and makes it the active pet.
    func importPhoto(_ url: URL) {
        guard !importing else { return }
        importing = true
        importError = nil
        let name = PetStore.defaultName(forFile: url.lastPathComponent)
        Task.detached(priority: .userInitiated) {
            let made = PetCutout.load(url).map(PetCutout.make(from:))
            await MainActor.run {
                self.importing = false
                guard let made else {
                    self.importError = "Couldn't read \(url.lastPathComponent) as an image."
                    return
                }
                do {
                    let pet = try self.store.add(image: made.image, name: name, isCutout: made.isCutout)
                    self.choose(pet.id)
                } catch {
                    self.importError = "Couldn't save the pet: \(error.localizedDescription)"
                }
            }
        }
    }

    private func loadSprite() {
        if let pet = store.pet(Preferences.activePet), let image = store.image(for: pet.id) {
            sprite = Sprite(image: image, isCutout: pet.isCutout, name: pet.name)
        } else {
            sprite = Self.defaultSprite
        }
    }

    private static var defaultSprite: Sprite {
        Sprite(image: DefaultPet.image()!, isCutout: true, name: DefaultPet.name)
    }

    // MARK: Launch at login

    var launchesAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setLaunchesAtLogin(_ on: Bool) {
        loginItemError = nil
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginItemError = "Only the bundled app can open at login (make app). \(error.localizedDescription)"
        }
        objectWillChange.send()
    }
}
