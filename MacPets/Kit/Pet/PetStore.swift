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
    /// The accounts on this Mac the pet belongs to. Empty for a pet from
    /// before accounts, which the next account to sign in takes; another
    /// account signing in on this Mac never sees it.
    public var owners: Set<UUID>

    public init(id: UUID = UUID(), name: String, created: Date = Date(), isCutout: Bool,
                species: Species = .unknown, owners: Set<UUID> = []) {
        self.id = id
        self.name = name
        self.created = created
        self.isCutout = isCutout
        self.species = species
        self.owners = owners
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        created = try c.decode(Date.self, forKey: .created)
        isCutout = try c.decode(Bool.self, forKey: .isCutout)
        // Older pet.json files have no species, and none have owners.
        species = try c.decodeIfPresent(Species.self, forKey: .species) ?? .unknown
        owners = try c.decodeIfPresent(Set<UUID>.self, forKey: .owners) ?? []
    }
}

/// The pet library: one folder per pet under `directory`, each holding
/// `pet.json` and `image.png`. The folder is the source of truth; `pets` is
/// reloaded from it, so a pet deleted in Finder just disappears.
///
/// Pets belong to accounts. With `owner` set (someone is signed in), `pets`
/// holds only that account's pets and any not yet claimed, so an account
/// made on this Mac starts with Mochi alone, not the last account's pets.
@MainActor
public final class PetStore: ObservableObject {
    public typealias Error = LibraryError

    /// The pets the signed-in account sees, oldest first.
    @Published public private(set) var pets: [Pet] = []
    /// Every pet on this Mac, whoever it belongs to.
    public private(set) var allPets: [Pet] = []

    /// The signed-in account. Nil (nobody signed in) shows every pet.
    public var owner: UUID? {
        didSet { if owner != oldValue { reload() } }
    }

    /// The pets the account's server has, and ones on their way to it
    /// (`PetSync` says which). When set, only these are shown: a pet folder
    /// added by hand is left on disk but never shown or uploaded. Nil (not
    /// synced yet) shows every pet of the account.
    public var synced: Set<UUID>? {
        didSet { if synced != oldValue { reload() } }
    }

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
        allPets = files.load()
        pets = allPets.filter { pet in
            if let synced, !synced.contains(pet.id) { return false }
            guard let owner else { return true }
            return pet.owners.isEmpty || pet.owners.contains(owner)
        }
    }

    /// Saves a new pet, the signed-in account's, and returns it.
    @discardableResult
    public func add(image: CGImage, name: String, isCutout: Bool, species: Species = .unknown) throws -> Pet {
        let pet = Pet(name: name, isCutout: isCutout, species: species, owners: owner.map { [$0] } ?? [])
        try files.add(pet, image: image)
        // Imported here, so it's on its way to the server.
        synced?.insert(pet.id)
        reload()
        return pet
    }

    /// Writes pets back from the server's copies (a new Mac, or their files
    /// deleted), over whatever is left of their folders.
    public func restore(_ restored: [(pet: Pet, image: CGImage)]) throws {
        for (pet, image) in restored {
            try files.add(pet, image: image)
        }
        reload()
    }

    /// Makes the pets `ids` (any on this Mac) belong to `account` too.
    public func claim(_ ids: some Sequence<UUID>, for account: UUID) throws {
        let ids = Set(ids)
        var changed = false
        for var pet in allPets where ids.contains(pet.id) && !pet.owners.contains(account) {
            pet.owners.insert(account)
            try files.write(pet)
            changed = true
        }
        if changed { reload() }
    }

    public func rename(_ id: UUID, to name: String) throws {
        guard let pet = pet(id) else { throw Error.notFound }
        try files.rename(pet, to: name)
        reload()
    }

    /// Deletes the pet, or, when another account on this Mac has it too,
    /// only takes it away from the signed-in one.
    public func delete(_ id: UUID) throws {
        if let owner, var pet = pet(id), pet.owners.subtracting([owner]).count > 0 {
            pet.owners.remove(owner)
            try files.write(pet)
        } else {
            try files.delete(id)
        }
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
