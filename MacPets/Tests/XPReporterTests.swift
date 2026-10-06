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

    func testTheGuessSlowsLikeTheServer() async {
        await run(700, petted: true)
        // 600 s at a point a second, then 100 s at half.
        XCTAssertEqual(gained, 650)
    }

    func testTheGuessIsSplitAtTheThresholdsLikeTheServer() {
        XCTAssertEqual(XPReporter.xp(from: 0, to: 60), 60)
        XCTAssertEqual(XPReporter.xp(from: 590, to: 650), 35, "10 s at 1.0, 50 s at 0.5")
        XCTAssertEqual(XPReporter.xp(from: 1180, to: 1240), 20, "20 s at 0.5, 40 s at 0.25")
        XCTAssertEqual(XPReporter.xp(from: 500, to: 1300), 100 + 300 + 25)
    }

    func testABreakIs90sWithoutPettingSinceTheLastReport() async {
        await run(600, petted: true) // the last report goes at 600 s, hand still on
        await run(50, petted: false)
        await run(0.5, petted: true) // too short to report
        await run(50, petted: false)
        XCTAssertEqual(backend.reportedSeconds.count, 10, "nothing sent since the 600 s mark")
        await run(10, petted: true)
        // 100 s without petting since the last report: a new streak, as the
        // server will see it, though no single pause reached 90 s.
        XCTAssertEqual(gained, 610, "600, then 0.5 s at half, then 10 s at full")
    }

    func testAPauseAfterTheLastReportKeepsTheStreak() async {
        await run(605, petted: true)
        await run(92, petted: false) // the 5 s left over go out 10 s after the 600 s report
        XCTAssertEqual(backend.reportedSeconds.last, 5)
        await run(10, petted: true)
        // 92 s since the petting stopped, but only 87 s since the last
        // report: the server keeps the streak, so the half rate holds.
        XCTAssertEqual(gained, 607, "600 + 5 s at half + 10 s at half")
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
