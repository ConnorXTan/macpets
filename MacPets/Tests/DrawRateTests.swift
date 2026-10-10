import XCTest
@testable import PetKit

final class DrawRateTests: XCTestCase {
    /// A moment in the 9 s window `n` with no hop near it.
    func calm(_ n: Double = 3) -> Double {
        let start = PetAnimator.hopStart(n)
        // Whichever side of the hop has more room, well clear of it.
        return start > n * PetAnimator.hopWindow + 3 ? start - 2 : start + PetAnimator.hopLength + 2
    }

    func rate(_ activity: Mood.Activity, at t: Double, still: Bool = false, effects: Bool = false,
              gloom: Double = 0) -> DrawRate {
        DrawRate.of(activity, at: t, gloom: gloom, still: still, quickEffects: effects)
    }

    func testQuickMotionGetsEveryFrame() {
        XCTAssertEqual(rate(.petted, at: calm()), .fast)
        XCTAssertEqual(rate(.glowing, at: calm()), .fast, "the afterglow bounces")
        XCTAssertEqual(rate(.awake, at: calm(), effects: true), .fast, "hearts or +1s in the air")
        XCTAssertEqual(rate(.sleepy, at: calm(), still: true, effects: true), .fast)
    }

    func testBreathingAndSleepGetFewer() {
        XCTAssertEqual(rate(.awake, at: calm()), .idle)
        XCTAssertEqual(rate(.sleepy, at: calm()), .slow)
        XCTAssertGreaterThan(DrawRate.idle.interval, DrawRate.fast.interval)
        XCTAssertGreaterThan(DrawRate.slow.interval, DrawRate.idle.interval)
    }

    func testAStillPetIsntRedrawn() {
        XCTAssertEqual(rate(.awake, at: calm(), still: true), .stopped)
        XCTAssertEqual(rate(.sleepy, at: calm(), still: true), .stopped)
        XCTAssertEqual(rate(.petted, at: calm(), still: true), .fast, "it still moves when petted")
    }

    func testAHopIsSeenComingAndDrawnInFull() {
        let start = PetAnimator.hopStart(5)
        XCTAssertEqual(rate(.awake, at: start - 0.2), .fast, "just before it leaves the ground")
        XCTAssertEqual(rate(.awake, at: start + PetAnimator.hopLength / 2), .fast, "in the air")
        XCTAssertEqual(rate(.awake, at: start + PetAnimator.hopLength + 0.3), .idle, "landed")
        XCTAssertEqual(rate(.awake, at: start, gloom: 1), .idle, "a gloomy pet doesn't hop")
    }

    func testHopsMatchTheAnimation() {
        // Wherever the pose leaves the ground, a hop is reported.
        var t = 0.0
        while t < 60 {
            if PetAnimator.pose(.awake, time: t, since: 0).lift > 0.01 {
                XCTAssertTrue(PetAnimator.hops(at: t, ahead: 0), "lifted at \(t)")
            }
            t += 0.01
        }
    }

    func testEffectsInTheAir() {
        var floaters = Floaters()
        floaters.tick(at: 100, emitting: .heart)
        XCTAssertTrue(floaters.has(.heart, at: 100.5))
        XCTAssertFalse(floaters.has(.heart, at: 100 + Floaters.lifetime(.heart) + 0.1))
        XCTAssertFalse(floaters.has(.zee, at: 100.5))

        var bursts = XPBursts()
        bursts.add(1, at: 50)
        XCTAssertTrue(bursts.showing(at: 50.5))
        XCTAssertFalse(bursts.showing(at: 50 + XPBursts.lifetime + 0.1))
    }
}
