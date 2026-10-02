import XCTest
@testable import PetKit

final class AutoCalibrationTests: XCTestCase {
    let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    /// Feeds `reading` every 0.1 s from `from` to `to` seconds; returns the
    /// times (seconds) and reasons it asked to recalibrate.
    func run(_ auto: inout AutoCalibration, _ reading: AutoCalibration.Reading,
             from: Double, to: Double) -> [(Double, AutoCalibration.Reason)] {
        var out: [(Double, AutoCalibration.Reason)] = []
        var s = from
        while s < to {
            if let r = auto.check(reading, now: t0 + s) { out.append((s, r)) }
            s += 0.1
        }
        return out
    }

    func testRoutineEveryFewMinutesWhileIdle() {
        var auto = AutoCalibration(now: t0)
        let fired = run(&auto, .armed, from: 0, to: 11 * 60)
        XCTAssertEqual(fired.map(\.1), [.routine, .routine])
        XCTAssertEqual(fired[0].0, AutoCalibration.every, accuracy: 0.2)
        XCTAssertEqual(fired[1].0, 2 * AutoCalibration.every, accuracy: 0.2)
    }

    func testNeverRoutinelyRightAfterAPet() {
        var auto = AutoCalibration(now: t0)
        _ = run(&auto, .armed, from: 0, to: 295)
        // A short pet just before it's due...
        XCTAssert(run(&auto, .covered, from: 295, to: 300).isEmpty)
        // ...holds the routine one off until the sensor has been quiet a while.
        let fired = run(&auto, .armed, from: 300, to: 340)
        XCTAssertEqual(fired.map(\.1), [.routine])
        XCTAssertEqual(fired[0].0, 300 + AutoCalibration.quietFor, accuracy: 0.2)
    }

    func testALightGoingOffIsNotAHandForEver() {
        var auto = AutoCalibration(now: t0)
        // Petting for a minute is fine.
        XCTAssert(run(&auto, .covered, from: 10, to: 70).isEmpty)
        _ = run(&auto, .armed, from: 70, to: 80)
        // Covered without a break for too long: the room went dark.
        let fired = run(&auto, .covered, from: 80, to: 200)
        XCTAssertEqual(fired.map(\.1), [.stuckCovered])
        XCTAssertEqual(fired[0].0, 80 + AutoCalibration.stuckCovered, accuracy: 0.2)
    }

    func testRetriesWhileTheRoomIsTooDark() {
        var auto = AutoCalibration(now: t0)
        let fired = run(&auto, .fault, from: 0, to: 3.5 * 60)
        XCTAssertEqual(fired.map(\.1), [.fault, .fault, .fault])
    }

    func testAManualRecalibrationRestartsTheClock() {
        var auto = AutoCalibration(now: t0)
        _ = run(&auto, .armed, from: 0, to: 200)
        _ = run(&auto, .calibrating, from: 200, to: 202)
        let fired = run(&auto, .armed, from: 202, to: 520)
        XCTAssertEqual(fired.first?.0 ?? 0, 202 + AutoCalibration.every, accuracy: 0.3)
    }

    func testOffDoesNothing() {
        var auto = AutoCalibration(now: t0)
        XCTAssert(run(&auto, .off, from: 0, to: 20 * 60).isEmpty)
    }
}
