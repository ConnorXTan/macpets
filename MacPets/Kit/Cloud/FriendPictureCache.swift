import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Friends' pet pictures kept on disk, so seeing the same friends every day
/// doesn't download the same pictures every day.
///
/// Pictures are filed by the signed-in account, then the friend, then the
/// pet and the version the server gave for its picture (`image_version`), so
/// a changed picture is fetched again and the old one deleted. Only pictures
/// that passed `FriendPicture` are kept, as its small PNG, and they're read
/// back through it too. `Friends` deletes a friend's folder once they're no
/// longer a friend, and the account's folder on signing out.
///
/// Every method touches the disk: call them off the main thread.
public final class FriendPictureCache: @unchecked Sendable {
    let root: URL
    private let files = FileManager.default

    public init(root: URL) {
        self.root = root
    }

    /// `~/Library/Caches/<bundle id>/FriendPictures`.
    public static var standard: FriendPictureCache {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let app = Bundle.main.bundleIdentifier ?? "MacPets"
        return FriendPictureCache(root: caches.appendingPathComponent(app).appendingPathComponent("FriendPictures"))
    }

    /// The kept picture, if it's this version.
    public func image(account: UUID, path: String, version: String) -> CGImage? {
        guard let file = file(account: account, path: path, version: version),
              let data = try? Data(contentsOf: file) else { return nil }
        return FriendPicture.image(from: data)
    }

    /// Keeps `image` as this version of the picture, in place of any other.
    public func store(_ image: CGImage, account: UUID, path: String, version: String) {
        guard let file = file(account: account, path: path, version: version),
              let png = Self.png(image) else { return }
        let folder = file.deletingLastPathComponent()
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        removeVersions(in: folder, of: file.lastPathComponent.prefix(36), except: file.lastPathComponent)
        try? png.write(to: file, options: .atomic)
    }

    /// Deletes the folders of anyone who isn't one of `friends`.
    public func keep(friends: Set<UUID>, account: UUID) {
        let folder = accountFolder(account)
        let keep = Set(friends.map { $0.uuidString.lowercased() })
        for name in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where !keep.contains(name) {
            try? files.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// Deletes a friend's pictures of pets they no longer have (`paths` are
    /// the pets' `image_path`s).
    public func keep(paths: [String], friend: UUID, account: UUID) {
        let folder = accountFolder(account).appendingPathComponent(friend.uuidString.lowercased())
        let pets = Set(paths.compactMap { Self.parse($0) }.filter { $0.owner == friend }.map { Self.name($0.pet) })
        for name in (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
            where !pets.contains(String(name.prefix(36))) {
            try? files.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// Deletes everything kept for `account`.
    public func remove(account: UUID) {
        try? files.removeItem(at: accountFolder(account))
    }

    // MARK: Where

    private func accountFolder(_ account: UUID) -> URL {
        root.appendingPathComponent(account.uuidString.lowercased())
    }

    /// `<account>/<friend>/<pet>-<version hash>.png`, or nil for a path that
    /// isn't `<uuid>/<uuid>.png` (only ever names under `root`).
    func file(account: UUID, path: String, version: String) -> URL? {
        guard let (owner, pet) = Self.parse(path), !version.isEmpty else { return nil }
        let hash = SHA256.hash(data: Data(version.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return accountFolder(account)
            .appendingPathComponent(owner.uuidString.lowercased())
            .appendingPathComponent("\(Self.name(pet))-\(hash).png")
    }

    static func parse(_ path: String) -> (owner: UUID, pet: UUID)? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1].lowercased().hasSuffix(".png"),
              let owner = UUID(uuidString: String(parts[0])),
              let pet = UUID(uuidString: String(parts[1].dropLast(4))) else { return nil }
        return (owner, pet)
    }

    private static func name(_ pet: UUID) -> String { pet.uuidString.lowercased() }

    private func removeVersions(in folder: URL, of pet: Substring, except keep: String) {
        for name in (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
            where name.hasPrefix(pet) && name != keep {
            try? files.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}
