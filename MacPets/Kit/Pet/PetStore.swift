import CoreGraphics
import Foundation

/// What kind of animal Vision recognised in the imported photo. Vision only
/// knows cats and dogs; everything else (and pets imported before detection
/// existed) is `unknown`.
public enum Species: String, Codable, CaseIterable {
    case cat, dog, unknown
}

/// One imported pet: a cut-out image on disk plus a name.
public struct Pet: Codable, Equatable, Identifiable, LibraryItem {
    public var id: UUID
    public var name: String
    public var created: Date
    /// True when Vision found the pet and the background was removed; false
    /// when the whole photo was kept (drawn in a rounded frame instead).
    public var isCutout: Bool
    public var species: Species

    public init(id: UUID = UUID(), name: String, created: Date = Date(), isCutout: Bool,
                species: Species = .unknown) {
        self.id = id
        self.name = name
        self.created = created
        self.isCutout = isCutout
        self.species = species
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        created = try c.decode(Date.self, forKey: .created)
        isCutout = try c.decode(Bool.self, forKey: .isCutout)
        // Older pet.json files have no species.
        species = try c.decodeIfPresent(Species.self, forKey: .species) ?? .unknown
    }
}

/// The pet library: one folder per pet under `directory`, each holding
/// `pet.json` and `image.png`. The folder is the source of truth; `pets` is
/// reloaded from it, so a pet deleted in Finder just disappears.
@MainActor
public final class PetStore: ObservableObject {
    public typealias Error = LibraryError

    @Published public private(set) var pets: [Pet] = []

    public var directory: URL { files.directory }
    private let files: LibraryFolder
    /// Pictures read once and kept: views ask for them on every redraw, and
    /// decoding the PNG each time cost real CPU. Emptied on every reload.
    private var images: [UUID: CGImage] = [:]

    /// `~/Library/Application Support/MacPets/pets`, or
    /// `$MACPETS_PETS_DIR` for development.
    public nonisolated static var defaultDirectory: URL {
        LibraryFolder.defaultDirectory("pets", override: "MACPETS_PETS_DIR")
    }

    public init(directory: URL = PetStore.defaultDirectory) {
        files = LibraryFolder(directory: directory, metadata: "pet.json")
        reload()
    }

    public func folder(for id: UUID) -> URL { files.folder(for: id) }

    public func imageURL(for id: UUID) -> URL { files.imageURL(for: id) }

    public func pet(_ id: UUID?) -> Pet? {
        guard let id else { return nil }
        return pets.first { $0.id == id }
    }

    /// Reads every pet folder. Folders without a readable `pet.json` or
    /// `image.png` are skipped, not deleted.
    public func reload() {
        images = [:]
        pets = files.load()
    }

    /// Saves a new pet and returns it.
    @discardableResult
    public func add(image: CGImage, name: String, isCutout: Bool, species: Species = .unknown) throws -> Pet {
        let pet = Pet(name: name, isCutout: isCutout, species: species)
        try files.add(pet, image: image)
        reload()
        return pet
    }

    public func rename(_ id: UUID, to name: String) throws {
        guard let pet = pet(id) else { throw Error.notFound }
        try files.rename(pet, to: name)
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

    /// A new pet's name: the animal Vision recognised, until it is renamed.
    public nonisolated static func defaultName(for species: Species) -> String {
        switch species {
        case .cat: return "Cat"
        case .dog: return "Dog"
        case .unknown: return "Pet"
        }
    }
}
