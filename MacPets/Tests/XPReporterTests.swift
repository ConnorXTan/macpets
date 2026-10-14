import XCTest
@testable import PetKit

@MainActor
final class XPReporterTests: XCTestCase {
    let pet = UUID()
    var backend: MockBackend!
    var reporter: XPReporter!
    let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    /// Tenths of a second since `start`, counted rather than summed so the
    /// clock lands exactly on each second.
    var ticks = 0
    var now: Date { start + Double(ticks) / 10 }
    /// Every whole point `onGain` announced.
    var gained = 0

    override func setUp() async throws {
        backend = MockBackend()
        let pet = pet
        reporter = XPReporter(backend: backend) { [pet] }
        reporter.onGain = { [unowned self] in gained += $0 }
        reporter.tick(petted: false, now: now)
    }

    /// Ticks at 10 Hz for `seconds`, petted or not, then waits for any
    /// report that went out.
    func run(_ seconds: Double, petted: Bool) async {
        for _ in 0..<Int((seconds * 10).rounded()) {
            ticks += 1
            reporter.tick(petted: petted, now: now)
        }
        await reporter.inFlight?.value
    }

    // MARK: When reports go out

    func testReportsWhenThePettingStops() async {
        await run(20, petted: true)
        XCTAssertEqual(backend.calls, [], "nothing goes out while the hand is still there")
        await run(0.1, petted: false)
        XCTAssertEqual(backend.calls, [.report([pet], 20)])
        XCTAssertEqual(reporter.latest, [PettingResult(petID: pet, xpGained: 20, xp: 20, level: 1)])
    }

    func testLongPettingReportsEveryMinute() async {
        await run(125, petted: true)
        XCTAssertEqual(backend.reportedSeconds, [60, 60])
        await run(0.1, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [60, 60], "the last report was under 10 s ago")
        await run(5, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [60, 60, 5])
    }

    func testQuickPetsWaitForTheGap() async {
        await run(3, petted: true)
        await run(1, petted: false)
        await run(2, petted: true)
        await run(1, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [3], "a second pet that soon waits")
        await run(8, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [3, 2], "and goes 10 s after the last report")
    }

    func testAMinuteWithoutPettingSendsNothing() async {
        await run(185, petted: false)
        XCTAssertEqual(backend.calls, [])
    }

    func testFailedReportsAreDroppedNotResent() async {
        backend.failing[.report] = .offline
        await run(30, petted: true)
        await run(1, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [30], "tried once")
        XCTAssertEqual(reporter.pettedSeconds, 0, "and the seconds are gone")

        backend.failing = [:]
        await run(10, petted: true)
        await run(10, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [30, 10], "the next report sends only its own petting")
        XCTAssertEqual(backend.xp[pet], 10)
    }

    func testSentSecondsAreNeverSentAgain() async {
        await run(60, petted: true)
        await run(120, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [60], "quiet time after a report sends nothing")
    }

    func testPublishesWhatTheServerSays() async {
        var heard: [[PettingResult]] = []
        reporter.onReport = { heard.append($0) }
        backend.xp[pet] = 390
        await run(60, petted: true)
        await run(0.1, petted: false)
        XCTAssertEqual(reporter.latest.first?.xp, 450)
        XCTAssertEqual(reporter.latest.first?.level, 3)
        XCTAssertEqual(heard.count, 1)
    }

    // MARK: Live XP

    func testLiveXPClimbsThenGivesWayToTheServer() async {
        await run(5, petted: true)
        XCTAssertEqual(reporter.liveXP, 5, accuracy: 0.01, "a point a second, before the server hears of it")
        XCTAssertEqual(gained, 5)
        await run(0.1, petted: false)
        XCTAssertEqual(reporter.liveXP, 0, accuracy: 0.01, "the server's number takes over")
        XCTAssertEqual(backend.xp[pet], 5)
    }

    func testTheGuessDropsToATenthAfterFiveMinutesLikeTheServer() async {
        await run(700, petted: true)
        // 300 s at a point a second, then 400 s at a tenth.
        XCTAssertEqual(gained, 340)
    }

    func testTheGuessIsSplitAtTheThresholdsLikeTheServer() {
        XCTAssertEqual(XPReporter.xp(from: 0, to: 60), 60)
        XCTAssertEqual(XPReporter.xp(from: 270, to: 330), 33, accuracy: 1e-9, "30 s at 1.0, 30 s at 0.1")
        XCTAssertEqual(XPReporter.xp(from: 5000, to: 5060), 6, accuracy: 1e-9, "a tenth however long it goes on")
        XCTAssertEqual(XPReporter.xp(from: 200, to: 1000), 100 + 70, accuracy: 1e-9)
    }

    func testALiftedHandStartsAFreshFiveMinutes() async {
        await run(300, petted: true) // the last report goes at 300 s, hand still on
        await run(1, petted: false)
        await run(0.5, petted: true) // too short to report
        await run(2.5, petted: false)
        XCTAssertEqual(backend.reportedSeconds.count, 5, "nothing sent since the 300 s mark")
        await run(10, petted: true)
        // 3.5 s without petting since the last report: a break, as the server
        // will see it, though no single lift reached 3 s.
        XCTAssertEqual(gained, 310, "300, then 0.5 s at a tenth, then 10 s at full")
    }

    func testAFKShowsAfterFiveMinutesAndClearsOnALift() async {
        await run(299, petted: true)
        XCTAssertFalse(reporter.afk)
        await run(2, petted: true)
        XCTAssertTrue(reporter.afk, "five minutes without a break")
        await run(2, petted: false)
        XCTAssertTrue(reporter.afk, "a 2 s pause isn't a lift")
        await run(1.1, petted: false)
        XCTAssertFalse(reporter.afk, "3 s off the notch resets it")
        await run(10, petted: true)
        XCTAssertFalse(reporter.afk)
    }

    func testAPauseUnderThreeSecondsKeepsTheAFKRate() async {
        await run(305, petted: true)
        await run(2, petted: false) // under the 10 s gap: nothing sent yet
        await run(10, petted: true)
        XCTAssertEqual(gained, 301, "300 + 5 s at a tenth + 10 s at a tenth")
    }

    func testOfflinePettingStopsTheGuessUntilAReportGetsThrough() async {
        backend.failing[.report] = .offline
        await run(5, petted: true)
        await run(0.1, petted: false)
        XCTAssertEqual(reporter.liveXP, 0, accuracy: 0.01, "the failed report's guess is taken back")
        let before = gained
        await run(10, petted: true)
        XCTAssertEqual(gained, before, "no +1s while offline")

        backend.failing = [:]
        await run(10, petted: false) // this report gets through
        await run(3, petted: true)
        XCTAssertEqual(gained, before + 3, "back online, the +1s return")
    }

    func testATooSoonReportSendsItsSecondsWithTheNext() async {
        backend.failing[.report] = .tooSoon
        await run(20, petted: true)
        await run(0.1, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [20])
        XCTAssertEqual(reporter.pettedSeconds, 20, accuracy: 0.01, "the server counted nothing: the seconds are kept")
        XCTAssertEqual(reporter.liveXP, 20, accuracy: 0.01, "and so is the guess")

        backend.failing = [:]
        await run(10, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [20, 20], "they go with the next report, 10 s later")
        XCTAssertEqual(backend.xp[pet], 20)
        XCTAssertEqual(gained, 20, "the +1s aren't counted twice")
        await run(3, petted: true)
        XCTAssertEqual(gained, 23, "and the guess carries on")
    }

    func testTheDailyCapStopsTheGuess() async {
        backend.capped = true
        await run(10, petted: true)
        await run(0.1, petted: false)
        let before = gained
        await run(10, petted: true)
        XCTAssertEqual(gained, before, "a report that earned nothing means the cap is reached")
        XCTAssertEqual(reporter.liveXP, 0, accuracy: 0.01)
    }

    // MARK: Edges

    func testASleepingMacIsntPetting() async {
        reporter.tick(petted: true, now: now)
        ticks += 450 // the lid was closed with a hand on it
        reporter.tick(petted: true, now: now)
        XCTAssertLessThanOrEqual(reporter.pettedSeconds, XPReporter.maxTickGap)
    }

    func testDisabledCountsNothing() async {
        reporter.isEnabled = false
        await run(120, petted: true)
        await run(10, petted: false)
        XCTAssertEqual(backend.calls, [])
        XCTAssertEqual(reporter.pettedSeconds, 0)
        XCTAssertEqual(gained, 0)
    }

    func testNoPetOnScreenSendsNothing() async {
        reporter = XPReporter(backend: backend) { [] }
        reporter.onGain = { [unowned self] in gained += $0 }
        reporter.tick(petted: false, now: now)
        await run(60, petted: true)
        await run(10, petted: false)
        XCTAssertEqual(backend.calls, [])
        XCTAssertEqual(gained, 0)
    }
}
