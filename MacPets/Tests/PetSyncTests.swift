import XCTest
@testable import PetKit

@MainActor
final class PetSyncTests: XCTestCase {
    var dir: URL!
    var store: PetStore!
    var backend: MockBackend!
    var defaults: UserDefaults!
    var sync: PetSync!
    let mochi = UUID()

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("petsync-\(UUID().uuidString)")
        store = PetStore(directory: dir)
        backend = MockBackend()
        backend.serverPets = [ServerPet(id: mochi, kind: .default, name: "Mochi", species: .cat, xp: 250)]
        defaults = scratchDefaults()
        sync = PetSync(backend: backend, store: store, defaults: defaults)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func addLocalPet(_ name: String, species: Species = .cat) throws -> Pet {
        try store.add(image: XCTUnwrap(DefaultPet.image(size: 80)), name: name, isCutout: true, species: species)
    }

    /// A pet imported in the app while signed in: saved, then queued for the server.
    func importPet(_ name: String, species: Species = .cat) async throws -> Pet {
        let pet = try addLocalPet(name, species: species)
        sync.added(pet.id)
        await sync.flush()
        return pet
    }

    func png(_ size: Int = 80) throws -> Data {
        try XCTUnwrap(LibraryFolder.pngData(XCTUnwrap(DefaultPet.image(size: size))))
    }

    var owner: UUID { backend.userID }

    func path(_ pet: UUID) -> String { PetSync.picturePath(owner: owner, pet: pet) }

    // MARK: The pet on screen

    /// Calls other than telling the server which pet is on screen.
    var syncCalls: [MockBackend.Call] {
        backend.calls.filter { if case .setActivePet = $0 { return false } else { return true } }
    }

    var activeCalls: [UUID?] {
        backend.calls.compactMap { if case .setActivePet(let id) = $0 { return .some(id) } else { return nil } }
    }

    func waitFor(_ done: @escaping () -> Bool) async {
        var tries = 0
        while !done(), tries < 200 {
            tries += 1
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    func testTellsTheServerWhichPetIsOnScreen() async throws {
        sync.activeChanged(nil)
        await sync.start(owner: owner)
        await waitFor { !self.activeCalls.isEmpty }
        XCTAssertEqual(activeCalls, [nil], "Mochi (nil), once the pets are fetched")

        let biscuit = try addLocalPet("Biscuit")
        sync.added(biscuit.id)
        sync.activeChanged(biscuit.id)
        await waitFor { self.activeCalls.last == biscuit.id }
        XCTAssertEqual(activeCalls.last, biscuit.id, "a new pet, once it's on the server")

        let count = activeCalls.count
        await sync.flush()
        XCTAssertEqual(activeCalls.count, count, "said once, not on every sync")

        sync.activeChanged(nil)
        await waitFor { self.activeCalls.count > count }
        XCTAssertEqual(activeCalls.last, .some(nil), "back to Mochi")
    }

    func testSaysNothingBeforeSigningIn() async {
        sync.activeChanged(nil)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(activeCalls, [])
    }

    // MARK: Ids

    func testMochiIsTheDefaultRow() async throws {
        let biscuit = try addLocalPet("Biscuit")
        await sync.start(owner: owner)
        XCTAssertEqual(sync.defaultPetID, mochi)
        XCTAssertEqual(sync.serverID(forActivePet: nil), mochi, "no imported pet chosen means Mochi")
        XCTAssertEqual(sync.serverID(forActivePet: biscuit.id), biscuit.id, "an imported pet keeps its own id")
        XCTAssertEqual(sync.level(forActivePet: nil), Level(xp: 250))
        XCTAssertEqual(sync.level(forActivePet: nil)?.number, 2)
    }

    func testReportsOnlyPetsTheServerHas() async throws {
        XCTAssertEqual(sync.reportableIDs(forActivePet: nil), [], "not fetched yet")
        backend.failing[.upload] = .offline
        await sync.start(owner: owner)
        let biscuit = try await importPet("Biscuit")
        XCTAssertEqual(sync.reportableIDs(forActivePet: nil), [mochi])
        XCTAssertEqual(sync.reportableIDs(forActivePet: biscuit.id), [], "still uploading")
        backend.failing = [:]
        await sync.flush()
        XCTAssertEqual(sync.reportableIDs(forActivePet: biscuit.id), [biscuit.id])
    }

    func testNoDefaultUntilFetched() {
        XCTAssertNil(sync.serverID(forActivePet: nil))
        XCTAssertNil(sync.level(forActivePet: nil))
    }

    func testPicturePathIsLowercase() {
        let owner = UUID(uuidString: "C495A4E8-606D-439F-BD89-7C3ECC05DA2F")!
        let pet = UUID(uuidString: "0A1B2C3D-4E5F-4061-8293-A4B5C6D7E8F9")!
        XCTAssertEqual(PetSync.picturePath(owner: owner, pet: pet),
                       "c495a4e8-606d-439f-bd89-7c3ecc05da2f/0a1b2c3d-4e5f-4061-8293-a4b5c6d7e8f9.png")
    }

    // MARK: Accounts on one Mac

    var inserts: Int {
        backend.calls.filter { if case .insert = $0 { return true } else { return false } }.count
    }

    func testANewAccountOnThisMacGetsOnlyMochi() async throws {
        store.owner = owner
        await sync.start(owner: owner)
        let louie = try await importPet("Louie")
        XCTAssertNotNil(backend.uploads[path(louie.id)])
        XCTAssertEqual(store.pet(louie.id)?.owners, [owner])

        // Someone new signs in on this Mac: Mochi only, and nothing of Louie goes up.
        sync.stop()
        let newcomer = MockBackend()
        newcomer.serverPets = [ServerPet(id: UUID(), kind: .default, name: "Mochi", species: .cat)]
        let theirs = PetSync(backend: newcomer, store: store, defaults: defaults)
        store.owner = newcomer.userID
        await theirs.start(owner: newcomer.userID)
        XCTAssertEqual(store.pets, [])
        XCTAssertEqual(theirs.pets.map(\.name), ["Mochi"])
        XCTAssertFalse(newcomer.calls.contains { if case .insert = $0 { return true } else { return false } })
        XCTAssertEqual(store.allPets.first?.owners, [owner], "Louie is still the first account's")
    }

    func testPetsTheServerAlreadyHasAreTheAccounts() async throws {
        // Louie belongs to another account on this Mac, but this account's
        // server has him too (the same Mac signed in to both).
        let louie = try addLocalPet("Louie")
        let other = UUID()
        try store.claim([louie.id], for: other)
        backend.serverPets.append(ServerPet(id: louie.id, kind: .photo, name: "Louie", imagePath: path(louie.id),
                                            xp: 3884))
        store.owner = owner
        XCTAssertNil(store.pet(louie.id))
        await sync.start(owner: owner)
        XCTAssertEqual(store.pet(louie.id)?.owners, [other, owner])
        XCTAssertEqual(inserts, 0, "already there")
    }

    // MARK: The server's list is what you have

    func testPetsMissingHereComeBackFromTheServer() async throws {
        // Louie is on the server, but this Mac lost his folder (or never had it).
        let louie = UUID()
        backend.serverPets.append(ServerPet(id: louie, kind: .photo, name: "Louie", species: .cat, isCutout: true,
                                            imagePath: path(louie), xp: 12_366))
        backend.pictures[path(louie)] = try png(120)
        var told = 0
        sync.onPetsChanged = { told += 1 }
        store.owner = owner
        await sync.start(owner: owner)

        let back = try XCTUnwrap(store.pet(louie))
        XCTAssertEqual(back.name, "Louie")
        XCTAssertEqual(back.species, .cat)
        XCTAssertTrue(back.isCutout)
        XCTAssertEqual(back.owners, [owner])
        XCTAssertEqual(store.image(for: louie)?.width, try XCTUnwrap(DefaultPet.image(size: 120)).width,
                       "the server's picture, full size")
        XCTAssertGreaterThan(told, 0, "the pet on screen is drawn again")
        XCTAssertEqual(inserts, 0, "nothing goes back up")

        // Next time he's here: no download.
        backend.calls = []
        await sync.refresh()
        XCTAssertEqual(backend.calls, [.pets])
    }

    func testAPictureThatIsntAPNGIsntRestored() async throws {
        let odd = UUID()
        backend.serverPets.append(ServerPet(id: odd, kind: .photo, name: "Odd", imagePath: path(odd)))
        backend.pictures[path(odd)] = Data("<html>not a picture</html>".utf8)
        await sync.start(owner: owner)
        XCTAssertNil(store.pet(odd))
        XCTAssertTrue(store.allPets.isEmpty)
    }

    func testAPetFolderAddedByHandIsntUploadedOrShown() async throws {
        // A folder dropped into the library, not imported in the app: it
        // would get a picture past the import's checks.
        let dropped = try addLocalPet("Not a cat")
        store.owner = owner
        await sync.start(owner: owner)
        XCTAssertEqual(inserts, 0)
        XCTAssertTrue(backend.uploads.isEmpty)
        XCTAssertNil(store.pet(dropped.id), "not shown")
        XCTAssertNotNil(store.allPets.first { $0.id == dropped.id }, "but left on disk")
        XCTAssertEqual(sync.pets.map(\.id), [mochi])
    }

    func testImportedPetsGoUp() async throws {
        await sync.start(owner: owner)
        let biscuit = try await importPet("Biscuit")
        let rex = try await importPet("Rex", species: .dog)

        XCTAssertEqual(Set(backend.uploads.keys), [path(biscuit.id), path(rex.id)])
        XCTAssertEqual(backend.uploads[path(biscuit.id)], try Data(contentsOf: store.imageURL(for: biscuit.id)),
                       "the picture is the pet's image.png")
        let inserted = backend.calls.compactMap { if case .insert(let row) = $0 { return row } else { return nil } }
        XCTAssertEqual(inserted.count, 2)
        let rexRow = try XCTUnwrap(inserted.first { $0.id == rex.id })
        XCTAssertEqual(rexRow, PetRow(id: rex.id, ownerID: owner, name: "Rex", species: .dog, isCutout: true,
                                      imagePath: path(rex.id)))
        XCTAssertEqual(rexRow.kind, .photo)
        XCTAssertTrue(sync.pending.isEmpty)
        XCTAssertEqual(Set(sync.pets.map(\.id)), [mochi, biscuit.id, rex.id])
        XCTAssertNotNil(store.pet(rex.id), "shown")

        // Signing in again uploads nothing new.
        backend.calls = []
        await sync.refresh()
        XCTAssertEqual(backend.calls, [.pets])
    }

    func testRowsGoInBeforePictures() async throws {
        await sync.start(owner: owner)
        backend.calls = []
        let biscuit = try await importPet("Biscuit")
        XCTAssertEqual(syncCalls,
                       [.insert(PetRow(id: biscuit.id, ownerID: owner, name: "Biscuit", species: .cat,
                                       isCutout: true, imagePath: path(biscuit.id))),
                        .upload(path(biscuit.id))],
                       "the bucket only takes a picture for a pet row that's already there")
    }

    func testAFailedUploadRetriesWithTheRowAlreadyThere() async throws {
        await sync.start(owner: owner)
        backend.failing[.upload] = .offline
        let biscuit = try await importPet("Biscuit")
        XCTAssertNotNil(backend.serverPets.first { $0.id == biscuit.id }, "the row went in")
        XCTAssertEqual(sync.pending, [biscuit.id: .create], "the picture is still owed")

        backend.failing = [:]
        backend.calls = []
        await sync.flush()
        XCTAssertEqual(syncCalls,
                       [.insert(PetRow(id: biscuit.id, ownerID: owner, name: "Biscuit", species: .cat,
                                       isCutout: true, imagePath: path(biscuit.id))),
                        .upload(path(biscuit.id))],
                       "the retry inserts again (an update on the server) and uploads")
        XCTAssertEqual(Set(backend.uploads.keys), [path(biscuit.id)])
        XCTAssertTrue(sync.pending.isEmpty)
        XCTAssertEqual(backend.serverPets.filter { $0.id == biscuit.id }.count, 1)
    }

    func testImportedOfflineUploadsLater() async throws {
        backend.failing[.pets] = .offline
        backend.failing[.insert] = .offline
        await sync.start(owner: owner)
        let biscuit = try await importPet("Biscuit")
        XCTAssertTrue(backend.uploads.isEmpty)
        XCTAssertNotNil(store.pet(biscuit.id), "shown while it waits")

        backend.failing = [:]
        await sync.retry()
        XCTAssertEqual(Set(backend.uploads.keys), [path(biscuit.id)])
        XCTAssertTrue(sync.pending.isEmpty)
    }

    // MARK: Keeping in step

    func testImportRenameDeleteFollowTheLibrary() async throws {
        await sync.start(owner: owner)
        let biscuit = try addLocalPet("Biscuit")
        sync.added(biscuit.id)
        await sync.flush()
        XCTAssertNotNil(backend.serverPets.first { $0.id == biscuit.id })

        try store.rename(biscuit.id, to: "Sir Biscuit")
        sync.renamed(biscuit.id)
        await sync.flush()
        XCTAssertEqual(backend.calls.last, .update(biscuit.id, PetChanges(name: "Sir Biscuit")))
        XCTAssertEqual(backend.serverPets.first { $0.id == biscuit.id }?.name, "Sir Biscuit")

        try store.delete(biscuit.id)
        sync.deleted(biscuit.id)
        await sync.flush()
        XCTAssertNil(backend.serverPets.first { $0.id == biscuit.id })
        XCTAssertNil(backend.uploads[path(biscuit.id)])
        XCTAssertEqual(sync.pets.map(\.id), [mochi])
        XCTAssertTrue(sync.pending.isEmpty)
    }

    func testOfflineChangesWaitOnDiskAndRetry() async throws {
        await sync.start(owner: owner)
        let biscuit = try addLocalPet("Biscuit")
        backend.failing[.upload] = .offline
        sync.added(biscuit.id)
        await sync.flush()
        XCTAssertEqual(sync.pending, [biscuit.id: .create])

        // Quit and relaunch: the queue is still there.
        let relaunched = PetSync(backend: backend, store: store, defaults: defaults)
        backend.failing = [:]
        await relaunched.start(owner: owner)
        XCTAssertTrue(relaunched.pending.isEmpty)
        XCTAssertNotNil(backend.serverPets.first { $0.id == biscuit.id })
    }

    func testRenameBeforeCreateSendsTheNewName() async throws {
        await sync.start(owner: owner)
        let biscuit = try addLocalPet("Biscuit")
        backend.failing[.upload] = .offline
        sync.added(biscuit.id)
        await sync.flush()
        try store.rename(biscuit.id, to: "Pudding")
        sync.renamed(biscuit.id)
        XCTAssertEqual(sync.pending[biscuit.id], .create, "still to be created, under its new name")
        backend.failing = [:]
        await sync.flush()
        XCTAssertEqual(backend.serverPets.first { $0.id == biscuit.id }?.name, "Pudding")
    }

    func testRefusedChangesAreDroppedEventually() async throws {
        await sync.start(owner: owner)
        let biscuit = try addLocalPet("Biscuit")
        backend.failing[.insert] = .server("nope")
        sync.added(biscuit.id)
        for _ in 0..<PetSync.maxAttempts { await sync.flush() }
        XCTAssertTrue(sync.pending.isEmpty, "a change the server keeps refusing doesn't block the queue forever")
    }

    func testLongNamesAreTrimmedForTheServer() async throws {
        await sync.start(owner: owner)
        let long = try await importPet(String(repeating: "a", count: 60))
        XCTAssertEqual(backend.serverPets.first { $0.id == long.id }?.name.count, 40)
    }

    func testNamesAreCleanedTheWayTheServerWants() {
        XCTAssertEqual(PetSync.serverName("\u{202E}evil"), "evil", "bidi overrides go")
        XCTAssertEqual(PetSync.serverName("Bis\u{200B}cuit\u{2066}"), "Biscuit", "zero-width and isolates go")
        XCTAssertEqual(PetSync.serverName("Two\nlines\t"), "Twolines", "control characters go")
        XCTAssertEqual(PetSync.serverName("  Louie  "), "Louie", "no spaces at the ends")
        XCTAssertEqual(PetSync.serverName("Luna \u{1F408}\u{200D}\u{2B1B}"), "Luna \u{1F408}\u{200D}\u{2B1B}",
                       "emoji joined with ZWJ stay")
        XCTAssertEqual(PetSync.serverName("\u{200B} \u{FEFF}"), "Pet", "a name with nothing left gets a stand-in")
        XCTAssertEqual(PetSync.serverName(String(repeating: "a", count: 39) + " b"), String(repeating: "a", count: 39),
                       "cut to 40, then trimmed again")
    }

    func testReportedXPUpdatesLevels() async throws {
        await sync.start(owner: owner)
        sync.apply([PettingResult(petID: mochi, xpGained: 60, xp: 8100, level: 10)])
        XCTAssertEqual(sync.level(forActivePet: nil)?.number, 10)
    }

    func testSignOutForgetsThePets() async throws {
        await sync.start(owner: owner)
        sync.stop()
        XCTAssertTrue(sync.pets.isEmpty)
        XCTAssertNil(sync.serverID(forActivePet: nil))
        let biscuit = try addLocalPet("Biscuit")
        sync.added(biscuit.id)
        await sync.flush()
        XCTAssertTrue(backend.uploads.isEmpty, "nothing is sent while signed out")
    }

    func testInsertLeavesOwnerAndKindToTheServer() throws {
        let id = UUID(), owner = UUID()
        let row = PetRow(id: id, ownerID: owner, name: "Rex", species: .dog, isCutout: true,
                         imagePath: PetSync.picturePath(owner: owner, pet: id))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(row)) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["id", "name", "species", "is_cutout", "image_path"],
                       "the server refuses inserts naming owner_id or kind")
    }
}
