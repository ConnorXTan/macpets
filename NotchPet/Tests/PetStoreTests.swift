import XCTest
@testable import PetKit

@MainActor
final class PetStoreTests: XCTestCase {
    var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("petstore-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testAddRenameDeleteRoundTrip() throws {
        let store = PetStore(directory: dir)
        XCTAssertTrue(store.pets.isEmpty, "a missing folder is an empty library")

        let image = try XCTUnwrap(DefaultPet.image(size: 120))
        let pet = try store.add(image: image, name: "Biscuit", isCutout: true)
        XCTAssertEqual(store.pets, [pet])
        XCTAssertNotNil(store.image(for: pet.id))

        // A second store over the same folder sees the same library.
        let other = PetStore(directory: dir)
        XCTAssertEqual(other.pets.map(\.name), ["Biscuit"])
        XCTAssertEqual(other.pets.first?.isCutout, true)

        try store.rename(pet.id, to: "  Sir Biscuit ")
        XCTAssertEqual(store.pet(pet.id)?.name, "Sir Biscuit")
        try store.rename(pet.id, to: "   ")
        XCTAssertEqual(store.pet(pet.id)?.name, "Sir Biscuit", "blank names are ignored")

        try store.delete(pet.id)
        XCTAssertTrue(store.pets.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: pet.id).path))
        XCTAssertThrowsError(try store.delete(pet.id))
    }

    func testPetsAreOrderedByCreationAndBrokenFoldersSkipped() throws {
        let store = PetStore(directory: dir)
        let image = try XCTUnwrap(DefaultPet.image(size: 60))
        let a = try store.add(image: image, name: "A", isCutout: false)
        let b = try store.add(image: image, name: "B", isCutout: false)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("junk"), withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: store.imageURL(for: a.id))
        store.reload()
        XCTAssertEqual(store.pets.map(\.id), [b.id])
    }

    func testDefaultNames() {
        XCTAssertEqual(PetStore.defaultName(forFile: "IMG_4821.HEIC"), "My pet")
        XCTAssertEqual(PetStore.defaultName(forFile: "PXL_20260101_1200.jpg"), "My pet")
        XCTAssertEqual(PetStore.defaultName(forFile: "12345.png"), "My pet")
        XCTAssertEqual(PetStore.defaultName(forFile: "biscuit.jpg"), "Biscuit")
        XCTAssertEqual(PetStore.defaultName(forFile: "luna_on_couch.png"), "Luna on couch")
    }

    // MARK: Cutout helpers

    func testDefaultPetIsCroppedToItsShape() throws {
        let image = try XCTUnwrap(DefaultPet.image(size: 200))
        XCTAssertLessThan(image.width, 200)
        XCTAssertLessThanOrEqual(image.height, 200)
        let bounds = try XCTUnwrap(PetCutout.opaqueBounds(image))
        XCTAssertEqual(bounds.width, CGFloat(image.width), accuracy: 1)
        XCTAssertEqual(bounds.height, CGFloat(image.height), accuracy: 1)
    }

    func testOpaqueBoundsFindsAnInsetSquare() throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 50, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 10, y: 5, width: 20, height: 10)) // y up: rows 25..34 from the top
        let image = try XCTUnwrap(ctx.makeImage())
        XCTAssertEqual(PetCutout.opaqueBounds(image), CGRect(x: 10, y: 25, width: 20, height: 10))
        let empty = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        XCTAssertNil(PetCutout.opaqueBounds(empty))
    }

    func testScaledCapsTheLongestSide() throws {
        let image = try XCTUnwrap(DefaultPet.image(size: 900))
        let small = PetCutout.scaled(image, maxSide: 100)
        XCTAssertEqual(max(small.width, small.height), 100, accuracy: 1)
        XCTAssertTrue(PetCutout.scaled(small, maxSide: 500) === small)
    }

    func testMakeAlwaysReturnsAnImage() throws {
        // A flat photo with nothing in it: Vision may or may not lift
        // anything, but an image always comes back and fits the cap.
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 1200, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        let photo = try XCTUnwrap(ctx.makeImage())
        let result = PetCutout.make(from: photo)
        XCTAssertLessThanOrEqual(max(result.image.width, result.image.height), PetCutout.maxSide)
    }

    func testSensitivityMovesTheThreshold() {
        XCTAssertLessThan(Sensitivity.low.threshold, Sensitivity.normal.threshold)
        XCTAssertGreaterThan(Sensitivity.high.threshold, Sensitivity.normal.threshold)
        for level in Sensitivity.allCases {
            let c = level.config
            // One line: the engine's two edges a hair either side of it.
            XCTAssertLessThan(c.coverRatio, level.threshold)
            XCTAssertGreaterThan(c.uncoverRatio, level.threshold)
            XCTAssertEqual(c.uncoverRatio - c.coverRatio, 2 * Sensitivity.margin, accuracy: 1e-9)
        }
    }
}
