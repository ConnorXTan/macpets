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
        /// Picks the sound it makes while petted.
        var species: Species
        /// Where the top of the pet is across the picture, for the petting
        /// hand to rest on (see `PetCutout.topEdge`). Flat for a framed photo.
        var topEdge: [Double]

        init(image: CGImage, isCutout: Bool, name: String, species: Species) {
            self.image = image
            self.isCutout = isCutout
            self.name = name
            self.species = species
            topEdge = isCutout ? PetCutout.topEdge(image) : [0]
        }
    }

    let store: PetStore
    let hands: HandStore
    let sensor: LightSensor
    let purr = Purr()
    /// The guided sensor test, kept here so it outlives the Settings window.
    private(set) lazy var sensorTest = SensorTestRun(sensor: sensor)
    /// Told about imports, renames and deletes, to keep the server in step.
    var sync: PetSync?
    /// Counts petted time towards XP.
    var xp: XPReporter?

    @Published private(set) var sprite: Sprite
    /// The hand drawn stroking the pet while petted; nil for none.
    @Published private(set) var hand: PetView.HandLook?
    @Published private(set) var activity: Mood.Activity = .awake
    /// How often the pet needs drawing now (`DrawRate`).
    @Published private(set) var drawRate: DrawRate = .fast
    /// Whether the pet on screen can be seen at all: no frames while the
    /// screen is locked or asleep, or its window is covered.
    @Published private(set) var petShown = true
    /// The pet's window isn't covered by others (`NotchWindow` says).
    var windowVisible = true {
        didSet { updateDrawing() }
    }
    @Published private(set) var happiness: Double
    @Published private(set) var moodLabel: String
    @Published private(set) var importing = false
    /// A hand is being measured from a photo and painted.
    @Published private(set) var importingHand = false
    @Published var importError: String?
    @Published var loginItemError: String?

    /// The lid is shut with the Mac awake on another display.
    var lidClosed: Bool { presence.lidClosed }

    /// How glum the pet looks right now; see `Mood.gloom`.
    var gloom: Double { Mood(happiness: happiness).gloom }

    /// Seconds on `Self.clock` when `activity` began, for the animator.
    private(set) var activitySince: Double = PetModel.clock
    /// Particle state, advanced by the view as it draws.
    var floaters = Floaters()
    /// The "+1"s popping out around the pet as it earns XP.
    private(set) var xpBursts = XPBursts()
    /// Where the pet is on screen, in screen points, for pointer petting.
    var petScreenRect: NSRect = .zero
    /// The pet is being carried; carrying is not stroking.
    var isDragging = false

    private var mood: Mood
    private var handOn = false
    private var pointerPetting = false
    private var lastMouse: NSPoint = .zero
    private var lastStroke = Date.distantPast
    /// Pointer petting by a program (a mouse jiggler) earns no XP.
    private var strokeCheck = StrokeCheck()
    /// Nobody at the Mac (locked, display asleep, screensaver): no XP.
    private let presence = Presence()
    private var purrPreviewUntil = Date.distantPast
    private var awakeSince = Date()
    private var lastSave = Date()
    private var timer: Timer?
    private var defaultsObserver: NSObjectProtocol?
    private var appliedSensor: SensorWanted?

    /// Whether the light sensor should be running.
    private enum SensorWanted {
        case on, off, lidClosed
    }
    /// The hand preference `hand` was loaded for.
    private var appliedHand: HandChoice?
    /// Painting the chosen hand's curl stages.
    private var handPainting: Task<Void, Never>?

    /// The steady clock the animation runs on.
    static var clock: Double { Date().timeIntervalSinceReferenceDate }

    init(store: PetStore? = nil, hands: HandStore? = nil) {
        self.store = store ?? PetStore()
        self.hands = hands ?? HandStore()
        self.sensor = LightSensor()
        let mood = Preferences.loadMood()
        self.mood = mood
        self.happiness = mood.happiness
        self.moodLabel = mood.label
        self.sprite = Self.defaultSprite
        loadSprite()
        loadHand()
    }

    // MARK: Lifecycle

    /// Wakes the pet: the sensor, the tick, and watching the preferences.
    /// Started on signing in, stopped on signing out; either twice is fine.
    func start() {
        guard timer == nil else { return }
        sensor.onCover = { [weak self] in MainActor.assumeIsolated { self?.handOn = true } }
        sensor.onUncover = { [weak self] in MainActor.assumeIsolated { self?.handOn = false } }
        // The room may be nothing like it was when the lid closed.
        presence.onWake = { [weak self] in self?.sensor.recalibrate() }
        presence.onLid = { [weak self] in self?.applySensor() }
        presence.start()
        applyPreferences()
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPreferences() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        guard let timer else { return }
        timer.invalidate()
        self.timer = nil
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        defaultsObserver = nil
        sensor.stop()
        presence.stop()
        appliedSensor = nil
        handOn = false
        pointerPetting = false
        purr.stop()
        mood.advance(to: Date(), petting: false)
        Preferences.save(mood)
    }

    /// Picks up changes made through `@AppStorage` in the menu or Settings.
    func applyPreferences() {
        if Preferences.hand != appliedHand { loadHand() }
        applySensor()
    }

    /// The sensor runs while Cover the sensor is on, except with the lid
    /// shut on another display: the sensor is in the lid, and the dark under
    /// it would count as a hand all day.
    private func applySensor() {
        let wanted: SensorWanted = !Preferences.sensorEnabled ? .off : presence.lidClosed ? .lidClosed : .on
        guard wanted != appliedSensor else { return }
        appliedSensor = wanted
        switch wanted {
        case .on:
            sensor.start()
        case .off:
            sensor.stop()
            handOn = false
        case .lidClosed:
            sensor.stopForClosedLid()
            handOn = false
        }
    }

    /// XP just earned: a "+1" pops out around the pet for each point.
    func earned(_ points: Int) {
        xpBursts.add(points, at: Self.clock)
        updateDrawing()
    }

    /// Picks the frame rate for what the pet is doing, and whether it's
    /// drawn at all. Published only when it changes.
    private func updateDrawing() {
        let t = Self.clock
        let rate = DrawRate.of(activity, at: t, gloom: gloom, still: Preferences.still,
                               quickEffects: floaters.has(.heart, at: t) || xpBursts.showing(at: t))
        if rate != drawRate { drawRate = rate }
        let shown = windowVisible && !presence.isAway
        if shown != petShown { petShown = shown }
    }

    // MARK: The tick

    private func tick() {
        let now = Date()
        trackPointer(now)

        // A hidden pet can't be petted, by hand or pointer.
        let byHand = handOn && Preferences.showPet
        let petted = byHand || pointerPetting
        mood.advance(to: now, petting: petted)
        // XP needs someone at the Mac, and a hand rather than a program on the pointer.
        let earning = (byHand || (pointerPetting && !strokeCheck.isRobotic)) && !presence.isAway
        xp?.tick(petted: earning, now: now)
        let next = mood.activity(at: now, awakeSince: awakeSince)
        if next != activity {
            activity = next
            activitySince = Self.clock
        }
        if abs(mood.happiness - happiness) >= 0.005 || mood.label != moodLabel {
            happiness = mood.happiness
            moodLabel = mood.label
        }
        updateDrawing()

        let previewing = now < purrPreviewUntil
        if previewing || (Preferences.purr && activity == .petted && Preferences.showPet) {
            purr.start(volume: Preferences.purrVolume, sound: Preferences.pettingSound(for: sprite.species))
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
            strokeCheck.leave()
            return
        }
        strokeCheck.add(x: mouse.x, y: mouse.y, at: now.timeIntervalSinceReferenceDate)
        if activity == .sleepy || !petScreenRect.contains(lastMouse) {
            awakeSince = now
        }
        if hypot(mouse.x - lastMouse.x, mouse.y - lastMouse.y) > 1.5 {
            lastStroke = now
        }
        pointerPetting = now.timeIntervalSince(lastStroke) < 0.5
    }

    /// A moment of the petting sound at the current volume, for the active
    /// pet's species, so the volume slider and sound picker can be heard
    /// while they change.
    func previewPurr() {
        purrPreviewUntil = Date().addingTimeInterval(1.2)
    }

    // MARK: The pet library

    var activePetID: UUID? { store.pet(Preferences.activePet)?.id }

    func choose(_ id: UUID?) {
        Preferences.activePet = id
        sync?.activeChanged(activePetID)
        loadSprite()
    }

    func rename(_ id: UUID, to name: String) {
        if (try? store.rename(id, to: name)) != nil { sync?.renamed(id) }
        loadSprite()
    }

    func delete(_ id: UUID) {
        try? store.delete(id)
        // Gone from this Mac either way (perhaps already, in Finder).
        sync?.deleted(id)
        if Preferences.activePet == id {
            Preferences.activePet = nil
            sync?.activeChanged(nil)
        }
        loadSprite()
    }

    /// Asks for a photo and imports it.
    func importWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose a photo of your cat or dog"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importPhoto(url)
    }

    /// Cuts the pet out of `url` off the main thread, saves it to the
    /// library and makes it the active pet. A photo with no cat or dog in
    /// it is refused, and the owner is asked for another.
    func importPhoto(_ url: URL) {
        guard !importing else { return }
        importing = true
        importError = nil
        Task.detached(priority: .userInitiated) {
            let outcome: Result<PetCutout.Result, Error>? = PetCutout.load(url).map { photo in
                Result { try PetCutout.make(from: photo) }
            }
            await MainActor.run {
                self.importing = false
                let made: PetCutout.Result
                switch outcome {
                case .success(let result)?:
                    made = result
                case .failure(let failure as PetCutout.Failure)?:
                    self.askForAnotherPhoto(failure)
                    return
                default:
                    self.importError = "Couldn't read \(url.lastPathComponent) as an image."
                    return
                }
                do {
                    let pet = try self.store.add(image: made.image, name: PetStore.defaultName(for: made.species),
                                                 isCutout: made.isCutout, species: made.species)
                    self.sync?.added(pet.id)
                    self.choose(pet.id)
                } catch {
                    self.importError = "Couldn't save the pet: \(error.localizedDescription)"
                }
            }
        }
    }

    /// Says why the photo was refused and offers to pick another. An alert
    /// rather than words in Settings, since the photo may have come from the
    /// menu bar panel.
    private func askForAnotherPhoto(_ failure: PetCutout.Failure) {
        let alert = NSAlert()
        alert.messageText = "That's not a cat or a dog"
        alert.informativeText = failure.message
        alert.addButton(withTitle: "Choose Another Photo…")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            importWithPanel()
        }
    }

    /// Someone else signed in: the pet on screen may not be theirs, in which
    /// case Mochi comes out (the choice is kept for when its owner is back).
    func accountChanged() {
        loadSprite()
    }

    private func loadSprite() {
        if let pet = store.pet(Preferences.activePet), let image = store.image(for: pet.id) {
            sprite = Sprite(image: image, isCutout: pet.isCutout, name: pet.name, species: pet.species)
        } else {
            sprite = Self.defaultSprite
        }
    }

    private static var defaultSprite: Sprite {
        Sprite(image: DefaultPet.image()!, isCutout: true, name: DefaultPet.name, species: DefaultPet.species)
    }

    // MARK: The hand library

    /// The hand chosen, or none if it has since been deleted.
    var handChoice: HandChoice { hands.resolve(Preferences.hand) }

    func chooseHand(_ choice: HandChoice) {
        Preferences.hand = choice
        loadHand()
    }

    func renameHand(_ id: UUID, to name: String) {
        try? hands.rename(id, to: name)
    }

    func deleteHand(_ id: UUID) {
        try? hands.delete(id)
        if Preferences.hand == .captured(id) { Preferences.hand = .none }
        loadHand()
    }

    /// Opens the camera to capture the user's hand, then saves the hand
    /// painted from it to the library and makes it the petting hand.
    func captureHand() {
        HandCaptureWindow.present { [weak self] painted in
            guard let self, let painted else { return }
            do {
                let hand = try self.hands.add(image: painted.image, name: self.hands.nextName(),
                                              profile: painted.profile)
                self.chooseHand(.captured(hand.id))
            } catch {
                self.importError = "Couldn't save the hand: \(error.localizedDescription)"
            }
        }
    }

    /// Asks for a photo of a hand and imports it.
    func importHandWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose a photo of your hand"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importHandPhoto(url)
    }

    /// Paints a hand from the photo at `url` off the main thread (measured
    /// from the hand Vision finds there; none of the photo's pixels are
    /// kept), saves it to the library and makes it the petting hand.
    func importHandPhoto(_ url: URL) {
        guard !importingHand else { return }
        importingHand = true
        importError = nil
        Task.detached(priority: .userInitiated) {
            let result: Result<PaintedHand, Error>
            if let photo = PetCutout.load(url) {
                result = Result { try HandPainter.paint(from: photo) }
            } else {
                result = .failure(CocoaError(.fileReadCorruptFile))
            }
            await MainActor.run {
                self.importingHand = false
                switch result {
                case .success(let painted):
                    do {
                        let hand = try self.hands.add(image: painted.image, name: self.hands.nextName(),
                                                      profile: painted.profile)
                        self.chooseHand(.captured(hand.id))
                    } catch {
                        self.importError = "Couldn't save the hand: \(error.localizedDescription)"
                    }
                case .failure(let failure as HandCutout.Failure):
                    self.importError = failure.message
                case .failure:
                    self.importError = "Couldn't read \(url.lastPathComponent) as an image."
                }
            }
        }
    }

    /// Shows the chosen hand. A hand painted from a profile is first shown
    /// as its saved picture while its curl stages are painted off the main
    /// thread (6 pictures about 150x256 pixels, under 1 MB, ~35 ms), then
    /// strokes with them.
    private func loadHand() {
        appliedHand = Preferences.hand
        handPainting?.cancel()
        handPainting = nil
        let choice = handChoice
        switch choice {
        case .none: hand = nil
        case .emoji: hand = .emoji
        case .captured(let id):
            hand = hands.image(for: id).map { .image($0) }
            guard let profile = hands.profile(for: id) else { return }
            let height = PetView.paintedHandHeight
            handPainting = Task.detached(priority: .userInitiated) { [weak self] in
                let stages = HandPainter.stages(profile, height: height)
                guard !Task.isCancelled else { return }
                await self?.showPainted(stages, for: choice)
            }
        }
    }

    private func showPainted(_ stages: [CGImage], for choice: HandChoice) {
        guard handChoice == choice, !stages.isEmpty else { return }
        hand = .painted(stages)
    }

    // MARK: Launch at login

    /// Kept rather than asked for: asking macOS is a round trip to a system
    /// service, and Settings redraws many times a second while petted.
    @Published private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled

    /// Picks up a change made in System Settings meanwhile.
    func refreshLaunchesAtLogin() {
        let enabled = SMAppService.mainApp.status == .enabled
        if enabled != launchesAtLogin { launchesAtLogin = enabled }
    }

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
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}
