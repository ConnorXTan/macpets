import XCTest
@testable import PetKit

final class MoodTests: XCTestCase {
    let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    func testPettingFillsAndIsClamped() {
        var mood = Mood(happiness: 0, now: t0)
        mood.advance(to: t0, petting: true)
        XCTAssertTrue(mood.isPetted)
        mood.advance(to: t0 + 6, petting: true)
        XCTAssertEqual(mood.happiness, 0.5, accuracy: 0.001)
        mood.advance(to: t0 + 60, petting: true)
        XCTAssertEqual(mood.happiness, 1)
    }

    func testIgnoredPetDrainsSlowly() {
        var mood = Mood(happiness: 0.5, now: t0)
        mood.advance(to: t0 + 3600, petting: false)
        XCTAssertEqual(mood.happiness, 0.5 - Mood.drainPerHour, accuracy: 1e-9)
        mood.advance(to: t0 + 3600 * 1000, petting: false)
        XCTAssertEqual(mood.happiness, 0)
    }

    func testClockGoingBackwardsAccruesNothing() {
        var mood = Mood(happiness: 0.5, now: t0)
        mood.advance(to: t0 - 3600, petting: false)
        XCTAssertEqual(mood.happiness, 0.5)
    }

    func testActivityFollowsThePet() {
        var mood = Mood(now: t0)
        XCTAssertEqual(mood.activity(at: t0), .awake)
        mood.advance(to: t0 + 1, petting: true)
        XCTAssertEqual(mood.activity(at: t0 + 2), .petted)
        mood.advance(to: t0 + 5, petting: false)
        XCTAssertEqual(mood.lastPetted, t0 + 5)
        XCTAssertEqual(mood.activity(at: t0 + 6), .glowing)
        XCTAssertEqual(mood.activity(at: t0 + 5 + Mood.afterglow + 1), .awake)
        XCTAssertEqual(mood.activity(at: t0 + 5 + Mood.defaultSleepAfter + 1), .sleepy)
        // Something else waking it (the pointer) keeps it up.
        let woke = t0 + Mood.defaultSleepAfter
        XCTAssertEqual(mood.activity(at: woke + 10, awakeSince: woke), .awake)
    }

    func testRestoredMidStrokeDoesNotKeepFilling() throws {
        var mood = Mood(happiness: 0.2, now: t0)
        mood.advance(to: t0, petting: true)
        let data = try JSONEncoder().encode(mood)
        var restored = try JSONDecoder().decode(Mood.self, from: data)
        restored.endPetting()
        restored.advance(to: t0 + 3600, petting: false)
        XCTAssertFalse(restored.isPetted)
        XCTAssertLessThan(restored.happiness, 0.2)
    }

    func testLabels() {
        XCTAssertEqual(Mood(happiness: 0.1).label, "lonely")
        XCTAssertEqual(Mood(happiness: 1).label, "over the moon")
    }

    // MARK: Animation

    func testPosesStayInABelievableRange() {
        for activity in [Mood.Activity.awake, .petted, .glowing, .sleepy] {
            var t = 0.0
            while t < 60 {
                let p = PetAnimator.pose(activity, time: t, since: 0)
                XCTAssert((0.85...1.15).contains(p.scaleX), "\(activity) scaleX \(p.scaleX) at \(t)")
                XCTAssert((0.85...1.15).contains(p.scaleY), "\(activity) scaleY \(p.scaleY) at \(t)")
                XCTAssert(abs(p.rotation) <= 8, "\(activity) rotation \(p.rotation) at \(t)")
                XCTAssert((0...16).contains(p.lift), "\(activity) lift \(p.lift) at \(t)")
                t += 0.01
            }
        }
    }

    func testPettingEasesInFromIdle() {
        let idle = PetAnimator.pose(.awake, time: 100, since: 0)
        let first = PetAnimator.pose(.petted, time: 100, since: 100)
        XCTAssertEqual(first, idle)
        let later = PetAnimator.pose(.petted, time: 101, since: 100)
        XCTAssertGreaterThan(later.scaleY, 1.03, "leans up into the hand")
    }

    func testHandComesDownStrokesAndGoesBackUp() {
        XCTAssertNil(PetAnimator.hand(.awake, time: 100, since: 0))
        XCTAssertNil(PetAnimator.hand(.sleepy, time: 100, since: 0))

        let arriving = try! XCTUnwrap(PetAnimator.hand(.petted, time: 100, since: 100))
        XCTAssertEqual(arriving.reach, 0, "starts up in the notch")
        XCTAssertEqual(arriving.press, 0)

        // Settled in: it presses and lifts once per stroke, and the pet
        // squishes most when the hand presses hardest.
        var presses = 0, pressing = false
        var deepest = (press: 0.0, scaleY: 2.0)
        var t = 100 + PetAnimator.strokePeriod
        while t < 100 + 6 * PetAnimator.strokePeriod {
            let hand = PetAnimator.hand(.petted, time: t, since: 100)!
            XCTAssertEqual(hand.reach, 1)
            XCTAssert((0...1).contains(hand.press))
            XCTAssert(abs(hand.x) <= 0.2)
            if hand.press > 0.5, !pressing { presses += 1 }
            pressing = hand.press > 0.5
            let pose = PetAnimator.pose(.petted, time: t, since: 100)
            if hand.press > deepest.press { deepest = (hand.press, pose.scaleY) }
            t += 0.01
        }
        XCTAssertEqual(presses, 5)
        XCTAssertLessThan(deepest.scaleY, PetAnimator.pose(.petted, time: 101, since: 100).scaleY)

        // Lifts away at the start of the afterglow, then it's gone.
        let leaving = try! XCTUnwrap(PetAnimator.hand(.glowing, time: 200.1, since: 200))
        XCTAssertLessThan(leaving.reach, 1)
        XCTAssertNil(PetAnimator.hand(.glowing, time: 200.01 + PetAnimator.handReach, since: 200))
    }

    func testIdleHopsAboutOncePerWindow() {
        var hops = 0, inAir = false
        var t = 0.0
        while t < 90 {
            let lifted = PetAnimator.pose(.awake, time: t, since: 0).lift > 1
            if lifted, !inAir { hops += 1 }
            inAir = lifted
            t += 0.01
        }
        XCTAssertEqual(hops, 10)
    }

    // MARK: Floaters

    func testHeartsSpawnAtTheirIntervalAndAgeOut() {
        var f = Floaters()
        var t = 0.0
        while t < 2 { f.tick(at: t, emitting: .heart); t += 1.0 / 60 }
        // Only the last lifetime's worth are still alive.
        let expected = Int((Floaters.lifetime(.heart) / Floaters.interval(.heart)).rounded(.up))
        XCTAssertEqual(f.particles.count, expected, accuracy: 1)
        XCTAssertFalse(f.frames(at: t, width: 100).isEmpty)
        f.tick(at: t + 10, emitting: nil)
        XCTAssertTrue(f.particles.isEmpty)
    }

    func testFramesRiseAndFade() {
        var f = Floaters()
        f.tick(at: 0, emitting: .heart)
        let early = f.frames(at: 0.2, width: 100)[0]
        let late = f.frames(at: 1.4, width: 100)[0]
        XCTAssertGreaterThan(late.y, early.y)
        XCTAssertLessThan(late.opacity, early.opacity)
    }

    func testGloomOnlyShowsWhenReallyLonely() {
        XCTAssertEqual(Mood(happiness: 0.6).gloom, 0)
        XCTAssertEqual(Mood(happiness: Mood.gloomStarts).gloom, 0)
        XCTAssertEqual(Mood(happiness: 0).gloom, 1)
        XCTAssertEqual(Mood(happiness: Mood.gloomFull).gloom, 1, accuracy: 1e-9)
        let a = Mood(happiness: 0.2).gloom, b = Mood(happiness: 0.12).gloom
        XCTAssertTrue(0 < a && a < b && b < 1, "deepens as happiness falls")
    }

    func testPettingLiftsGloomWithinSeconds() {
        var mood = Mood(happiness: 0, now: t0)
        mood.advance(to: t0, petting: true)
        mood.advance(to: t0 + 3, petting: true)
        XCTAssertEqual(mood.gloom, 0, "three seconds of petting clears it")
    }

    func testGloomyPetSlumpsAndStopsHopping() {
        for t in stride(from: 0.0, to: 60, by: 0.05) {
            let glum = PetAnimator.pose(.awake, time: t, since: 0, gloom: 1)
            XCTAssertEqual(glum.lift, 0, accuracy: 1e-9, "no hops at t=\(t)")
            XCTAssertLessThan(glum.scaleY, 0.97, "slumped at t=\(t)")
            XCTAssertLessThan(glum.rotation, 0, "head hung at t=\(t)")
        }
        XCTAssertEqual(PetAnimator.pose(.awake, time: 3, since: 0, gloom: 0),
                       PetAnimator.pose(.awake, time: 3, since: 0), "no gloom, no change")
    }

    func testStillPetOnlyMovesWhenPetted() {
        for activity in [Mood.Activity.awake, .sleepy] {
            let first = PetAnimator.pose(activity, time: 0, since: 0, still: true)
            for t in stride(from: 0.0, to: 60, by: 0.05) {
                XCTAssertEqual(PetAnimator.pose(activity, time: t, since: 0, still: true), first,
                               "\(activity) frozen at t=\(t)")
            }
        }
        XCTAssertNotEqual(PetAnimator.pose(.petted, time: 100.5, since: 100, still: true),
                          PetAnimator.pose(.petted, time: 101, since: 100, still: true), "still strokes")
    }
}
