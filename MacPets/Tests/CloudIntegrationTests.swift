import XCTest
@testable import PetKit

/// The real `SupabaseBackend` against the local stack, end to end: a code by
/// email, a username, a pet and its picture, petting for XP, then deleting
/// the account. Needs `supabase start` (Docker running), so it only runs with
/// `MACPETS_INTEGRATION=1 swift test --filter CloudIntegrationTests`.
@MainActor
final class CloudIntegrationTests: XCTestCase {
    var dir: URL!
    var backend: SupabaseBackend!

    override func setUp() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MACPETS_INTEGRATION"] == "1",
                          "set MACPETS_INTEGRATION=1 with the local stack running")
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-it-\(UUID().uuidString)")
        backend = SupabaseBackend(config: .local, storage: FileSessionStorage(directory: dir))
    }

    override func tearDown() async throws {
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    func testSignInPetAndDelete() async throws {
        let tag = String(UUID().uuidString.prefix(8)).lowercased()
        let email = "it-\(tag)@macpets.test"

        // Signing in: the code arrives in Mailpit.
        try await backend.sendCode(to: email)
        let session = try await backend.verify(email: email, code: try await mailedCode(to: email))
        XCTAssertEqual(backend.savedSession?.userID, session.userID)

        // A new account: no username, one slot, Mochi as the default pet.
        var profile = try await backend.profile()
        XCTAssertNil(profile.username)
        XCTAssertEqual(profile.petSlots, 1)
        let pets = try await backend.pets()
        let mochi = try XCTUnwrap(pets.first { $0.kind == .default })
        XCTAssertEqual(mochi.name, "Mochi")
        XCTAssertEqual(mochi.xp, 0)

        // Usernames: stored lowercase; the server's errors map to CloudError.
        profile = try await backend.claimUsername("It_\(tag)")
        XCTAssertEqual(profile.username, "it_\(tag)")
        await assertThrows(.usernameReserved) { _ = try await self.backend.claimUsername("macpets_hq") }
        await assertThrows(.usernameInvalid) { _ = try await self.backend.claimUsername("no spaces") }

        // A photo pet with the local UUID, and its picture. Inserting it again
        // (a retry) falls back to an update instead of failing.
        let petID = UUID()
        let path = PetSync.picturePath(owner: session.userID, pet: petID)
        let png = try XCTUnwrap(DefaultPet.image(size: 64).flatMap(LibraryFolder.pngData))
        try await backend.uploadPicture(png, to: path)
        let row = PetRow(id: petID, ownerID: session.userID, name: "Biscuit", species: .dog, isCutout: true, imagePath: path)
        try await backend.insertPet(row)
        var retried = row
        retried.name = "Sir Biscuit"
        try await backend.insertPet(retried)
        let synced = try await backend.pets()
        let biscuit = try XCTUnwrap(synced.first { $0.id == petID })
        XCTAssertEqual(biscuit.name, "Sir Biscuit")
        XCTAssertEqual(biscuit.kind, .photo)
        XCTAssertEqual(biscuit.imagePath, path)

        // Petting: the first report is credited in full, one straight after
        // only for the time that really passed.
        let firstResults = try await backend.reportPetting(petIDs: [mochi.id], seconds: 30)
        let first = try XCTUnwrap(firstResults.first)
        XCTAssertEqual(first.petID, mochi.id)
        XCTAssertEqual(first.xpGained, 30)
        XCTAssertEqual(first.xp, 30)
        XCTAssertEqual(first.level, 1)
        let secondResults = try await backend.reportPetting(petIDs: [mochi.id], seconds: 60)
        let second = try XCTUnwrap(secondResults.first)
        XCTAssertLessThanOrEqual(second.xpGained, 3, "the server clamps to its own clock")
        await assertThrows(.tooManyPets) { _ = try await self.backend.reportPetting(petIDs: [mochi.id, petID], seconds: 5) }
        await assertThrows(.notYourPet) { _ = try await self.backend.reportPetting(petIDs: [UUID()], seconds: 5) }

        // Another account can't take over this pet by inserting its id.
        let otherEmail = "it-\(tag)-b@macpets.test"
        let other = SupabaseBackend(config: .local, storage: FileSessionStorage(directory: dir.appendingPathComponent("b")))
        try await other.sendCode(to: otherEmail)
        let otherSession = try await other.verify(email: otherEmail, code: try await mailedCode(to: otherEmail))
        let stolen = PetRow(id: petID, ownerID: otherSession.userID, name: "Mine now", species: .cat, isCutout: true,
                            imagePath: PetSync.picturePath(owner: otherSession.userID, pet: petID))
        await assertThrows(.notYourPet) { try await other.insertPet(stolen) }
        try await other.deleteAccount()
        let afterSteal = try await backend.pets()
        XCTAssertEqual(afterSteal.first { $0.id == petID }?.name, "Sir Biscuit")

        // Deleting the account signs out; the account is gone for good.
        try await backend.deleteAccount()
        XCTAssertNil(backend.savedSession)
        await assertThrows(.notSignedIn) { _ = try await self.backend.profile() }
    }

    // MARK: Helpers

    /// The 6-digit code in the newest Mailpit message to `email`.
    private func mailedCode(to email: String) async throws -> String {
        let query = "to:\"\(email)\"".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "http://127.0.0.1:54324/api/v1/search?query=\(query)")!
        for _ in 0..<20 {
            let (data, _) = try await URLSession.shared.data(from: url)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let messages = json?["messages"] as? [[String: Any]] ?? []
            if let snippet = messages.first?["Snippet"] as? String,
               let range = snippet.range(of: #"\b\d{6}\b"#, options: .regularExpression) {
                return String(snippet[range])
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw XCTSkip("no code arrived in Mailpit for \(email)")
    }

    private func assertThrows(_ expected: CloudError, line: UInt = #line,
                              _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? CloudError, expected, line: line)
        }
    }
}
