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
}
