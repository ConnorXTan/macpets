import Combine
import XCTest
@testable import PetKit

/// The guided sensor test: the prompts, grading a recording through the
/// petting rules, and recording a running sensor to a trace that replays.
final class SensorTestTests: XCTestCase {
    /// A minute of readings ten a second, following the prompts: `room` lux
    /// with nobody near, `hand` while covered, `lean` while leaning in.
    static func scripted(room: Double, hand: Double, lean: Double) -> [(seconds: Double, lux: Double)] {
        (0..<600).map { i in
            let t = Double(i) / 10
            // A second late on every prompt, like a person.
            let step = SensorTest.step(at: max(0, t - 1)) ?? SensorTest.steps[0]
            switch step.hand {
            case .off: return (t, room)
            case .on: return (t, hand)
            case .near: return (t, lean)
            }
        }
    }

    func testTheStepsFillAMinuteInOrder() {
        XCTAssertEqual(SensorTest.seconds, 60)
        for (a, b) in zip(SensorTest.steps, SensorTest.steps.dropFirst()) {
            XCTAssertEqual(a.end, b.start)
        }
        XCTAssertEqual(SensorTest.step(at: 0)?.hand, .off)
        XCTAssertEqual(SensorTest.step(at: 12)?.hand, .on)
        XCTAssertEqual(SensorTest.step(at: 35)?.hand, .near)
        XCTAssertNil(SensorTest.step(at: 60))
    }

    /// A Mac like the one the rules were tuned on: a hand lets 3% of an
    /// 85 lux room through, leaning in dims it to 80%.
    func testAMacLikeOursPassesEveryStep() {
        let result = SensorTest.grade(Self.scripted(room: 85, hand: 2.5, lean: 68))
        XCTAssertEqual(result.passed, 8, result.steps.filter { !$0.passed }.map(\.step.prompt).description)
        XCTAssertTrue(result.allPassed)
        XCTAssertEqual(result.room, 85, accuracy: 0.5)
        XCTAssertEqual(result.handShare ?? 0, 2.5 / 85, accuracy: 0.001)
        XCTAssertEqual(result.leanShare ?? 0, 0.8, accuracy: 0.001)
        XCTAssertEqual(result.summary.prefix(22), "8 of 8 steps right, ro")
    }

    /// A sensor that sees through a hand (40% of the room) never pets.
    func testASensorThatSeesThroughAHandFailsTheCovers() {
        let result = SensorTest.grade(Self.scripted(room: 85, hand: 34, lean: 68))
        XCTAssertEqual(result.steps.filter { !$0.passed }.map(\.step.hand), [.on, .on, .on])
        XCTAssertFalse(result.allPassed)
    }

    /// Leaning in that dims the sensor like a hand pets when it shouldn't.
    func testALeanThatLooksLikeAHandFails() {
        let result = SensorTest.grade(Self.scripted(room: 85, hand: 2.5, lean: 10))
        XCTAssertEqual(result.steps.filter { !$0.passed }.map(\.step.hand), [.near])
    }

    func testADarkRoomCantBeTested() {
        let result = SensorTest.grade(Self.scripted(room: 6, hand: 0, lean: 4))
        XCTAssertTrue(result.tooDark)
        XCTAssertFalse(result.allPassed)
        XCTAssertTrue(result.summary.hasPrefix("Too dark"))
    }

    /// Dropped reads are skipped, and a recording that stops early fails the
    /// steps it never reached.
    func testDroppedReadsAndAShortRecording() {
        var readings = Self.scripted(room: 85, hand: 2.5, lean: 68).filter { $0.seconds < 30 }
        readings[50].lux = -1
        let result = SensorTest.grade(readings)
        XCTAssertEqual(result.passed, 5)
        XCTAssertEqual(result.steps.last?.readings, 0)
    }

    /// The sensor refreshing in whole lux twice a second, polled ten times.
    func testUpdatesCountChangesNotPolls() {
        // Typed step by step: CI's older compiler gives up inferring the one-liner.
        let readings: [(seconds: Double, lux: Double)] = (0..<100).map { (i: Int) -> (seconds: Double, lux: Double) in
            let lux: Int = 80 + (i / 5) % 2
            return (Double(i) / 10, Double(lux))
        }
        XCTAssertEqual(SensorTest.grade(readings).updatesPerSecond, 19 / 9.9, accuracy: 0.01)
    }

    /// A running sensor records every reading, dropped ones too, and the
    /// recording replays as it was read.
    @MainActor
    func testRecordingARunningSensorReplays() throws {
        let lux: [Double] = [85, 84, -1, 86, 3, 2, 85]
        let source = try SensorEngineTests.writeTrace(lux)
        let sensor = LightSensor(engine: try SensorEngine.openReplay(path: source, realtime: false))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID().uuidString).lstrace")
        defer { try? FileManager.default.removeItem(at: url) }

        sensor.startRecording(try SensorRecorder(url: url, note: "test"))
        let ended = expectation(description: "the replay ran out")
        let watch = sensor.$status.dropFirst().filter { $0 == .off }.first().sink { _ in ended.fulfill() }
        sensor.start()
        wait(for: [ended], timeout: 10)
        watch.cancel()
        sensor.stopRecording()

        let replay = try SensorEngine.openReplay(path: url.path, realtime: false)
        var read: [Double] = []
        var times: [Double] = []
        while let sample = replay.step() {
            read.append(sample.lux)
            times.append(sample.timeMs)
        }
        XCTAssertEqual(read, lux)
        XCTAssertEqual(times.first, 0, "times start at the first reading")
        XCTAssertTrue(try String(contentsOf: url, encoding: .utf8).contains("# note: test"))
    }

    /// A tester's saved recording, graded here step by step:
    /// `scripts/sensor-test.sh <file.lstrace>`.
    func testATestersRecording() throws {
        guard let path = ProcessInfo.processInfo.environment["MACPETS_TRACE"] else {
            throw XCTSkip("set MACPETS_TRACE to a recording, or run scripts/sensor-test.sh")
        }
        let result = try SensorTest.grade(traceAt: path)
        let head = (try String(contentsOfFile: path, encoding: .utf8)).split(separator: "\n").prefix(2)
        var lines = ["", "Sensor test: \(path)"] + head.map { "  \($0)" }
        for step in result.steps {
            let mark = step.passed ? "ok  " : "FAIL"
            let petted = "\(Int((step.petted * 100).rounded()))% petted".padding(toLength: 12, withPad: " ", startingAt: 0)
            let span = "\(Int(step.step.start))–\(Int(step.step.end)) s".padding(toLength: 9, withPad: " ", startingAt: 0)
            lines.append("  \(mark) \(span) \(petted) \(step.step.prompt)")
        }
        lines.append("  " + result.summary)
        print(lines.joined(separator: "\n"))
    }

    func testGradingATraceFile() throws {
        let readings = Self.scripted(room: 85, hand: 2.5, lean: 68)
        let path = try SensorEngineTests.writeTrace(readings.map(\.lux))
        XCTAssertTrue(try SensorTest.grade(traceAt: path).allPassed)
    }
}
