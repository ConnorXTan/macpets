import XCTest
@testable import PetKit

final class LevelTests: XCTestCase {
    func testMatchesTheServersCurve() {
        // level_for_xp(xp) = floor(sqrt(xp / 100.0)) + 1
        let cases: [(Int64, Int)] = [(0, 1), (99, 1), (100, 2), (399, 2), (400, 3), (8100, 10)]
        for (xp, level) in cases {
            XCTAssertEqual(Level.number(forXP: xp), level, "\(xp) XP")
            XCTAssertEqual(Level(xp: xp).number, level, "\(xp) XP")
        }
    }

    func testEveryBoundaryLandsExactly() {
        for level in 1...2000 {
            let start = Level.start(of: level)
            XCTAssertEqual(Level.number(forXP: start), level, "level \(level) starts at \(start)")
            if start > 0 { XCTAssertEqual(Level.number(forXP: start - 1), level - 1) }
        }
    }

    func testStartOfEachLevel() {
        XCTAssertEqual(Level.start(of: 1), 0)
        XCTAssertEqual(Level.start(of: 2), 100)
        XCTAssertEqual(Level.start(of: 3), 400)
        XCTAssertEqual(Level.start(of: 10), 8100)
    }

    func testProgressWithinTheLevel() {
        let level = Level(xp: 250) // level 2 runs 100..<400
        XCTAssertEqual(level.number, 2)
        XCTAssertEqual(level.start, 100)
        XCTAssertEqual(level.next, 400)
        XCTAssertEqual(level.xpIntoLevel, 150)
        XCTAssertEqual(level.xpForLevel, 300)
        XCTAssertEqual(level.progress, 0.5, accuracy: 1e-9)
        XCTAssertEqual(Level(xp: 0).progress, 0)
        XCTAssertEqual(Level(xp: 400).progress, 0, "a new level starts empty")
        XCTAssertLessThan(Level(xp: 399).progress, 1)
    }

    func testNegativeXPIsLevelOne() {
        XCTAssertEqual(Level(xp: -5).number, 1)
        XCTAssertEqual(Level(xp: -5).xp, 0)
    }
}
