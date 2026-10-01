import XCTest
@testable import PetKit

@MainActor
final class HandStoreTests: XCTestCase {
    var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("handstore-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testAddRenameDeleteRoundTrip() throws {
        let store = HandStore(directory: dir)
        XCTAssertTrue(store.hands.isEmpty, "a missing folder is an empty library")
        XCTAssertEqual(store.nextName(), "My hand")

        let image = try XCTUnwrap(DefaultPet.image(size: 120))
        let hand = try store.add(image: image, name: store.nextName())
        XCTAssertEqual(store.hands, [hand])
        XCTAssertNotNil(store.image(for: hand.id))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: store.folder(for: hand.id).appendingPathComponent("hand.json").path))
        XCTAssertEqual(store.nextName(), "My hand 2")

        // A second store over the same folder sees the same library.
        XCTAssertEqual(HandStore(directory: dir).hands.map(\.name), ["My hand"])

        try store.rename(hand.id, to: "  Left ")
        XCTAssertEqual(store.hand(hand.id)?.name, "Left")
        try store.rename(hand.id, to: "   ")
        XCTAssertEqual(store.hand(hand.id)?.name, "Left", "blank names are ignored")
        XCTAssertEqual(store.nextName(), "My hand")

        try store.delete(hand.id)
        XCTAssertTrue(store.hands.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: hand.id).path))
        XCTAssertThrowsError(try store.delete(hand.id))
    }

    func testKeepsTheProfileAHandWasPaintedFrom() throws {
        let store = HandStore(directory: dir)
        var profile = HandProfile.standard
        profile.side = .left
        let image = HandPainter.render(profile, height: 64)
        let painted = try store.add(image: image, name: "Painted", profile: profile)
        XCTAssertEqual(store.profile(for: painted.id), profile)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.profileURL(for: painted.id).path))
        let plain = try store.add(image: image, name: "Plain")
        XCTAssertNil(store.profile(for: plain.id))
        try store.delete(painted.id)
        XCTAssertNil(store.profile(for: painted.id))
    }

    func testChoiceRoundTripsThroughItsString() {
        let id = UUID()
        for choice in [HandChoice.none, .emoji, .captured(id)] {
            XCTAssertEqual(HandChoice(rawValue: choice.rawValue), choice)
        }
        XCTAssertEqual(HandChoice.none.rawValue, "")
        XCTAssertEqual(HandChoice.emoji.rawValue, "emoji")
        XCTAssertEqual(HandChoice(rawValue: "a hand?"), .none, "anything unreadable is no hand")
    }

    func testDefaultIsNoHand() throws {
        let name = "hand-pref-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        Preferences.register(defaults)
        XCTAssertEqual(Preferences.handKey, "hand")
        XCTAssertEqual(defaults.string(forKey: Preferences.handKey), "")
        XCTAssertEqual(HandChoice(rawValue: defaults.string(forKey: Preferences.handKey) ?? ""), .none)
    }

    func testDeletedHandFallsBackToNone() throws {
        let store = HandStore(directory: dir)
        let hand = try store.add(image: try XCTUnwrap(DefaultPet.image(size: 60)), name: "Mine")
        XCTAssertEqual(store.resolve(.captured(hand.id)), .captured(hand.id))
        XCTAssertEqual(store.resolve(.emoji), .emoji)
        XCTAssertEqual(store.resolve(.none), .none)

        // Deleted here, or in Finder behind the store's back.
        try FileManager.default.removeItem(at: store.folder(for: hand.id))
        store.reload()
        XCTAssertEqual(store.resolve(.captured(hand.id)), .none)
        XCTAssertEqual(store.resolve(.captured(UUID())), .none)
    }

    func testRepaintsHandsAnOlderPainterDrew() async throws {
        let store = HandStore(directory: dir)
        var profile = HandProfile.standard
        profile.side = .left
        let old = try XCTUnwrap(DefaultPet.image(size: 40))
        // Saved now: already the current painter's.
        let current = try store.add(image: HandPainter.render(profile, height: 64), name: "New", profile: profile)
        XCTAssertEqual(current.painter, HandPainter.version)
        // Saved by the first painter (no version kept), and a cut-out hand
        // with no profile to paint from.
        let stale = try store.add(image: old, name: "Old", profile: profile)
        let cutout = try store.add(image: old, name: "Cut out")
        XCTAssertNil(cutout.painter)
        let json = store.folder(for: stale.id).appendingPathComponent("hand.json")
        try JSONEncoder().encode(Hand(id: stale.id, name: "Renamed", created: stale.created)).write(to: json)
        await store.repainting?.value

        let reopened = HandStore(directory: dir)
        await reopened.repainting?.value
        XCTAssertNil(reopened.repainting)
        let repainted = try XCTUnwrap(reopened.hand(stale.id))
        XCTAssertEqual(repainted.painter, HandPainter.version)
        XCTAssertEqual(repainted.name, "Renamed", "a rename on disk is kept")
        let image = try XCTUnwrap(reopened.image(for: stale.id))
        let fresh = HandPainter.render(profile)
        XCTAssertEqual(image.width, fresh.width)
        XCTAssertEqual(image.height, fresh.height)
        // The others are untouched.
        XCTAssertEqual(reopened.image(for: cutout.id)?.width, old.width)
        XCTAssertNil(reopened.hand(cutout.id)?.painter)
        XCTAssertEqual(reopened.image(for: current.id)?.height, 64)
    }

    func testOlderHandJSONStillLoads() throws {
        let store = HandStore(directory: dir)
        let hand = try store.add(image: try XCTUnwrap(DefaultPet.image(size: 40)), name: "Mine")
        let json = store.folder(for: hand.id).appendingPathComponent("hand.json")
        // What version 1 wrote: no painter key.
        let data = try JSONSerialization.data(withJSONObject: [
            "id": hand.id.uuidString, "name": "Mine", "created": hand.created.timeIntervalSinceReferenceDate,
        ])
        try data.write(to: json)
        store.reload()
        XCTAssertEqual(store.hand(hand.id)?.name, "Mine")
        XCTAssertNil(store.hand(hand.id)?.painter)
    }
}
