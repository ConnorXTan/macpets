import AppKit
import ImageIO
import PetKit
import SwiftUI
import UniformTypeIdentifiers

/// Development aid for the demo video (`make demo-frames`): with
/// `MACPETS_RENDER_DEMO=<dir>` set, main.swift renders the pet's real
/// animation, drawn by `PetView.draw`, as transparent PNG frame sequences in
/// `<dir>/frames/<clip>/` with a `manifest.json`, plus a few stills in
/// `<dir>/stills/`, then exits without showing any UI. The dog clip needs a
/// photo in `MACPETS_DEMO_DOG`; the "mine" clip uses the first pet in the
/// library, read-only. Missing inputs skip their clip.
@MainActor
enum DemoRenderer {
    static let fps = 60
    static let canvas = CGSize(width: 400, height: 240)
    static let scale = 2.0
    static let petHeight = 100.0

    struct Clip {
        var name: String
        var sprite: PetModel.Sprite
        var segments: [(activity: Mood.Activity, seconds: Double)]
        var gloom: Double = 0
        /// Seconds into the clip the first idle hop should land, if any.
        var hopAt: Double?
        /// Drawn without the petting hand.
        var noHand = false
    }

    /// Renders everything into `dir`; returns the process exit status.
    static func run(into dir: URL) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let env = ProcessInfo.processInfo.environment
        let frames = dir.appendingPathComponent("frames"), stills = dir.appendingPathComponent("stills")
        do {
            try FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: stills, withIntermediateDirectories: true)
        } catch {
            print("demo: can't create \(dir.path): \(error)")
            return 1
        }

        let mochi = PetModel.Sprite(image: DefaultPet.image()!, isCutout: true, name: DefaultPet.name,
                                    species: DefaultPet.species)
        write(DefaultPet.image(size: 1600)!, to: stills.appendingPathComponent("mochi.png"))
        // Hands painted in a few skin tones, for the "a hand of your own" scene.
        for (name, skin) in demoSkins {
            var profile = HandProfile.standard
            profile.skin = skin
            write(HandPainter.render(profile.clamped(), height: 1024), to: stills.appendingPathComponent("hand-\(name).png"))
        }

        // "+1"s popping out all around a petted Mochi.
        writeXPStill(mochi, to: stills.appendingPathComponent("xp-bursts.png"))

        var clips = [
            Clip(name: "idle", sprite: mochi, segments: [(.awake, 6)], hopAt: 2),
            Clip(name: "petted", sprite: mochi, segments: [(.awake, 1), (.petted, 6), (.glowing, 4), (.awake, 1)]),
            Clip(name: "sleepy", sprite: mochi, segments: [(.sleepy, 6)]),
            // The happy bounce, kept going: in the app it dies away over the
            // afterglow, so for a looping card it restarts every 1.4 s. The
            // short lead-in puts each restart where the bounce touches down
            // (the clip starts at t = 10 000, 0.15 s past one), so it doesn't jump.
            // No hand: nobody is petting it, it's just happy.
            Clip(name: "happy", sprite: mochi, segments: [(.awake, 0.2)] + Array(repeating: (.glowing, 1.4), count: 6), noHand: true),
            Clip(name: "gloomy", sprite: mochi, segments: [(.awake, 4)], gloom: Mood(happiness: 0.1).gloom),
        ]
        let pettedAgain: [(activity: Mood.Activity, seconds: Double)] = [(.awake, 1), (.petted, 5), (.glowing, 3)]

        var dog: PetModel.Sprite?
        if let path = env["MACPETS_DEMO_DOG"], !path.isEmpty {
            let url = URL(fileURLWithPath: path)
            if let photo = PetCutout.load(url) {
                if let small = PetCutout.load(url, maxPixels: 1600) {
                    write(small, to: stills.appendingPathComponent("dog-photo.png"))
                }
                let made = PetCutout.make(from: photo)
                print("demo: dog photo -> species \(made.species.rawValue), cut out \(made.isCutout)")
                write(made.image, to: stills.appendingPathComponent("dog-cutout.png"))
                dog = PetModel.Sprite(image: made.image, isCutout: made.isCutout,
                                      name: PetStore.defaultName(for: made.species), species: made.species)
                clips.append(Clip(name: "dog", sprite: dog!, segments: pettedAgain))
            } else {
                print("demo: can't read \(path), skipping the dog")
            }
        } else {
            print("demo: MACPETS_DEMO_DOG not set, skipping the dog")
        }

        // Only reads the library.
        let library = PetStore(directory: PetStore.defaultDirectory)
        var mine: (pet: Pet, image: CGImage)?
        if let pet = library.pets.first, let image = library.image(for: pet.id) {
            mine = (pet, image)
            write(image, to: stills.appendingPathComponent("mine-cutout.png"))
            clips.append(Clip(name: "mine", sprite: PetModel.Sprite(image: image, isCutout: pet.isCutout,
                                                                    name: pet.name, species: pet.species),
                              segments: pettedAgain))
        } else {
            print("demo: no pet in \(library.directory.path), skipping \"mine\"")
        }

        var manifest: [String: Any] = [:]
        for clip in clips {
            let out = frames.appendingPathComponent(clip.name)
            try? FileManager.default.removeItem(at: out)
            try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            manifest[clip.name] = render(clip, into: out)
        }
        let json: [String: Any] = ["fps": fps, "width": Int(canvas.width * scale),
                                   "height": Int(canvas.height * scale), "scale": Int(scale), "clips": manifest]
        if let data = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: frames.appendingPathComponent("manifest.json"))
        }

        renderSettings(dog: dog, mine: mine, into: stills)
        return 0
    }

    // MARK: Clips

    /// Draws a clip frame by frame on a fixed clock and returns its manifest entry.
    private static func render(_ clip: Clip, into dir: URL) -> [String: Any] {
        let start = startTime(hopAt: clip.hopAt)
        // Cut into the steady state: the first activity has been going a while.
        var since = start - 10
        var floaters = Floaters()
        let first = clip.segments[0].activity
        for k in stride(from: 3 * fps, to: 0, by: -1) {
            floaters.tick(at: start - Double(k) / Double(fps), emitting: emission(first))
        }

        let box = FloaterBox(floaters)
        var segments: [[String: Any]] = []
        var frame = 0
        let began = Date()
        for (index, segment) in clip.segments.enumerated() {
            let count = Int((segment.seconds * Double(fps)).rounded())
            if index > 0 { since = start + Double(frame) / Double(fps) }
            segments.append(["activity": segment.activity.rawValue, "from": frame, "to": frame + count - 1])
            let state = PetView.State(sprite: clip.sprite, activity: segment.activity,
                                      activitySince: since, gloom: clip.gloom, hand: clip.noHand ? nil : hand)
            for _ in 0..<count {
                let t = start + Double(frame) / Double(fps)
                let view = Canvas { ctx, size in
                    PetView.draw(in: &ctx, size: size, at: t, state: state, floaters: &box.floaters,
                                 petHeight: petHeight)
                }
                .frame(width: canvas.width, height: canvas.height)
                let renderer = ImageRenderer(content: view)
                renderer.scale = scale
                renderer.isOpaque = false
                if let image = renderer.cgImage {
                    write(image, to: dir.appendingPathComponent(String(format: "frame-%05d.png", frame)))
                }
                frame += 1
            }
        }
        print(String(format: "demo: %@ %d frames in %.1f s", clip.name, frame, Date().timeIntervalSince(began)))

        let (pet, feet) = PetView.layout(clip.sprite.image, in: canvas, petHeight: petHeight)
        // The picture's rectangle at rest, in pixels, rounded to whole ones.
        let rect: [String: Double] = ["x": (feet.x - pet.width / 2) * scale, "y": (feet.y - pet.height) * scale,
                                      "w": pet.width * scale, "h": pet.height * scale]
        return ["frames": frame, "segments": segments, "species": clip.sprite.species.rawValue,
                "petRect": rect.mapValues { Int($0.rounded()) }]
    }

    /// Mochi being petted, with five "+1"s at different ages, in a canvas
    /// the size of the notch window around it, so anything clipped shows.
    private static func writeXPStill(_ sprite: PetModel.Sprite, to url: URL) {
        let size = PetView.petSize(sprite.image, height: petHeight, maxWidth: NotchWindow.maxPetWidth(petHeight))
        let border = PetPlacement.border(feet: .zero, size: size)
        let window = CGSize(width: border.width + 2 * NotchWindow.sideRoom,
                            height: NotchWindow.feetInset(size) + border.maxY + NotchWindow.headroom)
        let t = 100.0
        var bursts = XPBursts()
        for age in [1.3, 1.0, 0.7, 0.4, 0.15] { bursts.add(1, at: t - age) }
        let state = PetView.State(sprite: sprite, activity: .petted, activitySince: t - 3, gloom: 0, hand: nil)
        let view = Canvas { ctx, canvasSize in
            var floaters = Floaters()
            PetView.draw(in: &ctx, size: canvasSize, at: t, state: state, floaters: &floaters, bursts: bursts,
                         petHeight: petHeight)
        }
        .frame(width: window.width, height: window.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = false
        if let image = renderer.cgImage { write(image, to: url) }
    }

    private final class FloaterBox {
        var floaters: Floaters
        init(_ floaters: Floaters) { self.floaters = floaters }
    }

    private static func emission(_ activity: Mood.Activity) -> Floaters.Kind? {
        switch activity {
        case .petted: return .heart
        case .sleepy: return .zee
        default: return nil
        }
    }

    /// A clock time to start a clip at: arbitrary, or placed so the idle
    /// animation's next hop lands `hopAt` seconds in.
    private static func startTime(hopAt: Double?) -> Double {
        let base = 10_000.0
        guard let hopAt else { return base }
        var t = base
        while PetAnimator.pose(.awake, time: t, since: t).lift < 0.01 { t += 1.0 / Double(fps) }
        return t - hopAt
    }

    // MARK: Settings

    /// The Settings window, every tab, light and dark (`settings-<tab>.png`),
    /// drawn from a throwaway library holding the dog and a copy of the
    /// user's pet, with made-up levels. The user's settings and library are
    /// only read.
    private static func renderSettings(dog: PetModel.Sprite?, mine: (pet: Pet, image: CGImage)?, into stills: URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macpets-demo-pets-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PetStore(directory: dir.appendingPathComponent("pets"))
        if let mine {
            // Pets imported before species detection don't know theirs.
            let species = mine.pet.species != .unknown ? mine.pet.species
                : PetCutout.detectAnimal(mine.image)?.species ?? .unknown
            _ = try? store.add(image: mine.image, name: mine.pet.name, isCutout: mine.pet.isCutout, species: species)
        }
        if let dog {
            _ = try? store.add(image: dog.image, name: dog.name, isCutout: dog.isCutout, species: dog.species)
        }
        let model = PetModel(store: store, hands: HandStore(directory: dir.appendingPathComponent("hands")))
        // No server: a backend that goes nowhere, and levels from a cache of
        // pets "last seen" (PetSync's `cloud.pets.<owner>` key), in a
        // throwaway defaults suite.
        let offline = UnconfiguredBackend()
        let suite = "macpets-demo-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let owner = UUID()
        var seen: [[String: Any]] = [["id": UUID().uuidString, "kind": "default", "name": DefaultPet.name,
                                      "species": "cat", "is_cutout": true, "xp": 640]]
        for (index, pet) in store.pets.enumerated() {
            seen.append(["id": pet.id.uuidString, "kind": "photo", "name": pet.name, "species": pet.species.rawValue,
                         "is_cutout": pet.isCutout, "xp": 150 + 900 * index])
        }
        defaults.set(try? JSONSerialization.data(withJSONObject: seen), forKey: "cloud.pets.\(owner.uuidString)")
        let sync = PetSync(backend: offline, store: store, defaults: defaults)
        Task { await sync.start(owner: owner) }
        let account = Account(backend: SignedInBackend(owner: owner))
        account.restore()
        for tab in SettingsView.Tab.allCases {
            // The argument domain is volatile: it outranks the saved tab and is never written.
            UserDefaults.standard.setVolatileDomain(["settingsTab": tab.rawValue], forName: UserDefaults.argumentDomain)
            renderOffscreen(SettingsView(model: model, account: account, sync: sync), size: CGSize(width: 500, height: 690),
                            to: stills.appendingPathComponent("settings-\(tab.rawValue).png"))
        }
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        // The menu bar panel, sized to fit.
        // Five minutes and a second of petting, so the AFK notice shows.
        let onScreen = UUID()
        let xp = XPReporter(backend: offline) { [onScreen] }
        let start = Date()
        for tick in 0...3010 { xp.tick(petted: true, now: start + Double(tick) / 10) }
        let panel = MenuView(model: model, store: store, sensor: model.sensor, account: account, sync: sync, xp: xp)
        renderOffscreen(panel, size: NSHostingView(rootView: panel).fittingSize,
                        to: stills.appendingPathComponent("menu-panel.png"))
    }

    /// Light and dark (`<name>-dark.png`) renders of `view` at `size`.
    private static func renderOffscreen(_ view: some View, size: CGSize, to url: URL) {
        // ImageRenderer leaves the ScrollView (an NSScrollView) empty, so the
        // window is laid out off screen and its views asked to draw instead.
        for (suffix, appearance) in [("", NSAppearance.Name.aqua), ("-dark", .darkAqua)] {
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.contentView = host
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            defer { window.orderOut(nil) }
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: rep)
            let name = url.deletingPathExtension().lastPathComponent + suffix + ".png"
            if let image = rep.cgImage { write(image, to: url.deletingLastPathComponent().appendingPathComponent(name)) }
        }
    }

    /// A server that is never reached but has a saved sign-in, so the
    /// renders show the signed-in app.
    private final class SignedInBackend: CloudBackend {
        let savedSession: CloudSession?
        var onSessionEnded: (() -> Void)?

        init(owner: UUID) {
            savedSession = CloudSession(userID: owner, email: "you@example.com")
        }

        func sendCode(to email: String) async throws { throw CloudError.offline }
        func verify(email: String, code: String) async throws -> CloudSession { throw CloudError.offline }
        func signOut() async {}
        func profile() async throws -> Profile { throw CloudError.offline }
        func claimUsername(_ name: String) async throws -> Profile { throw CloudError.offline }
        func deleteAccount() async throws { throw CloudError.offline }
        func pets() async throws -> [ServerPet] { throw CloudError.offline }
        func insertPet(_ row: PetRow) async throws { throw CloudError.offline }
        func updatePet(_ id: UUID, _ changes: PetChanges) async throws { throw CloudError.offline }
        func deletePet(_ id: UUID) async throws { throw CloudError.offline }
        func uploadPicture(_ png: Data, to path: String) async throws { throw CloudError.offline }
        func removePicture(at path: String) async throws { throw CloudError.offline }
        func reportPetting(petIDs: [UUID], seconds: Int) async throws -> [PettingResult] { throw CloudError.offline }
        func friends() async throws -> [FriendEntry] { throw CloudError.offline }
        func sendFriendRequest(to username: String) async throws -> FriendRequestOutcome { throw CloudError.offline }
        func respondToFriendRequest(from requester: UUID, accept: Bool) async throws { throw CloudError.offline }
        func removeFriend(_ other: UUID) async throws { throw CloudError.offline }
        func block(_ other: UUID) async throws { throw CloudError.offline }
        func unblock(_ other: UUID) async throws { throw CloudError.offline }
        func friendPets(_ friend: UUID) async throws -> [ServerPet] { throw CloudError.offline }
        func leaderboard(_ board: Board, scope: BoardScope, maxRows: Int) async throws -> [BoardRow] {
            throw CloudError.offline
        }
        func downloadPicture(at path: String) async throws -> Data { throw CloudError.offline }
    }

    // MARK: Files

    /// The petting hand in every clip: painted in a neutral standard tone,
    /// so nobody's own measurements end up in the video.
    static let hand: PetView.HandLook = .painted(HandPainter.stages(.standard, height: PetView.paintedHandHeight))

    static let demoSkins: [(String, HandProfile.Colour)] = [
        ("fair", .init(red: 0.95, green: 0.80, blue: 0.70)),
        ("medium", .init(red: 0.80, green: 0.60, blue: 0.47)),
        ("deep", .init(red: 0.45, green: 0.30, blue: 0.22)),
    ]

    static func write(_ image: CGImage, to url: URL) {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(dest, image, nil)
        if !CGImageDestinationFinalize(dest) { print("demo: couldn't write \(url.path)") }
    }
}
