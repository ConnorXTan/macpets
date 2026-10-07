import XCTest
@testable import PetKit

final class RoomThresholdTests: XCTestCase {
    /// The edges a run of readings produces.
    func edges(_ readings: [Double], into threshold: inout RoomThreshold) -> [SensorEngine.Event] {
        readings.compactMap { threshold.read($0) }
    }

    func edges(_ readings: [Double]) -> [SensorEngine.Event] {
        var threshold = RoomThreshold()
        return edges(readings, into: &threshold)
    }

    func room(_ lux: Double, _ count: Int = 10) -> [Double] { Array(repeating: lux, count: count) }

    func testACoverIsAShareOfTheRoom() {
        // A hand letting 95 lux through in a bright office is a pet; the same
        // 95 lux in a 300 lux room is only a shadow.
        XCTAssertEqual(edges(room(4800) + room(95, 5) + room(4800, 5)), [.cover, .uncover])
        XCTAssertEqual(edges(room(300) + room(95, 5)), [])
        XCTAssertEqual(edges(room(300) + room(59, 5)), [.cover], "under 20% of 300")
        XCTAssertEqual(edges(room(300) + room(61, 5)), [], "just over it")
    }

    func testReleaseNeedsThirtyPercent() {
        XCTAssertEqual(edges(room(300) + room(0, 5) + room(80, 5)), [.cover], "80 is under 30% of the room: still a hand")
        XCTAssertEqual(edges(room(300) + room(0, 5) + room(100, 5)), [.cover, .uncover])
    }

    func testThreeReadingsInARowMakeTheChange() {
        XCTAssertEqual(edges(room(300) + [0, 0]), [], "two aren't enough")
        XCTAssertEqual(edges(room(300) + [0, 0, 300, 0, 0]), [], "a bright reading resets the count")
    }

    func testAHandDoesntTeachTheRoomToBeDark() {
        var threshold = RoomThreshold()
        _ = edges(room(300) + room(0, 600), into: &threshold) // a minute under a hand
        XCTAssertEqual(threshold.baseline ?? 0, 300, accuracy: 1, "the room is still 300")
        XCTAssertTrue(threshold.covered)
    }

    func testTheRoomIsFollowedUpFastAndDownSlowly() {
        var threshold = RoomThreshold()
        _ = edges(room(100) + room(400, 20), into: &threshold)
        XCTAssertEqual(threshold.baseline ?? 0, 400, accuracy: 1, "a light turned on is the room within seconds")
        _ = edges(room(250, 5), into: &threshold)
        XCTAssertGreaterThan(threshold.baseline ?? 0, 350, "a dimmer room is followed slowly")
        _ = edges(room(250, 600), into: &threshold)
        XCTAssertEqual(threshold.baseline ?? 0, 250, accuracy: 1, "but followed")
    }

    func testAPitchDarkRoomCantBePetted() {
        var threshold = RoomThreshold()
        XCTAssertEqual(edges(room(0) + room(0, 20), into: &threshold), [])
        XCTAssertTrue(threshold.tooDark)
        XCTAssertEqual(edges(room(5) + room(0, 20)), [], "under 10 lux of room light")
    }

    func testDroppedReadsAreIgnored() {
        XCTAssertEqual(edges(room(300) + [0, -1, 0, -1, 0]), [.cover], "a dropped read neither counts nor resets")
    }

    // MARK: Recalibrating after a sleep

    func testWakingIntoADarkerRoomIsntAPetWithoutRecalibrating() {
        var threshold = RoomThreshold()
        _ = edges(room(500, 30), into: &threshold)
        // Lid closed by day, opened in the evening: 60 lux is under 20% of
        // the 500 the sensor remembers, so it reads as a hand.
        XCTAssertEqual(edges(room(60), into: &threshold), [.cover], "the stale room makes a pet out of nothing")
    }

    func testRecalibratingLearnsTheRoomAgain() {
        var threshold = RoomThreshold()
        _ = edges(room(500, 30), into: &threshold)
        XCTAssertNil(threshold.recalibrate(), "no hand on, nothing to release")
        XCTAssertNil(threshold.baseline)
        XCTAssertEqual(edges(room(60, 30), into: &threshold), [], "the evening room is just the room")
        XCTAssertEqual(threshold.baseline ?? 0, 60, accuracy: 0.5)
        XCTAssertEqual(edges(room(5) + room(60), into: &threshold), [.cover, .uncover],
                       "and a hand in it is a pet again")
    }

    func testRecalibratingWithAHandOnLetsGo() {
        var threshold = RoomThreshold()
        XCTAssertEqual(edges(room(300, 20) + room(10), into: &threshold), [.cover])
        XCTAssertEqual(threshold.recalibrate(), .uncover, "whoever heard the cover hears it go")
        XCTAssertFalse(threshold.covered)
    }

    func testAFirstDarkReadingAfterWakingCatchesUpFast() {
        // The sensor can read near nothing for a moment as the Mac wakes.
        var threshold = RoomThreshold()
        XCTAssertNil(threshold.recalibrate())
        XCTAssertEqual(edges([0] + room(200, 20), into: &threshold), [])
        XCTAssertGreaterThan(threshold.baseline ?? 0, 190, "back to the real room within two seconds")
    }
}
