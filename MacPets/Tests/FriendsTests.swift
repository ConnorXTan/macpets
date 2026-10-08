import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PetKit

@MainActor
final class FriendsTests: XCTestCase {
    var backend: MockBackend!
    var friends: Friends!

    let maya = UUID(), jun = UUID(), ola = UUID(), pip = UUID()

    override func setUp() async throws {
        backend = MockBackend()
        backend.people = [
            FriendEntry(userID: maya, username: "maya", status: .friend),
            FriendEntry(userID: jun, username: "jun", status: .incoming),
            FriendEntry(userID: ola, username: "ola", status: .outgoing),
            FriendEntry(userID: pip, username: "pip", status: .blocked),
        ]
        friends = Friends(backend: backend)
        friends.start()
    }

    func png() -> Data {
        let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, context.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    // MARK: Reading

    func testListsComeSorted() async {
        await friends.refresh()
        XCTAssertTrue(friends.loaded)
        XCTAssertEqual(friends.friends.map(\.username), ["maya"])
        XCTAssertEqual(friends.incoming.map(\.username), ["jun"])
        XCTAssertEqual(friends.outgoing.map(\.username), ["ola"])
        XCTAssertEqual(friends.blocked.map(\.username), ["pip"])
    }

    func testOfflineKeepsTheLastLists() async {
        await friends.refresh()
        backend.failing[.friends] = .offline
        await friends.refresh()
        XCTAssertEqual(friends.people.count, 4, "the last lists stay")
        XCTAssertNil(friends.error, "nothing to say: the lists are there")
    }

    func testOfflineFirstTimeSaysSo() async {
        backend.failing[.friends] = .offline
        await friends.refresh()
        XCTAssertFalse(friends.loaded)
        XCTAssertEqual(friends.error, CloudError.offline.message)
    }

    func testNothingIsReadSignedOut() async {
        friends.stop()
        await friends.refresh()
        await friends.loadBoard(.weeklyXP, .friends)
        XCTAssertEqual(backend.calls, [])
    }

    func testSigningOutForgetsEverything() async {
        backend.boardRows[.weeklyXP] = [.global: [BoardRow(rank: 1, username: "maya", xp: 30)]]
        await friends.refresh()
        await friends.loadBoard(.weeklyXP, .global)
        friends.stop()
        XCTAssertEqual(friends.people, [])
        XCTAssertNil(friends.rows(.weeklyXP, .global))
        XCTAssertFalse(friends.loaded)
    }

    func testBoardsAreKeptPerBoardAndScope() async {
        let weekly = [BoardRow(rank: 1, username: "maya", xp: 300), BoardRow(rank: 2, username: "me", isMe: true, xp: 12)]
        let top = [BoardRow(rank: 1, username: "maya", xp: 9000, level: 10, petName: "Biscuit")]
        backend.boardRows[.weeklyXP] = [.friends: weekly]
        backend.boardRows[.topPet] = [.global: top]
        await friends.loadBoard(.weeklyXP, .friends)
        await friends.loadBoard(.topPet, .global)
        XCTAssertEqual(friends.rows(.weeklyXP, .friends), weekly)
        XCTAssertEqual(friends.rows(.topPet, .global), top)
        XCTAssertNil(friends.rows(.weeklyXP, .global))
        XCTAssertTrue(backend.calls.contains(.leaderboard(.weeklyXP, .friends, Friends.boardRows)))
    }

    // MARK: Friends' pets

    func testFriendsPetsAndOnlyRealPictures() async {
        await friends.refresh()
        let good = ServerPet(id: UUID(), kind: .photo, name: "Biscuit", imagePath: "\(maya)/a.png", xp: 900)
        let fake = ServerPet(id: UUID(), kind: .photo, name: "Sneaky", imagePath: "\(maya)/b.png")
        let mochi = ServerPet(id: UUID(), kind: .default, name: "Mochi")
        backend.petsOf[maya] = [good, fake, mochi]
        backend.pictures[good.imagePath!] = png()
        backend.pictures[fake.imagePath!] = Data("GIF89a not a png".utf8)

        await friends.loadPets(of: maya)
        XCTAssertEqual(friends.pets[maya], [good, fake, mochi])
        XCTAssertNotNil(friends.pictures[good.imagePath!])
        XCTAssertNil(friends.pictures[fake.imagePath!], "refused: not a PNG")
        XCTAssertEqual(downloads, 2, "Mochi is drawn here, never downloaded")

        // Opening them again soon doesn't fetch the pictures again.
        await friends.loadPets(of: maya)
        XCTAssertEqual(downloads, 2)
    }

    var downloads: Int {
        backend.calls.filter { if case .download = $0 { return true } else { return false } }.count
    }

    func testNoLongerFriendsDropsTheirPets() async {
        await friends.refresh()
        backend.petsOf[maya] = [ServerPet(id: UUID(), kind: .default, name: "Mochi")]
        await friends.loadPets(of: maya)
        XCTAssertNotNil(friends.pets[maya])

        // They removed you meanwhile.
        backend.people.removeAll { $0.userID == maya }
        await friends.loadPets(of: maya)
        XCTAssertNil(friends.pets[maya])
        XCTAssertEqual(friends.friends, [], "the lists were read again")
    }

    func testFormerFriendsPicturesAreForgotten() async {
        await friends.refresh()
        let biscuit = ServerPet(id: UUID(), kind: .photo, name: "Biscuit",
                                imagePath: "\(maya.uuidString.lowercased())/a.png")
        backend.petsOf[maya] = [biscuit]
        backend.pictures[biscuit.imagePath!] = png()
        await friends.loadPets(of: maya)
        XCTAssertNotNil(friends.pictures[biscuit.imagePath!])

        backend.people.removeAll { $0.userID == maya }
        await friends.refresh()
        XCTAssertNil(friends.pictures[biscuit.imagePath!], "not ours to keep once we're not friends")
        XCTAssertNil(friends.pets[maya])
    }

    func testTheBoardShowsEachFriendsPetOnScreen() async {
        let path = "\(maya.uuidString.lowercased())/\(UUID().uuidString.lowercased()).png"
        backend.boardRows[.weeklyXP] = [.friends: [
            BoardRow(rank: 1, userID: maya, username: "maya", xp: 9, avatarKind: .photo, avatarPath: path, avatarVersion: "v1"),
            BoardRow(rank: 2, username: "me", isMe: true, xp: 1, avatarKind: .photo, avatarPath: "me/mine.png"),
            BoardRow(rank: 3, userID: jun, username: "jun", xp: 0, avatarKind: .default),
        ]]
        backend.pictures[path] = png()
        await friends.refresh()
        await friends.loadBoard(.weeklyXP, .friends)
        XCTAssertNotNil(friends.pictures[path], "a friend's photo pet arrives")
        XCTAssertEqual(downloads, 1, "your own is drawn from this Mac and Mochi is drawn: one download")
    }

    func testABoardRowReadsItsPetOnScreen() throws {
        let json = #"[{"rank":1,"user_id":"7C6D2F1E-5B4A-4C3D-9E8F-0A1B2C3D4E5F","username":"maya","is_me":false,"xp":9,"level":null,"pet_id":null,"pet_name":null,"avatar_kind":"photo","avatar_species":"dog","avatar_path":"a/b.png","avatar_version":"v1"},{"rank":2,"user_id":null,"username":"old","is_me":false,"xp":1}]"#
        let rows = try JSONDecoder().decode([BoardRow].self, from: Data(json.utf8))
        XCTAssertEqual(rows[0].avatarKind, .photo)
        XCTAssertEqual(rows[0].avatarSpecies, .dog)
        XCTAssertEqual(rows[0].avatarPet?.imageVersion, "v1")
        XCTAssertNil(rows[1].avatarKind, "a row without one still reads")
        XCTAssertNil(rows[1].avatarPet)
    }

    func testChangesReadEveryBoardAgain() async {
        backend.boardRows[.topPet] = [.global: [BoardRow(rank: 1, username: "maya", xp: 900, petName: "Biscuit")]]
        await friends.loadBoard(.topPet, .global)
        await friends.refresh()
        await friends.block(maya)
        XCTAssertEqual(backend.calls.last, .leaderboard(.topPet, .global, Friends.boardRows),
                       "a global board can name a friend's pet, so it's read again too")
    }

    func testPollingReadsTheBoardsAgainOnlyWhenFriendsChange() async {
        backend.boardRows[.weeklyXP] = [.friends: [BoardRow(rank: 1, username: "maya", xp: 900)]]
        await friends.loadBoard(.weeklyXP, .friends)
        await friends.poll()
        XCTAssertEqual(backend.calls.last, .friends, "nobody answered: the board isn't read again")

        // Ola said yes on their Mac.
        backend.people[2] = FriendEntry(userID: ola, username: "ola", status: .friend)
        await friends.poll()
        XCTAssertEqual(friends.friends.map(\.username), ["maya", "ola"])
        XCTAssertEqual(backend.calls.last, .leaderboard(.weeklyXP, .friends, Friends.boardRows),
                       "a new friend is on the board straight away")
    }

    // MARK: Changing

    func testAddingSendsTheUsernameAsStored() async {
        let added = await friends.add(username: "  @Maya_2 ")
        XCTAssertTrue(added)
        XCTAssertTrue(backend.calls.contains(.request("maya_2")))
        XCTAssertEqual(friends.notice, "Asked @maya_2. They'll show up here once they say yes.")
        XCTAssertEqual(backend.calls.last, .friends, "the lists are read again")
    }

    func testAddingSomeoneWhoAskedMakesFriends() async {
        backend.requestOutcome = .accepted
        backend.boardRows[.weeklyXP] = [.friends: []]
        await friends.loadBoard(.weeklyXP, .friends)
        await friends.add(username: "jun")
        XCTAssertEqual(friends.notice, "You and @jun are friends now!")
        XCTAssertEqual(backend.calls.suffix(2), [.friends, .leaderboard(.weeklyXP, .friends, Friends.boardRows)],
                       "the friends board is read again too")
    }

    func testANameThatCantExistIsntSent() async {
        let added = await friends.add(username: "no spaces allowed")
        XCTAssertFalse(added)
        XCTAssertEqual(friends.error, CloudError.userNotFound.message)
        XCTAssertEqual(backend.calls, [])

        await friends.add(username: "   ")
        XCTAssertNil(friends.error, "nothing typed, nothing to say")
    }

    func testRefusalsSayWhy() async {
        backend.failing[.request] = .userNotFound
        let added = await friends.add(username: "nobody")
        XCTAssertFalse(added)
        XCTAssertEqual(friends.error, CloudError.userNotFound.message)
        XCTAssertNil(friends.notice)
        XCTAssertFalse(friends.working)
    }

    func testAnsweringRequests() async {
        await friends.refresh()
        await friends.accept(jun)
        XCTAssertTrue(backend.calls.contains(.respond(jun, true)))
        XCTAssertEqual(Set(friends.friends.map(\.username)), ["maya", "jun"])
        XCTAssertEqual(friends.incoming, [])

        backend.people.append(FriendEntry(userID: ola, username: "ola", status: .incoming))
        await friends.refresh()
        await friends.decline(ola)
        XCTAssertTrue(backend.calls.contains(.respond(ola, false)))
    }

    func testReportingAUsername() async {
        await friends.report(username: "maya")
        XCTAssertEqual(backend.calls.first, .reportUsername("maya"))
        XCTAssertEqual(friends.notice, "Thanks. We'll take a look at @maya.")
        XCTAssertNil(friends.error)

        backend.failing[.reportUsername] = .tooManyReports
        await friends.report(username: "jun")
        XCTAssertNil(friends.notice)
        XCTAssertEqual(friends.error, CloudError.tooManyReports.message)
    }

    func testRemovingBlockingAndUnblocking() async {
        await friends.refresh()
        await friends.remove(ola)
        XCTAssertEqual(friends.outgoing, [], "a request taken back")

        await friends.block(maya)
        XCTAssertEqual(friends.friends, [])
        XCTAssertEqual(Set(friends.blocked.map(\.username)), ["maya", "pip"])

        await friends.unblock(pip)
        XCTAssertEqual(friends.blocked.map(\.username), ["maya"])
        XCTAssertNil(friends.error)
    }
}
