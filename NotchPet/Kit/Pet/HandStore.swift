import CoreGraphics
import Foundation

/// One captured hand: a cut-out on disk plus a name. The picture is a
/// transparent PNG trimmed at the wrist, fingertips pointing down, so they
/// sit on the bottom edge around the middle.
public struct Hand: Codable, Equatable, Identifiable, LibraryItem {
    public var id: UUID
    public var name: String
    public var created: Date

    public init(id: UUID = UUID(), name: String, created: Date = Date()) {
        self.id = id
        self.name = name
        self.created = created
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
/// `directory`, each holding `hand.json` and `image.png`.
@MainActor
public final class HandStore: ObservableObject {
    @Published public private(set) var hands: [Hand] = []

    public var directory: URL { files.directory }
    private let files: LibraryFolder

    /// `~/Library/Application Support/NotchPet/hands`, or
    /// `$NOTCHPET_HANDS_DIR` for development.
    public nonisolated static var defaultDirectory: URL {
        LibraryFolder.defaultDirectory("hands", override: "NOTCHPET_HANDS_DIR")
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
        hands = files.load()
    }

    /// Saves a new hand and returns it.
    @discardableResult
    public func add(image: CGImage, name: String) throws -> Hand {
        let hand = Hand(name: name)
        try files.add(hand, image: image)
        reload()
        return hand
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

    public func image(for id: UUID) -> CGImage? { files.image(for: id) }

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
