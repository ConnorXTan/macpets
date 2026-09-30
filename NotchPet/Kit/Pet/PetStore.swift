import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What kind of animal Vision recognised in the imported photo. Vision only
/// knows cats and dogs; everything else (and pets imported before detection
/// existed) is `unknown`.
public enum Species: String, Codable, CaseIterable {
    case cat, dog, unknown
}

/// One imported pet: a cut-out image on disk plus a name.
public struct Pet: Codable, Equatable, Identifiable {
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
    public enum Error: Swift.Error, Equatable {
        case encode
        case notFound
    }

    @Published public private(set) var pets: [Pet] = []

    public let directory: URL

    /// `~/Library/Application Support/NotchPet/pets`, or
    /// `$NOTCHPET_PETS_DIR` for development.
    public nonisolated static var defaultDirectory: URL {
        if let dir = ProcessInfo.processInfo.environment["NOTCHPET_PETS_DIR"], !dir.isEmpty {
            return URL(fileURLWithPath: dir, isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("NotchPet/pets", isDirectory: true)
    }

    public init(directory: URL = PetStore.defaultDirectory) {
        self.directory = directory
        reload()
    }

    public func folder(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    public func imageURL(for id: UUID) -> URL {
        folder(for: id).appendingPathComponent("image.png")
    }

    public func pet(_ id: UUID?) -> Pet? {
        guard let id else { return nil }
        return pets.first { $0.id == id }
    }

    /// Reads every pet folder. Folders without a readable `pet.json` or
    /// `image.png` are skipped, not deleted.
    public func reload() {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        pets = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("pet.json")),
                  let pet = try? decoder.decode(Pet.self, from: data),
                  fm.fileExists(atPath: imageURL(for: pet.id).path)
            else { return nil }
            return pet
        }
        .sorted { $0.created < $1.created }
    }

    /// Saves a new pet and returns it.
    @discardableResult
    public func add(image: CGImage, name: String, isCutout: Bool, species: Species = .unknown) throws -> Pet {
        let pet = Pet(name: name, isCutout: isCutout, species: species)
        let folder = folder(for: pet.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let png = Self.pngData(image) else { throw Error.encode }
        try png.write(to: imageURL(for: pet.id), options: .atomic)
        try write(pet)
        reload()
        return pet
    }

    public func rename(_ id: UUID, to name: String) throws {
        guard var pet = pet(id) else { throw Error.notFound }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pet.name = trimmed.isEmpty ? pet.name : trimmed
        try write(pet)
        reload()
    }

    public func delete(_ id: UUID) throws {
        let folder = folder(for: id)
        guard FileManager.default.fileExists(atPath: folder.path) else { throw Error.notFound }
        try FileManager.default.removeItem(at: folder)
        reload()
    }

    public func image(for id: UUID) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(imageURL(for: id) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private func write(_ pet: Pet) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(pet).write(to: folder(for: pet.id).appendingPathComponent("pet.json"), options: .atomic)
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// A name from a photo's file name, unless it is a camera's
    /// (`IMG_1234`, `DSC0001`, `PXL_2026…`, `Photo 3`).
    public nonisolated static func defaultName(forFile filename: String) -> String {
        let base = (filename as NSString).deletingPathExtension
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespaces)
        let lower = base.lowercased()
        let cameraPrefixes = ["img", "dsc", "pxl", "photo", "image", "screenshot", "mvimg", "dcim"]
        let looksLikeCamera = base.isEmpty
            || cameraPrefixes.contains { lower.hasPrefix($0) }
            || base.allSatisfy { $0.isNumber || $0 == " " }
        guard !looksLikeCamera else { return "My pet" }
        return base.prefix(1).uppercased() + base.dropFirst()
    }
}
