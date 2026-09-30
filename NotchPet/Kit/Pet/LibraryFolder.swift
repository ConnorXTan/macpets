import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Something kept in a `LibraryFolder`: a picture on disk plus its JSON.
protocol LibraryItem: Codable, Identifiable where ID == UUID {
    var name: String { get set }
    var created: Date { get }
}

/// What the pet and hand libraries share: one folder per item under
/// `directory`, each holding `<metadata>` (the item's JSON) and `image.png`.
/// The folder is the source of truth; an item without both files is skipped.
struct LibraryFolder {
    let directory: URL
    /// The JSON file's name inside each item's folder, e.g. "pet.json".
    let metadata: String

    func folder(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func imageURL(for id: UUID) -> URL {
        folder(for: id).appendingPathComponent("image.png")
    }

    /// Every readable item, oldest first. Broken folders are skipped, not deleted.
    func load<Item: LibraryItem>() -> [Item] {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(metadata)),
                  let item = try? decoder.decode(Item.self, from: data),
                  fm.fileExists(atPath: imageURL(for: item.id).path)
            else { return nil }
            return item
        }
        .sorted { $0.created < $1.created }
    }

    /// Writes a new item's folder: its picture, then its JSON.
    func add<Item: LibraryItem>(_ item: Item, image: CGImage) throws {
        try FileManager.default.createDirectory(at: folder(for: item.id), withIntermediateDirectories: true)
        guard let png = Self.pngData(image) else { throw LibraryError.encode }
        try png.write(to: imageURL(for: item.id), options: .atomic)
        try write(item)
    }

    /// `item` renamed to `name`, trimmed; a blank name keeps the old one.
    func rename<Item: LibraryItem>(_ item: Item, to name: String) throws {
        var item = item
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        item.name = trimmed.isEmpty ? item.name : trimmed
        try write(item)
    }

    func delete(_ id: UUID) throws {
        let folder = folder(for: id)
        guard FileManager.default.fileExists(atPath: folder.path) else { throw LibraryError.notFound }
        try FileManager.default.removeItem(at: folder)
    }

    func image(for id: UUID) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(imageURL(for: id) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    func write<Item: LibraryItem>(_ item: Item) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(item).write(to: folder(for: item.id).appendingPathComponent(metadata), options: .atomic)
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// `~/Library/Application Support/NotchPet/<name>`, or `$<variable>` for development.
    static func defaultDirectory(_ name: String, override variable: String) -> URL {
        if let dir = ProcessInfo.processInfo.environment[variable], !dir.isEmpty {
            return URL(fileURLWithPath: dir, isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("NotchPet/\(name)", isDirectory: true)
    }
}

/// Why a library couldn't save or find something.
public enum LibraryError: Swift.Error, Equatable {
    case encode
    case notFound
}
