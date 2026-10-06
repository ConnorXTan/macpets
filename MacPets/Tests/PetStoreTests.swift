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

    func testPetsBelongToAccounts() throws {
        let store = PetStore(directory: dir)
        let image = try XCTUnwrap(DefaultPet.image(size: 80))
        let louie = try store.add(image: image, name: "Louie", isCutout: true)
        XCTAssertEqual(louie.owners, [], "from before accounts")
        let connor = UUID(), newcomer = UUID()

        store.owner = connor
        XCTAssertEqual(store.pets.map(\.name), ["Louie"], "unclaimed pets show for anyone")
        try store.claim([louie.id], for: connor)
        let biscuit = try store.add(image: image, name: "Biscuit", isCutout: true)
        XCTAssertEqual(biscuit.owners, [connor], "a new pet is the signed-in account's")

        store.owner = newcomer
        XCTAssertEqual(store.pets, [], "an account new to this Mac starts with none of them")
        XCTAssertNil(store.pet(louie.id))
        _ = try store.add(image: image, name: "Rex", isCutout: true)
        XCTAssertEqual(store.pets.map(\.name), ["Rex"])

        store.owner = connor
        XCTAssertEqual(store.pets.map(\.name), ["Louie", "Biscuit"])
        XCTAssertEqual(PetStore(directory: dir).allPets.count, 3)
        XCTAssertEqual(PetStore(directory: dir).allPets.first { $0.id == louie.id }?.owners, [connor],
                       "owners are saved in pet.json")

        store.owner = nil
        XCTAssertEqual(store.pets.count, 3, "nobody signed in: every pet")
    }

    func testDeletingASharedPetOnlyLetsGoOfIt() throws {
        let store = PetStore(directory: dir)
        let a = UUID(), b = UUID()
        store.owner = a
        let louie = try store.add(image: XCTUnwrap(DefaultPet.image(size: 80)), name: "Louie", isCutout: true)
        try store.claim([louie.id], for: b)

        try store.delete(louie.id)
        XCTAssertNil(store.pet(louie.id), "gone for the account that deleted it")
        store.owner = b
        XCTAssertEqual(store.pet(louie.id)?.owners, [b], "still the other account's")
        try store.delete(louie.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: louie.id).path),
                       "deleted for good once nobody has it")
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
        XCTAssertEqual(PetStore.defaultName(for: .cat), "Cat")
        XCTAssertEqual(PetStore.defaultName(for: .dog), "Dog")
        XCTAssertEqual(PetStore.defaultName(for: .unknown), "Pet")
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

    func testSpeciesIsSavedAndOldPetsAreUnknown() throws {
        let store = PetStore(directory: dir)
        let image = try XCTUnwrap(DefaultPet.image(size: 120))
        let pet = try store.add(image: image, name: "Rex", isCutout: true, species: .dog)
        XCTAssertEqual(PetStore(directory: dir).pet(pet.id)?.species, .dog)

        // A pet.json written before species existed still loads.
        let old = """
        {"created": 0, "id": "\(UUID().uuidString)", "isCutout": false, "name": "Tabby"}
        """
        let decoded = try JSONDecoder().decode(Pet.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.species, .unknown)
    }

    func testInstancesInsideTheAnimalsBoxAreKept() {
        // 10x10 mask, top row first. Instance 1 (the dog) fills the bottom-left
        // 4x4; instance 2 (the person holding it) fills the right half.
        let w = 10, h = 10
        var labels = [UInt8](repeating: 0, count: w * h)
        for y in 6..<10 { for x in 0..<4 { labels[y * w + x] = 1 } }
        for y in 0..<10 { for x in 5..<10 { labels[y * w + x] = 2 } }
        // Vision's box for the dog: bottom-left origin, a little generous.
        let box = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        XCTAssertEqual(PetCutout.instances(labels: labels, width: w, height: h, inside: box), [1])

        // A box over everything keeps both.
        let all = CGRect(x: 0, y: 0, width: 1, height: 1)
        XCTAssertEqual(PetCutout.instances(labels: labels, width: w, height: h, inside: all), [1, 2])

        // A box over just the top of a tall dog still keeps the dog.
        var tall = [UInt8](repeating: 0, count: w * h)
        for y in 0..<10 { for x in 0..<3 { tall[y * w + x] = 1 } }
        let head = CGRect(x: 0, y: 0.8, width: 0.4, height: 0.2)
        XCTAssertEqual(PetCutout.instances(labels: tall, width: w, height: h, inside: head), [1])

        // A box over nothing keeps none (make falls back to every instance).
        let empty = CGRect(x: 0.4, y: 0.9, width: 0.05, height: 0.05)
        XCTAssertTrue(PetCutout.instances(labels: labels, width: w, height: h, inside: empty).isEmpty)
    }

    func testTopEdgeFollowsThePetsOutline() throws {
        // A transparent 100x100 image with an opaque block in the right half,
        // from 40% of the way down to the bottom.
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 50, y: 0, width: 50, height: 60))
        let edge = PetCutout.topEdge(try XCTUnwrap(ctx.makeImage()), columns: 10)
        XCTAssertEqual(edge.count, 10)
        XCTAssertEqual(edge[0], 1, "empty strips read as the bottom")
        XCTAssertEqual(edge[9], 0.4, accuracy: 0.03)
        XCTAssertEqual(PetCutout.top(of: edge, from: 0.6, to: 0.9), 0.4, accuracy: 0.03)
        XCTAssertEqual(PetCutout.top(of: edge, from: -1, to: 2), 0.7, accuracy: 0.03, "clamped to the picture")
    }

    func testAPhotoWithNoCatOrDogIsRefused() throws {
        // A flat photo with nothing in it.
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 1200, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        let photo = try XCTUnwrap(ctx.makeImage())
        XCTAssertThrowsError(try PetCutout.make(from: photo)) { error in
            XCTAssertEqual(error as? PetCutout.Failure, .notACatOrDog)
        }
        // Mochi, drawn in code, is a cartoon, not a photo of a cat.
        let mochi = try XCTUnwrap(DefaultPet.image(size: 800))
        XCTAssertThrowsError(try PetCutout.make(from: mochi))
    }

    func testADogPhotoBecomesADog() throws {
        // The dog photo the demo video uses.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../demo/assets/dog.jpg").standardized
        let photo = try XCTUnwrap(PetCutout.load(url), "demo/assets/dog.jpg")
        let result = try PetCutout.make(from: photo)
        XCTAssertEqual(result.species, .dog)
        XCTAssertTrue(result.isCutout)
        XCTAssertLessThanOrEqual(max(result.image.width, result.image.height), PetCutout.maxSide)
    }
}
