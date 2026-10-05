import XCTest
@testable import PetKit

@MainActor
final class XPReporterTests: XCTestCase {
    let pet = UUID()
    var backend: MockBackend!
    var reporter: XPReporter!
    let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    /// Tenths of a second since `start`, counted rather than summed so the
    /// clock lands exactly on each minute.
    var ticks = 0
    var now: Date { start + Double(ticks) / 10 }

    override func setUp() async throws {
        backend = MockBackend()
        let pet = pet
        reporter = XPReporter(backend: backend) { [pet] }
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

    func testCountsPettedTicksAndReportsOnceAMinute() async {
        reporter.tick(petted: false, now: now)
        await run(20, petted: true)
        await run(39.9, petted: false)
        XCTAssertEqual(backend.calls, [], "nothing goes out before the minute is up")
        await run(0.1, petted: false)
        XCTAssertEqual(backend.calls, [.report([pet], 20)])
        XCTAssertEqual(reporter.latest, [PettingResult(petID: pet, xpGained: 20, xp: 20, level: 1)])
    }

    func testAMinuteWithoutPettingSendsNothing() async {
        reporter.tick(petted: false, now: now)
        await run(185, petted: false)
        XCTAssertEqual(backend.calls, [])
    }

    func testFailedReportsAreDroppedNotResent() async {
        reporter.tick(petted: false, now: now)
        backend.failing[.report] = .offline
        await run(30, petted: true)
        await run(30, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [30], "tried once")
        XCTAssertEqual(reporter.pettedSeconds, 0, "and the seconds are gone")

        backend.failing = [:]
        await run(10, petted: true)
        await run(50, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [30, 10], "the next minute sends only its own petting")
        XCTAssertEqual(backend.xp[pet], 10)
    }

    func testSentSecondsAreNeverSentAgain() async {
        reporter.tick(petted: false, now: now)
        await run(60, petted: true)
        XCTAssertEqual(backend.reportedSeconds, [60])
        await run(120, petted: false)
        XCTAssertEqual(backend.reportedSeconds, [60], "quiet minutes after a report send nothing")
    }

    func testPublishesWhatTheServerSays() async {
        var heard: [[PettingResult]] = []
        reporter.onReport = { heard.append($0) }
        backend.xp[pet] = 390
        reporter.tick(petted: false, now: now)
        await run(60, petted: true)
        XCTAssertEqual(reporter.latest.first?.xp, 450)
        XCTAssertEqual(reporter.latest.first?.level, 3)
        XCTAssertEqual(heard.count, 1)
    }

    func testASleepingMacIsntPetting() async {
        reporter.tick(petted: true, now: now)
        ticks += 450 // the lid was closed with a hand on it
        reporter.tick(petted: true, now: now)
        XCTAssertLessThanOrEqual(reporter.pettedSeconds, XPReporter.maxTickGap)
    }

    func testDisabledCountsNothing() async {
        reporter.isEnabled = false
        reporter.tick(petted: false, now: now)
        await run(120, petted: true)
        XCTAssertEqual(backend.calls, [])
        XCTAssertEqual(reporter.pettedSeconds, 0)
    }

    func testNoPetOnScreenSendsNothing() async {
        reporter = XPReporter(backend: backend) { [] }
        reporter.tick(petted: false, now: now)
        await run(60, petted: true)
        XCTAssertEqual(backend.calls, [])
    }
}
