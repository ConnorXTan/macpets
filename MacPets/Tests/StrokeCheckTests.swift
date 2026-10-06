import XCTest
@testable import PetKit

final class StrokeCheckTests: XCTestCase {
    /// A fixed sequence of pseudo-random numbers in 0..<1, so the "hand"
    /// is the same every run.
    struct Dice {
        var state: UInt64
        mutating func roll() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
    }

    /// Samples at the app's 10 Hz tick for `seconds` of `path(t)`.
    func feed(_ check: inout StrokeCheck, seconds: Double, path: (Double) -> (Double, Double)) {
        for i in 0...Int(seconds * 10) {
            let t = Double(i) / 10
            let (x, y) = path(t)
            check.add(x: x, y: y, at: 1000 + t)
        }
    }

    func testAScriptedBackAndForthIsRobotic() {
        // Same width, same pace, with a little wobble so only the rhythm gives it away.
        var check = StrokeCheck()
        feed(&check, seconds: 12) { t in
            (300 + 60 * sin(2 * .pi * t / 1.3), 200 + 3 * sin(t * 7))
        }
        XCTAssertTrue(check.isRobotic)
    }

    func testAPerfectlyFlatPathIsRobotic() {
        var check = StrokeCheck()
        var dice = Dice(state: 7)
        // Uneven strokes, but along one exact row.
        var x = 300.0, target = 360.0
        feed(&check, seconds: 15) { _ in
            x += (target - x) * 0.45
            if abs(target - x) < 2 { target = 300 + (dice.roll() - 0.5) * 140 }
            return (x, 200)
        }
        XCTAssertTrue(check.isRobotic)
    }

    func testAHandIsNot() {
        var check = StrokeCheck()
        var dice = Dice(state: 42)
        var x = 300.0, y = 200.0, target = 350.0, speed = 0.4
        feed(&check, seconds: 30) { _ in
            x += (target - x) * speed
            y += (dice.roll() - 0.5) * 4
            if abs(target - x) < 3 {
                // A new stroke: its own length, pace and direction.
                target = x > 300 ? 300 - 20 - dice.roll() * 50 : 300 + 20 + dice.roll() * 50
                speed = 0.25 + dice.roll() * 0.4
            }
            return (x, y)
        }
        XCTAssertGreaterThanOrEqual(check.strokes.count, StrokeCheck.minStrokes)
        XCTAssertFalse(check.isRobotic)
    }

    func testAFewStrokesAreNeverJudged() {
        var check = StrokeCheck()
        feed(&check, seconds: 3) { t in (300 + 60 * sin(2 * .pi * t / 1.3), 200) }
        XCTAssertLessThan(check.strokes.count, StrokeCheck.minStrokes)
        XCTAssertFalse(check.isRobotic)
    }

    func testOldStrokesAreForgotten() {
        var check = StrokeCheck()
        feed(&check, seconds: 12) { t in (300 + 60 * sin(2 * .pi * t / 1.3), 200) }
        XCTAssertTrue(check.isRobotic)
        check.leave()
        // A minute and more later, a couple of strokes: too few to judge again.
        for i in 0...20 {
            let t = 1100 + Double(i) / 10
            check.add(x: 300 + 60 * sin(2 * .pi * Double(i) / 13), y: 200 + Double(i % 3), at: t)
        }
        XCTAssertFalse(check.isRobotic)
    }

    func testSpread() {
        XCTAssertEqual(StrokeCheck.spread([10, 10, 10]), 0)
        XCTAssertEqual(StrokeCheck.spread([5, 15]), 0.5, accuracy: 1e-9)
        XCTAssertEqual(StrokeCheck.spread([0, 0]), .infinity)
    }
}
