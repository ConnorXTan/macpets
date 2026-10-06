import XCTest
@testable import PetKit

final class FlatThresholdTests: XCTestCase {
    /// The edges a run of readings produces.
    func edges(_ readings: [Double]) -> [SensorEngine.Event] {
        var flat = FlatThreshold()
        return readings.compactMap { flat.read($0) }
    }

    func testAFirmCoverPetsInAnyRoom() {
        for room in [175.0, 310, 5000, 20000] {
            XCTAssertEqual(edges([room, room, 0, 0, 0, 0, room, room, room]), [.cover, .uncover], "a \(Int(room)) lux room")
        }
    }

    func testTheLineIsFlat() {
        XCTAssertEqual(edges([49, 49, 49]), [.cover], "under 50 lux is a hand")
        XCTAssertEqual(edges([51, 51, 51, 51]), [], "over it is not, however dark the room was before")
        XCTAssertEqual(edges([300, 300, 90, 90, 90, 90]), [], "a shadow that dims a bright room isn't a pet")
    }

    func testThreeReadingsInARowMakeTheChange() {
        XCTAssertEqual(edges([0, 0]), [], "two aren't enough")
        XCTAssertEqual(edges([0, 0, 300, 0, 0]), [], "a bright reading resets the count")
        XCTAssertEqual(edges([0, 0, 0, 80, 80, 0, 80, 80, 80]), [.cover, .uncover])
    }

    func testTheGapStopsFlicker() {
        // Light hovering between the lines after a cover stays covered.
        XCTAssertEqual(edges([0, 0, 0, 53, 51, 56, 58, 52, 55]), [.cover])
    }

    func testDroppedReadsAreIgnored() {
        XCTAssertEqual(edges([0, -1, 0, -1, 0]), [.cover], "a dropped read neither counts nor resets")
    }

    func testADarkRoomIsPettedTheWholeTime() {
        XCTAssertEqual(edges([5, 5, 5, 5, 5, 5]), [.cover])
    }
}
