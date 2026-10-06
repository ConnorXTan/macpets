import CoreGraphics
import Foundation

/// One captured hand: a painted picture on disk plus a name. The picture is
/// a transparent PNG of the back of the hand, the wrist fading out at the
/// top and the fingertips on the bottom edge (see `HandPainter`).
public struct Hand: Codable, Equatable, Identifiable, LibraryItem {
    public var id: UUID
    public var name: String
    public var created: Date
    /// The `HandPainter.version` that painted the picture; nil for hands
    /// saved before it was kept (painted by version 1, or cut out of a photo).
    public var painter: Int?

    public init(id: UUID = UUID(), name: String, created: Date = Date(), painter: Int? = nil) {
        self.id = id
        self.name = name
        self.created = created
        self.painter = painter
    }
}

/// Which hand strokes the pet while it is petted. Stored in `Preferences`
/// as a string: "" for none, "emoji" for the built-in 🫳, or a hand's UUID.
public enum HandChoice: Equatable, Hashable {
    case none
    case emoji
    case captured(UUID)

    /// Anything unreadable is no hand.
    public init(rawValue: String) {
        if rawValue == "emoji" {
            self = .emoji
        } else if let id = UUID(uuidString: rawValue) {
            self = .captured(id)
        } else {
            self = .none
        }
    }

    public var rawValue: String {
        switch self {
        case .none: return ""
        case .emoji: return "emoji"
        case .captured(let id): return id.uuidString
        }
    }
}

/// The hand library, the pet library's twin: one folder per hand under
/// `directory`, each holding `hand.json`, `image.png` and, for hands
/// painted from a photo, `profile.json` (the measurements it was painted
/// from, so it can be painted again).
///
/// Loading the library repaints, in the background, any hand with a profile
/// that an older `HandPainter` drew, then loads it again. Hands without a
/// profile (cut out of a photo by older versions) are left as they are.
@MainActor
public final class HandStore: ObservableObject {
    @Published public private(set) var hands: [Hand] = []
    /// Pictures read once and kept: views ask for them on every redraw, and
    /// decoding the PNG each time cost real CPU. Emptied on every reload.
    private var images: [UUID: CGImage] = [:]
    /// Repainting stale hands, while it runs; await it to wait for them.
    public private(set) var repainting: Task<Void, Never>?

    public var directory: URL { files.directory }
    private let files: LibraryFolder
    /// Hands already sent to be repainted, so one that can't be written
    /// isn't tried on every reload.
    private var repainted: Set<UUID> = []

    /// `~/Library/Application Support/MacPets/hands`, or
    /// `$MACPETS_HANDS_DIR` for development.
    public nonisolated static var defaultDirectory: URL {
        LibraryFolder.defaultDirectory("hands", override: "MACPETS_HANDS_DIR")
    }

    public init(directory: URL = HandStore.defaultDirectory) {
        files = LibraryFolder(directory: directory, metadata: "hand.json")
        reload()
    }

    public func folder(for id: UUID) -> URL { files.folder(for: id) }

    public func imageURL(for id: UUID) -> URL { files.imageURL(for: id) }

    public func hand(_ id: UUID?) -> Hand? {
        guard let id else { return nil }
        return hands.first { $0.id == id }
    }

    /// Reads every hand folder; broken ones are skipped, not deleted.
    public func reload() {
        images = [:]
        hands = files.load()
        repaintStale()
    }

    /// Hands painted by an older painter that can be painted again.
    var stale: [(Hand, HandProfile)] {
        hands.filter { ($0.painter ?? 1) < HandPainter.version && !repainted.contains($0.id) }
            .compactMap { hand in profile(for: hand.id).map { (hand, $0) } }
    }

    /// Repaints the stale hands' pictures (at the tile's curl) off the main
    /// thread, records the painter in each `hand.json`, then reloads.
    private func repaintStale() {
        guard repainting == nil else { return }
        let stale = self.stale
        guard !stale.isEmpty else { return }
        repainted.formUnion(stale.map(\.0.id))
        let files = self.files
        repainting = Task.detached(priority: .utility) { [weak self] in
            for (hand, profile) in stale {
                let image = HandPainter.render(profile)
                Self.save(image, for: hand.id, in: files)
            }
            await self?.finishRepainting()
        }
    }

    private func finishRepainting() {
        repainting = nil
        reload()
    }

    /// The new picture, then the painter in its JSON as it is on disk now
    /// (it may have been renamed meanwhile). A hand deleted meanwhile stays
    /// deleted.
    private nonisolated static func save(_ image: CGImage, for id: UUID, in files: LibraryFolder) {
        let json = files.folder(for: id).appendingPathComponent(files.metadata)
        guard let data = try? Data(contentsOf: json), var hand = try? JSONDecoder().decode(Hand.self, from: data),
              let png = LibraryFolder.pngData(image) else { return }
        do {
            try png.write(to: files.imageURL(for: id), options: .atomic)
            hand.painter = HandPainter.version
            try files.write(hand)
        } catch {
            return
        }
    }

    public func profileURL(for id: UUID) -> URL {
        folder(for: id).appendingPathComponent("profile.json")
    }

    /// Saves a new hand, with the profile it was painted from if any (the
    /// picture then taken to be the current painter's), and returns it.
    @discardableResult
    public func add(image: CGImage, name: String, profile: HandProfile? = nil) throws -> Hand {
        let hand = Hand(name: name, painter: profile == nil ? nil : HandPainter.version)
        try files.add(hand, image: image)
        if let profile {
            do {
                try profile.write(to: profileURL(for: hand.id))
            } catch {
                try? files.delete(hand.id)
                throw error
            }
        }
        reload()
        return hand
    }

    /// What the hand was painted from, or nil (older hands, or none saved).
    public func profile(for id: UUID) -> HandProfile? {
        HandProfile.read(from: profileURL(for: id))
    }

    public func rename(_ id: UUID, to name: String) throws {
        guard let hand = hand(id) else { throw LibraryError.notFound }
        try files.rename(hand, to: name)
        reload()
    }

    public func delete(_ id: UUID) throws {
        try files.delete(id)
        reload()
    }

    public func image(for id: UUID) -> CGImage? {
        if let cached = images[id] { return cached }
        let image = files.image(for: id)
        images[id] = image
        return image
    }

    /// `choice`, or no hand if it names a hand that is no longer here.
    public func resolve(_ choice: HandChoice) -> HandChoice {
        if case .captured(let id) = choice, hand(id) == nil { return .none }
        return choice
    }

    /// A new hand's name: "My hand", then "My hand 2", "My hand 3"…,
    /// skipping any already taken.
    public func nextName() -> String {
        let taken = Set(hands.map(\.name))
        if !taken.contains("My hand") { return "My hand" }
        var n = 2
        while taken.contains("My hand \(n)") { n += 1 }
        return "My hand \(n)"
    }
}
