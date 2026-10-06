import XCTest
@testable import PetKit

final class XPBurstsTests: XCTestCase {
    func testABurstPopsDriftsAndFades() {
        var bursts = XPBursts()
        bursts.add(1, at: 10)
        let born = bursts.frames(at: 10, width: 100, height: 80)
        XCTAssertEqual(born.count, 1)
        XCTAssertEqual(born[0].points, 1)
        XCTAssertEqual(born[0].scale, 0, "pops in from nothing")
        XCTAssertEqual(XPBursts.pop(0.12), 1.25, accuracy: 1e-9, "overshoots")
        XCTAssertEqual(XPBursts.pop(0.5), 1, "then settles")

        let later = bursts.frames(at: 11, width: 100, height: 80)[0]
        let near = hypot(born[0].x, born[0].y), far = hypot(later.x, later.y)
        XCTAssertGreaterThan(far, near, "drifts away from the pet")
        XCTAssertLessThan(later.opacity, 1, "fading by the end")
        XCTAssertTrue(bursts.frames(at: 10 + XPBursts.lifetime + 0.01, width: 100, height: 80).isEmpty)
    }

    func testBurstsSpreadAllAroundThePet() {
        var bursts = XPBursts()
        for i in 0..<12 { bursts.add(1, at: 10 + Double(i) * 0.05) }
        let frames = bursts.frames(at: 10.6, width: 100, height: 80)
        XCTAssertEqual(frames.count, 12)
        XCTAssertTrue(frames.contains { $0.x < -50 }, "some beside the pet's left")
        XCTAssertTrue(frames.contains { $0.x > 50 }, "some beside its right")
        XCTAssertTrue(frames.contains { $0.y > 40 }, "some over its head")
        XCTAssertGreaterThan(Set(frames.map(\.tint)).count, 3, "in several colours")
    }

    func testOldBurstsAreDropped() {
        var bursts = XPBursts()
        for i in 0..<40 { bursts.add(1, at: Double(i) * 2) }
        XCTAssertEqual(bursts.bursts.count, 1, "only the last is still alive")
        for _ in 0..<40 { bursts.add(1, at: 200) }
        XCTAssertEqual(bursts.bursts.count, XPBursts.maxBursts)
    }
}
