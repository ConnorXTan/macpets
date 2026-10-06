import Combine
import XCTest
@testable import PetKit

/// The Swift bridge over the C detector, proven with the same recorded
/// fixtures the C suite uses. The detector's own behaviour is pinned by
/// `tests/test_detector.c`; these tests pin that the bridge relays it.
final class SensorEngineTests: XCTestCase {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // MacPets
        .deletingLastPathComponent()   // repo

    static func trace(_ name: String) -> String {
        repoRoot.appendingPathComponent("tests/traces/\(name).lstrace").path
    }

    struct Run {
        var events: [SensorEngine.Event] = []
        var samples = 0
        var finalState: SensorEngine.State = .calibrating
        var fault: String?
    }

    func replay(_ name: String) throws -> Run {
        let engine = try SensorEngine.openReplay(path: Self.trace(name), realtime: false)
        XCTAssertEqual(engine.kind, "replay")
        var run = Run()
        while let sample = engine.step() {
            run.samples += 1
            if let e = sample.event { run.events.append(e) }
            run.finalState = sample.state
        }
        run.fault = engine.fault
        XCTAssertFalse(engine.isOpen, "engine closes itself at end of stream")
        return run
    }

    // MARK: SensorEngine

    func testHoldIsOneCoverAndOneRelease() throws {
        let run = try replay("hold")
        XCTAssertEqual(run.events, [.cover, .uncover])
        XCTAssertGreaterThan(run.samples, 20)
        XCTAssertEqual(run.finalState, .idle)
        XCTAssertNil(run.fault)
    }

    func testTapIsOneCoverAndOneRelease() throws {
        XCTAssertEqual(try replay("tap").events, [.cover, .uncover])
    }

    func testIdleRoomProducesNothing() throws {
        let run = try replay("idle")
        XCTAssertEqual(run.events, [])
        XCTAssertEqual(run.finalState, .idle)
    }

    func testSomeoneWalkingPastProducesNothing() throws {
        XCTAssertEqual(try replay("walk_past").events, [])
    }

    func testSlowDriftProducesNothing() throws {
        XCTAssertEqual(try replay("drift").events, [])
    }

    func testDarkRoomFaultsWithAReason() throws {
        let run = try replay("dark")
        XCTAssertEqual(run.events, [])
        XCTAssertEqual(run.finalState, .fault)
        let fault = try XCTUnwrap(run.fault)
        XCTAssertFalse(fault.isEmpty)
        XCTAssertTrue(fault.contains("lux"), fault)
    }

    func testRecalibrateClearsAFault() throws {
        let engine = try SensorEngine.openReplay(path: Self.trace("dark"), realtime: false)
        while let s = engine.step(), s.state != .fault {}
        XCTAssertEqual(engine.state, .fault)
        engine.recalibrate()
        XCTAssertEqual(engine.state, .calibrating)
        XCTAssertNil(engine.fault)
    }

    func testMissingTraceThrowsOpen() {
        XCTAssertThrowsError(try SensorEngine.openReplay(path: Self.trace("does_not_exist"),
                                                         realtime: false)) { error in
            guard case SensorEngine.Error.open(let reason) = error else {
                return XCTFail("unexpected error \(error)")
            }
            XCTAssertFalse(reason.isEmpty)
        }
    }

    func testDefaultConfigMatchesTheCEngine() {
        let c = SensorEngine.Config.default
        XCTAssertEqual(c.coverRatio, 0.45)
        XCTAssertEqual(c.uncoverRatio, 0.75)
        XCTAssertEqual(c.debounceSamples, 3)
        XCTAssertEqual(c.minBaselineLux, 25)
        XCTAssertEqual(c.pollMs, 100)
        XCTAssertEqual(c.cValue.switch_mode, 1)
    }

    // MARK: LightSensor

    /// A trace of `lux` readings 100 ms apart, written to a temporary file.
    static func writeTrace(_ lux: [Double]) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("flat-\(UUID().uuidString).lstrace")
        var text = "# lightswitch trace v1\n"
        for (i, value) in lux.enumerated() { text += String(format: "%.1f %.2f\n", Double(i) * 100, value) }
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    @MainActor
    func testLightSensorDeliversCoverThenUncoverOnMain() throws {
        let room = Array(repeating: 4800.0, count: 10)
        let engine = try SensorEngine.openReplay(path: Self.writeTrace(room + Array(repeating: 0, count: 10) + room),
                                                 realtime: false)
        let sensor = LightSensor(engine: engine)

        let covered = expectation(description: "cover")
        let uncovered = expectation(description: "uncover")
        var order: [SensorEngine.Event] = []
        sensor.onCover = {
            XCTAssertTrue(Thread.isMainThread)
            order.append(.cover)
            covered.fulfill()
        }
        sensor.onUncover = {
            XCTAssertTrue(Thread.isMainThread)
            order.append(.uncover)
            uncovered.fulfill()
        }

        XCTAssertEqual(sensor.status, .off)
        sensor.start()
        XCTAssertTrue(sensor.isRunning)
        XCTAssertEqual(sensor.status, .armed, "nothing to calibrate: ready at once")
        wait(for: [covered, uncovered], timeout: 10, enforceOrder: true)
        XCTAssertEqual(order, [.cover, .uncover])

        let t0 = Date()
        sensor.stop()
        XCTAssertLessThan(Date().timeIntervalSince(t0), 1.5)
        XCTAssertFalse(sensor.isRunning)
        XCTAssertEqual(sensor.status, .off)
    }

    /// Stopping mid-cover leaves no hand on it, so the cover must be
    /// answered with a release.
    @MainActor
    func testStoppingMidCoverReleases() throws {
        let engine = try SensorEngine.openReplay(
            path: Self.writeTrace(Array(repeating: 4800, count: 5) + Array(repeating: 0, count: 40)), realtime: true)
        let sensor = LightSensor(engine: engine)
        let released = expectation(description: "release")
        var covered = false
        sensor.onCover = {
            covered = true
            sensor.stop()
        }
        sensor.onUncover = {
            XCTAssertTrue(covered)
            released.fulfill()
        }
        sensor.start()
        wait(for: [released], timeout: 10)
        XCTAssertNil(sensor.lastEvent)
    }

    /// The light under a hand is a share of the room's: the recorded bright
    /// office's hand still lets about 95 lux through, and that's a pet.
    @MainActor
    func testACoverInABrightRoomIsAPet() throws {
        let engine = try SensorEngine.openReplay(path: Self.trace("hold"), realtime: false)
        let sensor = LightSensor(engine: engine)
        let covered = expectation(description: "cover")
        let uncovered = expectation(description: "uncover")
        sensor.onCover = { covered.fulfill() }
        sensor.onUncover = { uncovered.fulfill() }
        sensor.start()
        wait(for: [covered, uncovered], timeout: 10, enforceOrder: true)
        XCTAssertGreaterThan(sensor.room, 1000, "the room estimate was published")
        sensor.stop()
    }

    /// A dim room still feels a hand: the recorded 12 lux room dips to a
    /// quarter of a lux under one.
    @MainActor
    func testADimRoomStillFeelsAHand() throws {
        let engine = try SensorEngine.openReplay(path: Self.trace("dark"), realtime: false)
        let sensor = LightSensor(engine: engine)
        let covered = expectation(description: "cover")
        sensor.onCover = { covered.fulfill() }
        sensor.start()
        wait(for: [covered], timeout: 10)
        sensor.stop()
    }

    /// A dim, steady room isn't a pet: nothing fell under a share of it.
    @MainActor
    func testADimSteadyRoomIsNotAPet() throws {
        let engine = try SensorEngine.openReplay(path: Self.writeTrace(Array(repeating: 12, count: 40)), realtime: false)
        let sensor = LightSensor(engine: engine)
        sensor.onCover = { XCTFail("12 lux, all along, is the room") }
        let ended = expectation(description: "replay ran out")
        ended.assertForOverFulfill = false
        let watching = sensor.$status.dropFirst().sink { if $0 == .off { ended.fulfill() } }
        sensor.start()
        wait(for: [ended], timeout: 10)
        watching.cancel()
        sensor.stop()
    }

    @MainActor
    func testLightSensorStopIsIdempotent() {
        let sensor = LightSensor()
        sensor.stop()
        sensor.stop()
        XCTAssertEqual(sensor.status, .off)
    }
}
