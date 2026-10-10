import Foundation

/// The "+1"s that pop out around the pet as it earns XP: little pastel
/// numbers with a sparkle, each popping up somewhere around the pet's
/// outline, then drifting outward and up as it fades. Like `Floaters`, kept
/// as spawn times, so a frame is a pure function of the clock.
public struct XPBursts: Equatable {
    public struct Burst: Equatable {
        public var born: Double
        public var points: Int
        /// Where around the pet, in radians from its right side, counter-clockwise.
        public var angle: Double
        /// Which pastel, an index below `tints`.
        public var tint: Int
    }

    /// One burst as drawn at a moment, relative to the pet's centre, in
    /// points (y up).
    public struct Frame: Equatable {
        public var points: Int
        public var x: Double
        public var y: Double
        public var opacity: Double
        public var scale: Double
        /// Degrees either way, a little wobble that settles.
        public var rotation: Double
        public var tint: Int
        /// 0…1: how bright the sparkle beside the number is.
        public var twinkle: Double
    }

    public static let lifetime = 1.5
    public static let maxBursts = 16
    public static let tints = 6
    /// The arc they appear on: from a little below the pet's right side,
    /// over the top, to a little below its left.
    static let arc = (from: -0.35, to: Double.pi + 0.35)

    public private(set) var bursts: [Burst] = []
    private var count = 0

    public init() {}

    /// A burst of `points` born at `t`; finished ones are dropped.
    public mutating func add(_ points: Int, at t: Double) {
        bursts.removeAll { t - $0.born > Self.lifetime || t < $0.born }
        count += 1
        // Golden-ratio steps spread them evenly round the arc, so two in a
        // row never land in the same spot.
        let along = (Double(count) * 0.618_034).truncatingRemainder(dividingBy: 1)
        let angle = Self.arc.from + along * (Self.arc.to - Self.arc.from)
        bursts.append(Burst(born: t, points: points, angle: angle, tint: count % Self.tints))
        if bursts.count > Self.maxBursts { bursts.removeFirst(bursts.count - Self.maxBursts) }
    }

    /// Where each burst is at time `t`, around a pet `width` × `height`
    /// points.
    /// Whether any "+1" is still showing at `t`.
    public func showing(at t: Double) -> Bool {
        bursts.contains { t >= $0.born && t - $0.born <= Self.lifetime }
    }

    public func frames(at t: Double, width: Double, height: Double) -> [Frame] {
        bursts.compactMap { b in
            let age = t - b.born
            guard age >= 0, age <= Self.lifetime else { return nil }
            let k = age / Self.lifetime
            let drift = 1 - pow(1 - k, 3) // fast at first, then floating
            let rx = width / 2 + 8, ry = height / 2 + 6
            let fadeOut = k < 0.6 ? 1 : 1 - (k - 0.6) / 0.4
            return Frame(points: b.points,
                         x: cos(b.angle) * (rx + 14 * drift),
                         y: sin(b.angle) * (ry + 14 * drift) + 16 * drift,
                         opacity: min(1, age / 0.08) * fadeOut,
                         scale: Self.pop(age),
                         rotation: 9 * sin(age * 7 + b.angle * 3) * (1 - k),
                         tint: b.tint,
                         twinkle: 0.5 + 0.5 * sin(age * 14 + b.angle))
        }
    }

    /// Pops in with a bounce: 0 to 1.25 in 0.12 s, then settles at 1 by 0.3 s.
    static func pop(_ age: Double) -> Double {
        if age < 0.12 { return 1.25 * age / 0.12 }
        if age < 0.3 { return 1.25 - 0.25 * (age - 0.12) / 0.18 }
        return 1
    }
}
