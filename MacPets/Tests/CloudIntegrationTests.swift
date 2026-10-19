import XCTest
@testable import PetKit

/// The real `SupabaseBackend` against the local stack, end to end: a code by
/// email, a username, a pet and its picture, petting for XP, signing in again,
/// then deleting the account; and the password sign-ins the app never offers
/// staying shut. Needs `supabase start` (Docker running), so it only runs
/// with `MACPETS_INTEGRATION=1 swift test --filter CloudIntegrationTests`.
@MainActor
final class CloudIntegrationTests: XCTestCase {
    var dir: URL!
    var backend: SupabaseBackend!

    /// The local stack's secret key, the standard one every Supabase CLI
    /// prints (`supabase status`); it only opens a stack on 127.0.0.1. Used
    /// to check what's left in storage after a delete.
    static let localSecretKey = "sb_secret_N7UND0UgjKTVK-Uodkm0Hg_xSvEMPvz"

    override func setUp() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MACPETS_INTEGRATION"] == "1",
                          "set MACPETS_INTEGRATION=1 with the local stack running")
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-it-\(UUID().uuidString)")
        backend = SupabaseBackend(config: .local, storage: FileSessionStorage(directory: dir))

        // Deleting an account goes through an Edge Function. The edge runtime
        // can stop on its own while the rest of the stack runs on, and then
        // every call answers 503, so say so up front.
        var probe = URLRequest(url: CloudConfig.local.url.appendingPathComponent("functions/v1/delete-account"))
        probe.httpMethod = "POST"
        let (_, response) = try await URLSession.shared.data(for: probe)
        if (response as? HTTPURLResponse)?.statusCode == 503 {
            throw NSError(domain: "CloudIntegrationTests", code: 503, userInfo: [NSLocalizedDescriptionKey:
                "the local edge runtime isn't running: docker start supabase_edge_runtime_macpets"])
        }
    }

    override func tearDown() async throws {
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    func testSignInPetAndDelete() async throws {
        let tag = Self.tag()
        let email = "it-\(tag)@macpets.test"

        // Signing in: the code arrives in Mailpit.
        let signedInAt = Date()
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
        await assertThrows(.usernameReserved) { _ = try await self.backend.claimUsername("admin_\(tag)") }
        await assertThrows(.usernameInvalid) { _ = try await self.backend.claimUsername("no spaces") }

        // A photo pet with the local UUID: the row first, then its picture
        // (the bucket only takes a picture for a pet that's there). Inserting
        // it again (a retry) falls back to an update instead of failing.
        let petID = UUID()
        let path = PetSync.picturePath(owner: session.userID, pet: petID)
        let png = try XCTUnwrap(DefaultPet.image(size: 64).flatMap(LibraryFolder.pngData))
        let row = PetRow(id: petID, ownerID: session.userID, name: "Biscuit", species: .dog, isCutout: true, imagePath: path)
        try await backend.insertPet(row)
        try await backend.uploadPicture(png, to: path)
        var retried = row
        retried.name = "Sir Biscuit"
        try await backend.insertPet(retried)
        try await backend.uploadPicture(png, to: path)
        let synced = try await backend.pets()
        let biscuit = try XCTUnwrap(synced.first { $0.id == petID })
        XCTAssertEqual(biscuit.name, "Sir Biscuit")
        XCTAssertEqual(biscuit.kind, .photo)
        XCTAssertEqual(biscuit.imagePath, path)

        // Pictures for pets that don't exist, or under another spelling, are refused.
        let stray = PetSync.picturePath(owner: session.userID, pet: UUID())
        await assertFails { try await self.backend.uploadPicture(png, to: stray) }
        await assertFails { try await self.backend.uploadPicture(png, to: path.uppercased()) }
        let uploaded = try await pictures(of: session.userID)
        XCTAssertEqual(uploaded, [path])

        // Petting: the first report gets no more than the account's age, and
        // one straight after is refused as too soon.
        let firstResults = try await backend.reportPetting(petIDs: [mochi.id], seconds: 60)
        let first = try XCTUnwrap(firstResults.first)
        XCTAssertEqual(first.petID, mochi.id)
        XCTAssertLessThanOrEqual(first.xpGained, Int(Date().timeIntervalSince(signedInAt)) + 1,
                                 "a new account's first report is clamped to its age")
        XCTAssertEqual(first.xp, Int64(first.xpGained))
        XCTAssertEqual(first.level, 1)
        await assertThrows(.tooSoon) { _ = try await self.backend.reportPetting(petIDs: [mochi.id], seconds: 60) }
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

        // Signing in again on another Mac: a fresh code, the same account.
        let again = SupabaseBackend(config: .local, storage: FileSessionStorage(directory: dir.appendingPathComponent("c")))
        let seen = try await mailIDs(to: email)
        try await again.sendCode(to: email)
        let returning = try await again.verify(email: email, code: try await mailedCode(to: email, excluding: seen))
        XCTAssertEqual(returning.userID, session.userID)
        let profileAgain = try await again.profile()
        XCTAssertEqual(profileAgain.username, "it_\(tag)")
        let petsAgain = try await again.pets()
        XCTAssertEqual(Set(petsAgain.map(\.id)), [mochi.id, petID])

        // Deleting the account signs out; the account and every picture are
        // gone for good.
        try await backend.deleteAccount()
        XCTAssertNil(backend.savedSession)
        await assertThrows(.notSignedIn) { _ = try await self.backend.profile() }
        let left = try await pictures(of: session.userID)
        XCTAssertEqual(left, [], "no picture is left in storage")
        // The other Mac's token works until it expires, but finds nothing.
        let petsLeft = try await again.pets()
        XCTAssertEqual(petsLeft, [])
    }

    /// The app never shows a password, so none may ever sign anyone in: not
    /// one an attacker signed up with before the owner first used the app,
    /// and not one planted with a stolen token.
    func testPasswordsNeverSignIn() async throws {
        let tag = Self.tag()

        // An attacker signs up the victim's address with a password: no session.
        let victimEmail = "it-\(tag)-victim@macpets.test"
        let password = "attacker-pw-\(tag)"
        let signup = try await authRequest("signup", body: ["email": victimEmail, "password": password])
        XCTAssertNil(signup.json["access_token"], "a password sign-up gets no session")

        // The victim signs in with the code from that email (asking for a
        // fresh one inside a minute is refused).
        let victim = SupabaseBackend(config: .local, storage: FileSessionStorage(directory: dir.appendingPathComponent("v")))
        await assertThrows(.tooManyCodes) { try await victim.sendCode(to: victimEmail) }
        let victimSession = try await victim.verify(email: victimEmail, code: try await mailedCode(to: victimEmail))
        XCTAssertEqual((signup.json["id"] as? String)?.lowercased(), victimSession.userID.uuidString.lowercased(),
                       "the same account the attacker signed up")
        let victimPets = try await victim.pets()
        XCTAssertEqual(victimPets.map(\.kind), [.default], "confirming the code made the profile and Mochi")

        // The attacker's password, now on a confirmed account, gets no token.
        let grant = try await authRequest("token?grant_type=password", body: ["email": victimEmail, "password": password])
        XCTAssertEqual(grant.status, 403, "the token hook refuses password sign-ins")
        XCTAssertNil(grant.json["access_token"])

        // A stolen token can set a password, but it never signs in either.
        let plantEmail = "it-\(tag)-plant@macpets.test"
        _ = try await authRequest("otp", body: ["email": plantEmail, "create_user": true])
        let verified = try await authRequest("verify", body: ["type": "email", "email": plantEmail,
                                                               "token": try await mailedCode(to: plantEmail)])
        let token = try XCTUnwrap(verified.json["access_token"] as? String, "a code sign-in gets a session")
        _ = try await authRequest("user", method: "PUT", token: token, body: ["password": "planted-\(tag)"])
        let planted = try await authRequest("token?grant_type=password",
                                            body: ["email": plantEmail, "password": "planted-\(tag)"])
        XCTAssertEqual(planted.status, 403)
        XCTAssertNil(planted.json["access_token"])

        // Clean up through the app's own path.
        try await victim.deleteAccount()
        await assertThrows(.notSignedIn) { _ = try await victim.profile() }
        let deleted = try await functionRequest("delete-account", token: token)
        XCTAssertEqual(deleted, 200)
    }

    /// Phase 2 end to end: asking by username, answering, a friend's pets
    /// and their picture (a stranger gets neither), the boards, then
    /// removing and blocking.
    func testFriendsAndBoards() async throws {
        let tag = Self.tag()
        let ann = try await newAccount("fa\(tag)")
        let ben = try await newAccount("fb\(tag)")
        let cat = try await newAccount("fc\(tag)")
        addTeardownBlock { @MainActor in
            for account in [ann, ben, cat] { try? await account.backend.deleteAccount() }
        }

        // Ann has a photo pet with its picture, and some XP this week.
        let petID = UUID()
        let path = PetSync.picturePath(owner: ann.id, pet: petID)
        let png = try XCTUnwrap(DefaultPet.image(size: 64).flatMap(LibraryFolder.pngData))
        try await ann.backend.insertPet(PetRow(id: petID, ownerID: ann.id, name: "Biscuit", species: .dog,
                                               isCutout: true, imagePath: path))
        try await ann.backend.uploadPicture(png, to: path)
        try await Task.sleep(for: .seconds(3))
        _ = try await ann.backend.reportPetting(petIDs: [petID], seconds: 3)

        // Asking: by username, any case, with or without errors.
        await assertThrows(.userNotFound) { _ = try await ann.backend.sendFriendRequest(to: "nobody_\(tag)") }
        await assertThrows(.cantFriendYourself) { _ = try await ann.backend.sendFriendRequest(to: ann.name) }
        let asked = try await ann.backend.sendFriendRequest(to: ben.name.uppercased())
        XCTAssertEqual(asked, .pending)
        let annLists = try await ann.backend.friends()
        XCTAssertEqual(annLists.map(\.status), [.outgoing])
        XCTAssertEqual(annLists.first?.userID, ben.id)
        let benLists = try await ben.backend.friends()
        XCTAssertEqual(benLists.map(\.status), [.incoming])
        XCTAssertEqual(benLists.first?.username, ann.name)
        XCTAssertNotNil(benLists.first?.since)

        // Before saying yes, Ann's pets and picture are hers alone.
        await assertThrows(.notFriends) { _ = try await ben.backend.friendPets(ann.id) }
        await assertFails { _ = try await ben.backend.downloadPicture(at: path) }

        try await ben.backend.respondToFriendRequest(from: ann.id, accept: true)
        let friendsNow = try await ben.backend.friends()
        XCTAssertEqual(friendsNow.map(\.status), [.friend])
        await assertThrows(.alreadyFriends) { _ = try await ben.backend.sendFriendRequest(to: ann.name) }

        // A friend sees the pets, and the picture passes the PNG check.
        let pets = try await ben.backend.friendPets(ann.id)
        XCTAssertEqual(pets.first?.id, petID, "most XP first")
        XCTAssertEqual(Set(pets.map(\.kind)), [.default, .photo])
        let picture = try await ben.backend.downloadPicture(at: path)
        XCTAssertNotNil(FriendPicture.image(from: picture))
        // Each picture comes with its version, so the app can keep it on
        // disk; a new picture at the same path is a new version.
        let version = try XCTUnwrap(pets.first { $0.kind == .photo }?.imageVersion)
        XCTAssertFalse(version.isEmpty)
        XCTAssertNil(pets.first { $0.kind == .default }?.imageVersion, "Mochi is drawn, with no picture")
        let newPicture = try XCTUnwrap(DefaultPet.image(size: 80).flatMap(LibraryFolder.pngData))
        try await ann.backend.uploadPicture(newPicture, to: path)
        let changed = try await ben.backend.friendPets(ann.id).first { $0.kind == .photo }?.imageVersion
        XCTAssertNotEqual(changed, version)
        // Only a signed-in download: a signed URL would work for anyone and
        // outlive the friendship.
        await assertFails { _ = try await ben.backend.client.storage.from("pets").createSignedURL(path: path, expiresIn: 3600) }
        // A stranger still sees nothing.
        await assertThrows(.notFriends) { _ = try await cat.backend.friendPets(ann.id) }
        await assertFails { _ = try await cat.backend.downloadPicture(at: path) }

        // The boards: friends see each other's ids; strangers only names and numbers.
        let weekly = try await ben.backend.leaderboard(.weeklyXP, scope: .friends, maxRows: 50)
        XCTAssertEqual(weekly.map(\.username), [ann.name, ben.name])
        XCTAssertEqual(weekly.first?.userID, ann.id)
        XCTAssertGreaterThan(weekly.first?.xp ?? 0, 0)
        XCTAssertEqual(weekly.map(\.isMe), [false, true])
        let topPets = try await ben.backend.leaderboard(.topPet, scope: .friends, maxRows: 50)
        XCTAssertEqual(topPets.first?.petName, "Biscuit")
        let global = try await cat.backend.leaderboard(.weeklyXP, scope: .global, maxRows: 100)
        let annSeenByCat = try XCTUnwrap(global.first { $0.username == ann.name })
        XCTAssertNil(annSeenByCat.userID)
        XCTAssertNil(annSeenByCat.petName)
        let catRow = try XCTUnwrap(global.first(where: \.isMe), "your own row is always there")
        XCTAssertNil(catRow.rank, "nothing this week, so no rank")
        let globalTop = try await cat.backend.leaderboard(.topPet, scope: .global, maxRows: 100)
        XCTAssertNil(globalTop.first { $0.username == ann.name }?.petName, "strangers never see pet names")

        // Removing: the pets and picture close again.
        try await ben.backend.removeFriend(ann.id)
        await assertThrows(.notFriends) { _ = try await ben.backend.friendPets(ann.id) }
        await assertFails { _ = try await ben.backend.downloadPicture(at: path) }

        // Blocking: Cat's request looks sent, but never reaches Ann.
        try await ann.backend.block(cat.id)
        let catAsked = try await cat.backend.sendFriendRequest(to: ann.name)
        XCTAssertEqual(catAsked, .pending)
        let annAfter = try await ann.backend.friends()
        XCTAssertEqual(annAfter.map(\.status), [.blocked])
        try await ann.backend.unblock(cat.id)
        let annUnblocked = try await ann.backend.friends()
        XCTAssertEqual(annUnblocked, [], "unblocking brings nothing back")
    }

    // MARK: Helpers

    /// A random tag for test names, from letters that spell nothing on the
    /// username list and no phone number, even after `it_`, `fa`, `fb` or
    /// `fc`. Hex tags tripped the rules now and then: `fa9…` reads as fag,
    /// `a55` as ass, seven digits as a phone number.
    private static func tag() -> String {
        String((0..<10).map { _ in "hjqrvz".randomElement()! })
    }

    /// A signed-in account with a username, through the app's own path.
    private func newAccount(_ name: String) async throws -> (backend: SupabaseBackend, id: UUID, name: String) {
        let email = "it-\(name)@macpets.test"
        let backend = SupabaseBackend(config: .local, storage: FileSessionStorage(directory: dir.appendingPathComponent(name)))
        try await backend.sendCode(to: email)
        let session = try await backend.verify(email: email, code: try await mailedCode(to: email))
        _ = try await backend.claimUsername(name)
        return (backend, session.userID, name)
    }

    /// IDs of every Mailpit message to `email`.
    private func mailIDs(to email: String) async throws -> Set<String> {
        Set(try await mail(to: email).compactMap { $0["ID"] as? String })
    }

    private func mail(to email: String) async throws -> [[String: Any]] {
        let query = "to:\"\(email)\"".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "http://127.0.0.1:54324/api/v1/search?query=\(query)")!
        let (data, _) = try await URLSession.shared.data(from: url)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json?["messages"] as? [[String: Any]] ?? []
    }

    /// The 6-digit code in the newest Mailpit message to `email` that isn't
    /// one of `excluding`.
    private func mailedCode(to email: String, excluding seen: Set<String> = []) async throws -> String {
        for _ in 0..<20 {
            for message in try await mail(to: email) where !seen.contains(message["ID"] as? String ?? "") {
                if let snippet = message["Snippet"] as? String,
                   let range = snippet.range(of: #"\b\d{6}\b"#, options: .regularExpression) {
                    return String(snippet[range])
                }
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw XCTSkip("no code arrived in Mailpit for \(email)")
    }

    /// A raw call to the auth API, as any client could make it.
    private func authRequest(_ path: String, method: String = "POST", token: String? = nil,
                             body: [String: Any]) async throws -> (status: Int, json: [String: Any]) {
        var request = URLRequest(url: URL(string: CloudConfig.local.url.absoluteString + "/auth/v1/" + path)!)
        request.httpMethod = method
        request.setValue(CloudConfig.local.key, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, json)
    }

    private func functionRequest(_ name: String, token: String) async throws -> Int {
        var request = URLRequest(url: CloudConfig.local.url.appendingPathComponent("functions/v1/\(name)"))
        request.httpMethod = "POST"
        request.setValue(CloudConfig.local.key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }

    /// Every object in `pets/<owner>/`, read with the secret key, so it sees
    /// what the account itself no longer can.
    private func pictures(of owner: UUID) async throws -> [String] {
        let folder = owner.uuidString.lowercased()
        var request = URLRequest(url: CloudConfig.local.url.appendingPathComponent("storage/v1/object/list/pets"))
        request.httpMethod = "POST"
        request.setValue(Self.localSecretKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(Self.localSecretKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["prefix": "\(folder)/", "limit": 1000])
        let (data, _) = try await URLSession.shared.data(for: request)
        let objects = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        return objects.compactMap { $0["name"] as? String }.map { "\(folder)/\($0)" }.sorted()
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

    private func assertFails(line: UInt = #line, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("expected a refusal", line: line)
        } catch {}
    }
}
