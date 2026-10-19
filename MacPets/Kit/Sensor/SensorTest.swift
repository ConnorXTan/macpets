import Foundation

/// The guided sensor test, for trying Mac Pets on Macs other than the one it
/// was tuned on: a minute of prompts (hands off, cover, let go, lean in
/// close…) while every reading is recorded, then the recording read back
/// through the app's own petting rules (`RoomThreshold`) step by step. The
/// recording replays anywhere, so a tester's Mac can be studied on yours.
public enum SensorTest {
    public enum Hand: Equatable, Sendable {
        /// Nowhere near the sensor.
        case off
        /// Over the sensor: the pet should be petted.
        case on
        /// Close to the screen without covering it: the pet shouldn't be.
        case near
    }

    public struct Step: Equatable, Sendable {
        /// Seconds into the test.
        public let start: Double
        public let end: Double
        public let prompt: String
        public let hand: Hand
    }

    public static let steps: [Step] = [
        Step(start: 0, end: 10, prompt: "Sit as you usually do, hands off", hand: .off),
        Step(start: 10, end: 15, prompt: "Cover the sensor with your hand", hand: .on),
        Step(start: 15, end: 20, prompt: "Let go", hand: .off),
        Step(start: 20, end: 25, prompt: "Cover it again", hand: .on),
        Step(start: 25, end: 30, prompt: "Let go", hand: .off),
        Step(start: 30, end: 40, prompt: "Lean in close, without covering it", hand: .near),
        Step(start: 40, end: 50, prompt: "Cover it and hold still", hand: .on),
        Step(start: 50, end: 60, prompt: "Let go and sit back", hand: .off),
    ]

    public static var seconds: Double { steps[steps.count - 1].end }

    /// Time to react to a prompt (and for the rules' three readings) before
    /// a step's readings count.
    public static let grace = 2.0

    /// The step under way `elapsed` seconds in; nil once the test is over.
    public static func step(at elapsed: Double) -> Step? {
        steps.first { elapsed >= $0.start && elapsed < $0.end }
    }

    public struct StepResult: Equatable, Sendable {
        public let step: Step
        /// Readings that counted (after `grace`).
        public let readings: Int
        /// The share of them the pet was petted for.
        public let petted: Double

        public var passed: Bool {
            guard readings > 0 else { return false }
            return step.hand == .on ? petted >= 0.8 : petted <= 0.1
        }
    }

    public struct Result: Equatable, Sendable {
        public let steps: [StepResult]
        /// The room's light in lux, as the rules learned it in the first step.
        public let room: Double
        /// The middle reading under a hand, as a share of the room (a cupped
        /// hand let 3% through on the Mac the rules were tuned on).
        public let handShare: Double?
        /// The darkest reading while leaning in, as a share of the room
        /// (petting starts under `RoomThreshold.coverShare`).
        public let leanShare: Double?
        /// How often the reading changed: the sensor's real refresh rate,
        /// however often it's polled.
        public let updatesPerSecond: Double

        /// Under `RoomThreshold.darkestRoom` the dark counts as a hand, so
        /// the test can't tell anything apart.
        public var tooDark: Bool { room < RoomThreshold.darkestRoom }
        public var passed: Int { steps.filter(\.passed).count }
        public var allPassed: Bool { !tooDark && passed == steps.count }

        /// One line for Settings and the device report.
        public var summary: String {
            if tooDark { return "Too dark to test: turn on a light and try again." }
            var parts = ["\(passed) of \(steps.count) steps right", "room \(Int(room.rounded())) lux"]
            if let handShare { parts.append("a hand let \(percent(handShare)) through") }
            if let leanShare { parts.append("leaning in went down to \(percent(leanShare))") }
            parts.append(String(format: "%.1f updates a second", updatesPerSecond))
            return parts.joined(separator: ", ")
        }

        private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
    }

    /// Reads a recording, `(seconds from its start, lux)` per reading,
    /// through the petting rules. Negative lux are dropped reads.
    public static func grade(_ readings: [(seconds: Double, lux: Double)]) -> Result {
        var threshold = RoomThreshold()
        var counted = [Int](repeating: 0, count: steps.count)
        var petted = [Int](repeating: 0, count: steps.count)
        var room = 0.0
        var underHand: [Double] = []
        var leanLowest: Double?
        var changes = 0
        var last: Double?

        for (t, lux) in readings {
            _ = threshold.read(lux)
            guard lux >= 0 else { continue }
            if let last, lux != last { changes += 1 }
            last = lux
            guard let i = steps.firstIndex(where: { t >= $0.start && t < $0.end }) else { continue }
            if i == 0 { room = threshold.baseline ?? 0 }
            guard t >= steps[i].start + grace else { continue }
            counted[i] += 1
            if threshold.covered { petted[i] += 1 }
            switch steps[i].hand {
            case .on: underHand.append(lux)
            case .near: leanLowest = min(leanLowest ?? lux, lux)
            case .off: break
            }
        }

        let span = (readings.last?.seconds ?? 0) - (readings.first?.seconds ?? 0)
        let middle = underHand.sorted().dropFirst(underHand.count / 2).first
        return Result(
            steps: steps.indices.map { i in
                StepResult(step: steps[i], readings: counted[i],
                           petted: counted[i] > 0 ? Double(petted[i]) / Double(counted[i]) : 0)
            },
            room: room,
            handShare: room > 0 ? middle.map { $0 / room } : nil,
            leanShare: room > 0 ? leanLowest.map { $0 / room } : nil,
            updatesPerSecond: span > 0 ? Double(changes) / span : 0)
    }

    /// Reads a recorded trace file back and grades it.
    public static func grade(traceAt path: String) throws -> Result {
        let engine = try SensorEngine.openReplay(path: path, realtime: false)
        var readings: [(seconds: Double, lux: Double)] = []
        while let sample = engine.step() {
            readings.append((sample.timeMs / 1000, sample.lux))
        }
        return grade(readings)
    }
}
