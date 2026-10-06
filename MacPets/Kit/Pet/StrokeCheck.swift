import Foundation

/// Tells a hand stroking the pet with the pointer from a program doing it
/// (a mouse jiggler or a script). People never stroke the same length at
/// the same pace over and over, and never along a perfectly flat line; a
/// program does both. Fed the pointer while it's over the pet; a stroke ends
/// where the pointer turns back.
public struct StrokeCheck {
    /// Strokes compared; fewer than `minStrokes` is never called robotic.
    static let kept = 8
    static let minStrokes = 6
    /// Strokes older than this are forgotten.
    static let memory: TimeInterval = 60
    /// Lengths and paces this alike (standard deviation over mean) are a
    /// machine's.
    static let sameLength = 0.06
    static let samePace = 0.15
    /// A path that rises and falls less than this, stroke after stroke, is a
    /// machine's: a hand always wobbles.
    static let flat = 0.5
    /// How far the pointer must come back before it counts as turning.
    static let turnSlop = 1.0

    struct Stroke: Equatable {
        var length: Double
        var duration: Double
        var rise: Double
        var ended: Double
    }

    /// The pointer petting looks like a program's, not a hand's.
    public private(set) var isRobotic = false
    private(set) var strokes: [Stroke] = []

    // The stroke under way.
    private var start: (x: Double, t: Double)?
    private var far: (x: Double, t: Double) = (0, 0)
    private var direction = 0.0
    private var low = 0.0, high = 0.0

    public init() {}

    /// The pointer at (`x`, `y`) points at time `t` seconds, over the pet.
    public mutating func add(x: Double, y: Double, at t: Double) {
        guard let begun = start else {
            start = (x, t)
            far = (x, t)
            direction = 0
            (low, high) = (y, y)
            return
        }
        if direction == 0 {
            if abs(x - far.x) > Self.turnSlop {
                direction = x > far.x ? 1 : -1
                far = (x, t)
            }
        } else if (x - far.x) * direction > 0 {
            far = (x, t)
        } else if (far.x - x) * direction > Self.turnSlop {
            // Turned back: the stroke ran from its start to the far point.
            strokes.append(Stroke(length: abs(far.x - begun.x), duration: far.t - begun.t,
                                  rise: high - low, ended: far.t))
            start = far
            direction = -direction
            far = (x, t)
            (low, high) = (y, y)
            judge(now: t)
        }
        low = min(low, y)
        high = max(high, y)
    }

    /// The pointer left the pet: the stroke under way is dropped, the
    /// finished ones kept.
    public mutating func leave() {
        start = nil
    }

    private mutating func judge(now: Double) {
        strokes.removeAll { now - $0.ended > Self.memory }
        if strokes.count > Self.kept { strokes.removeFirst(strokes.count - Self.kept) }
        guard strokes.count >= Self.minStrokes else {
            isRobotic = false
            return
        }
        let alike = Self.spread(strokes.map(\.length)) < Self.sameLength
            && Self.spread(strokes.map(\.duration)) < Self.samePace
        let level = strokes.allSatisfy { $0.rise < Self.flat }
        isRobotic = alike || level
    }

    /// Standard deviation over mean; infinite for a mean of zero.
    static func spread(_ values: [Double]) -> Double {
        let mean = values.reduce(0, +) / Double(values.count)
        guard mean > 0 else { return .infinity }
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return variance.squareRoot() / mean
    }
}
