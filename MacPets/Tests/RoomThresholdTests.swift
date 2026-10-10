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

    // MARK: Too dark to feel a hand

    let tenSeconds = RoomThreshold.settle

    func testADarkRoomIsPettedAFKRatherThanSwitchingOff() {
        var threshold = RoomThreshold()
        XCTAssertEqual(edges(room(0, tenSeconds), into: &threshold), [], "ten seconds of dark first")
        XCTAssertEqual(edges(room(0, 1), into: &threshold), [.cover], "then the dark is the hand")
        XCTAssertTrue(threshold.inTheDark)
        XCTAssertEqual(edges(room(0, fiveMinutes * 2), into: &threshold), [], "and stays on, AFK")
        XCTAssertEqual(edges(room(5) + room(5, tenSeconds)), [.cover], "under 10 lux of room light")
    }

    func testADarkRoomLetsGoWhenTheLightIsBack() {
        var threshold = RoomThreshold()
        _ = edges(room(4, tenSeconds + 1) + room(4, 600), into: &threshold)
        XCTAssertEqual(edges(room(14, 50), into: &threshold), [], "a bit brighter isn't light enough")
        XCTAssertEqual(edges(room(200, 3), into: &threshold), [.uncover], "a light on is")
        XCTAssertFalse(threshold.inTheDark)
        XCTAssertEqual(edges(room(200, 20) + room(10, 3), into: &threshold), [.cover], "and a hand is a hand again")
        XCTAssertFalse(threshold.inTheDark)
    }

    func testAMomentOfDarkIsntAPet() {
        XCTAssertEqual(edges(room(3, 50) + room(300)), [], "the sensor waking to nothing")
    }

    func testDroppedReadsAreIgnored() {
        XCTAssertEqual(edges(room(300) + [0, -1, 0, -1, 0]), [.cover], "a dropped read neither counts nor resets")
    }

    // MARK: AFK or a darker room

    let fiveMinutes = RoomThreshold.afkAfter
    /// Dim readings until a pet that isn't a hand lets go: three to cover,
    /// five minutes, then ten seconds of the room as it is now.
    let letGoAt = RoomThreshold.debounce + RoomThreshold.afkAfter + RoomThreshold.settle - 1

    func testARoomGrownDarkerUnderAPetLetsGoAfterFiveMinutes() {
        var threshold = RoomThreshold()
        // Something that wasn't a hand (a lean at dusk) took 300 lux to 50, and the room stayed there.
        XCTAssertEqual(edges(room(300) + room(50, letGoAt - 1), into: &threshold), [.cover], "five minutes isn't up")
        XCTAssertEqual(edges(room(50, 1), into: &threshold), [.uncover], "17% of the room is the room, darker")
        XCTAssertEqual(threshold.baseline ?? 0, 50, accuracy: 0.5, "and learned as it is now")
        XCTAssertEqual(edges(room(50, 100) + room(2, 5), into: &threshold), [.cover], "where a hand is a pet again")
    }

    func testAHandLeftOnIsAFKAndStaysPetted() {
        var threshold = RoomThreshold()
        XCTAssertEqual(edges(room(85) + room(3, fiveMinutes * 2), into: &threshold), [.cover], "3% of the room is a hand")
        XCTAssertTrue(threshold.covered)
        XCTAssertEqual(edges(room(4800) + room(95, fiveMinutes * 2)), [.cover], "2% in a bright office too")
        XCTAssertEqual(edges(room(300) + room(0, fiveMinutes * 2)), [.cover], "tape, or the light going off")
    }

    func testAnAFKHandShiftingDoesntLetGo() {
        let shift = RoomThreshold.settle - 1
        XCTAssertEqual(edges(room(300) + room(6, fiveMinutes) + room(60, shift) + room(6, 50)), [.cover])
    }

    func testDuskUnderAStuckPetLetsGoThenTheDarkPets() {
        // A pet stuck at 25% of a 200 lux room while dusk takes the room down to 2 lux over 20 minutes.
        let dusk = (0..<12000).map { 50 * pow(0.04, Double($0) / 12000) }
        var threshold = RoomThreshold()
        XCTAssertEqual(edges(room(200) + room(30, 5) + dusk, into: &threshold), [.cover, .uncover, .cover])
        XCTAssertTrue(threshold.inTheDark, "the room it ended in is too dark to feel a hand in: petted, AFK")
    }

    func testAnAFKPetThatLearnsADarkRoomStaysPetted() {
        // Five minutes on, a cover letting 4 of a 30 lux room through: the
        // room is learned again at 4 lux, too dark to feel a hand, so the pet
        // stays on, AFK, instead of switching off.
        var threshold = RoomThreshold()
        XCTAssertEqual(edges(room(30) + room(4, letGoAt + fiveMinutes), into: &threshold), [.cover])
        XCTAssertTrue(threshold.inTheDark)
        XCTAssertEqual(edges(room(30, 3), into: &threshold), [.uncover], "the hand lifting in the 30 lux room lets go")
    }

    func testTheDimmerRoomStillNeedsFiveMinutes() {
        XCTAssertEqual(edges(room(300) + room(50, letGoAt - 1)), [.cover])
        XCTAssertEqual(edges(room(300) + room(50, letGoAt)), [.cover, .uncover])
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
