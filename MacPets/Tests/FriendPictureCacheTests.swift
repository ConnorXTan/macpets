import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PetKit

/// Friends' pictures kept on disk: read back only at the same version,
/// replaced by a new one, and gone once someone isn't a friend or the
/// account signs out.
@MainActor
final class FriendPictureCacheTests: XCTestCase {
    var root: URL!
    var cache: FriendPictureCache!
    let me = UUID(), maya = UUID(), jun = UUID()
    let pet = UUID()

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("FriendPictureCacheTests-\(UUID())")
        cache = FriendPictureCache(root: root)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func png(side: Int = 32) -> Data {
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 0.8, green: 0.3, blue: 0.4, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, context.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    func path(_ owner: UUID, _ pet: UUID) -> String { "\(owner.uuidString.lowercased())/\(pet.uuidString.lowercased()).png" }

    func files(_ owner: UUID) -> [String] {
        let folder = root.appendingPathComponent(me.uuidString.lowercased()).appendingPathComponent(owner.uuidString.lowercased())
        return (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }

    // MARK: The cache

    func testAPictureIsReadBackOnlyAtItsVersion() {
        let image = FriendPicture.image(from: png())!
        cache.store(image, account: me, path: path(maya, pet), version: "v1")
        XCTAssertNotNil(cache.image(account: me, path: path(maya, pet), version: "v1"))
        XCTAssertNil(cache.image(account: me, path: path(maya, pet), version: "v2"), "a changed picture isn't the kept one")
        XCTAssertNil(cache.image(account: jun, path: path(maya, pet), version: "v1"), "another account sees nothing")
    }

    func testANewVersionReplacesTheOld() {
        let image = FriendPicture.image(from: png())!
        cache.store(image, account: me, path: path(maya, pet), version: "v1")
        cache.store(image, account: me, path: path(maya, pet), version: "v2")
        XCTAssertEqual(files(maya).count, 1)
        XCTAssertNil(cache.image(account: me, path: path(maya, pet), version: "v1"))
        XCTAssertNotNil(cache.image(account: me, path: path(maya, pet), version: "v2"))
    }

    func testOnlyRealPicturePathsAreKept() {
        XCTAssertNil(cache.file(account: me, path: "../../escape.png", version: "v1"))
        XCTAssertNil(cache.file(account: me, path: "\(maya)/a.png", version: "v1"))
        XCTAssertNil(cache.file(account: me, path: "\(maya)/\(pet)/x.png", version: "v1"))
        XCTAssertNil(cache.file(account: me, path: path(maya, pet), version: ""))
        let file = cache.file(account: me, path: path(maya, pet), version: "v1")
        XCTAssertTrue(file!.path.hasPrefix(root.path))
    }

    func testFormerFriendsAndDeletedPetsAreForgotten() {
        let image = FriendPicture.image(from: png())!
        let other = UUID()
        cache.store(image, account: me, path: path(maya, pet), version: "v1")
        cache.store(image, account: me, path: path(maya, other), version: "v1")
        cache.store(image, account: me, path: path(jun, UUID()), version: "v1")

        cache.keep(paths: [path(maya, pet)], friend: maya, account: me)
        XCTAssertEqual(files(maya).count, 1, "a pet they deleted goes")

        cache.keep(friends: [maya], account: me)
        XCTAssertEqual(files(jun), [], "a former friend's pictures go")
        XCTAssertEqual(files(maya).count, 1)

        cache.remove(account: me)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(me.uuidString.lowercased()).path))
    }

    // MARK: In the Friends tab

    func friends(_ backend: MockBackend) -> Friends {
        let friends = Friends(backend: backend, cache: cache)
        friends.start(account: me)
        return friends
    }

    func server() -> (MockBackend, ServerPet) {
        let backend = MockBackend()
        backend.people = [FriendEntry(userID: maya, username: "maya", status: .friend)]
        let biscuit = ServerPet(id: pet, kind: .photo, name: "Biscuit", imagePath: path(maya, pet), imageVersion: "v1")
        backend.petsOf[maya] = [biscuit]
        backend.pictures[biscuit.imagePath!] = png()
        return (backend, biscuit)
    }

    func downloads(_ backend: MockBackend) -> Int {
        backend.calls.filter { if case .download = $0 { return true } else { return false } }.count
    }

    func testAPictureIsDownloadedOnceThenReadFromDisk() async {
        let (backend, biscuit) = server()
        let first = friends(backend)
        await first.refresh()
        await first.loadPets(of: maya)
        XCTAssertNotNil(first.pictures[biscuit.imagePath!])
        XCTAssertEqual(downloads(backend), 1)

        // The app opens again the next day: the picture comes from disk.
        let next = friends(backend)
        await next.refresh()
        await next.loadPets(of: maya)
        XCTAssertNotNil(next.pictures[biscuit.imagePath!])
        XCTAssertEqual(downloads(backend), 1, "not downloaded again")

        // Maya picks a new picture: same path, new version.
        backend.petsOf[maya] = [ServerPet(id: pet, kind: .photo, name: "Biscuit", imagePath: path(maya, pet),
                                          imageVersion: "v2")]
        await next.loadPets(of: maya)
        XCTAssertEqual(downloads(backend), 2, "a changed picture is fetched")
        await next.loadPets(of: maya)
        XCTAssertEqual(downloads(backend), 2)
    }

    func testUnfriendingDeletesTheirPicturesFromDisk() async {
        let (backend, _) = server()
        let friends = friends(backend)
        await friends.refresh()
        await friends.loadPets(of: maya)
        XCTAssertEqual(files(maya).count, 1)

        backend.people = []
        await friends.refresh()
        XCTAssertEqual(files(maya), [], "not ours to keep once we're not friends")
    }

    func testSigningOutDeletesEveryPicture() async {
        let (backend, _) = server()
        let friends = friends(backend)
        await friends.refresh()
        await friends.loadPets(of: maya)
        XCTAssertEqual(files(maya).count, 1)

        friends.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(me.uuidString.lowercased()).path))
    }

    func testARefusedPictureIsNeverKept() async {
        let (backend, biscuit) = server()
        backend.pictures[biscuit.imagePath!] = Data("GIF89a not a png".utf8)
        let friends = friends(backend)
        await friends.refresh()
        await friends.loadPets(of: maya)
        XCTAssertNil(friends.pictures[biscuit.imagePath!])
        XCTAssertEqual(files(maya), [])
        await friends.loadPets(of: maya)
        XCTAssertEqual(downloads(backend), 1, "the same refused version isn't asked for again")
    }
}
