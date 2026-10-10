import Foundation

/// The hearts that rise while the pet is petted and the z's that drift off
/// it while it sleeps. Kept as spawn times rather than live objects, so a
/// frame is a pure function of the clock and old ones simply age out.
public struct Floaters: Equatable {
    public enum Kind: Equatable {
        case heart
        case zee
    }

    public struct Particle: Equatable {
        public var kind: Kind
        public var born: Double
        /// Horizontal start, -1 (left edge of the pet) … 1 (right edge).
        public var x: Double
    }

    /// Where a particle is drawn in one frame, relative to the pet's top
    /// centre, in points (y up).
    public struct Frame: Equatable {
        public var kind: Kind
        public var x: Double
        public var y: Double
        public var opacity: Double
        public var scale: Double
    }

    public private(set) var particles: [Particle] = []
    private var lastSpawn: [Kind: Double] = [:]
    private var count = 0

    public static let maxParticles = 24

    public init() {}

    public static func lifetime(_ kind: Kind) -> Double {
        kind == .heart ? 1.6 : 2.6
    }

    public static func interval(_ kind: Kind) -> Double {
        kind == .heart ? 0.32 : 1.3
    }

    /// Spawns one `kind` if its interval has passed since the last, and
    /// drops particles that have finished. Call every frame with the
    /// kind the current activity wants (or nil).
    public mutating func tick(at t: Double, emitting kind: Kind?) {
        particles.removeAll { t - $0.born > Self.lifetime($0.kind) || t < $0.born }
        guard let kind else { return }
        if let last = lastSpawn[kind], t - last < Self.interval(kind), t >= last { return }
        lastSpawn[kind] = t
        count += 1
        // Hearts spread across the pet; z's leave from the upper right.
        let x = kind == .heart ? PetAnimator.hash(Double(count)) * 1.6 - 0.8
                               : 0.35 + 0.2 * PetAnimator.hash(Double(count))
        particles.append(Particle(kind: kind, born: t, x: x))
        if particles.count > Self.maxParticles { particles.removeFirst(particles.count - Self.maxParticles) }
    }

    /// Whether any `kind` is still in the air at `t`.
    public func has(_ kind: Kind, at t: Double) -> Bool {
        particles.contains { $0.kind == kind && t >= $0.born && t - $0.born <= Self.lifetime(kind) }
    }

    /// Positions for drawing at time `t`, for a pet `width` points wide.
    public func frames(at t: Double, width: Double) -> [Frame] {
        particles.compactMap { p in
            let age = t - p.born
            let life = Self.lifetime(p.kind)
            guard age >= 0, age <= life else { return nil }
            let k = age / life
            let fadeIn = min(1, age / 0.15)
            let opacity = fadeIn * (1 - k * k)
            switch p.kind {
            case .heart:
                return Frame(kind: .heart,
                             x: p.x * width / 2 + 6 * sin(age * 5 + p.x * 3),
                             y: 46 * k,
                             opacity: opacity,
                             scale: 0.6 + 0.5 * min(1, age / 0.3))
            case .zee:
                return Frame(kind: .zee,
                             x: p.x * width / 2 + 16 * k,
                             y: 30 * k,
                             opacity: opacity,
                             scale: 0.7 + 0.5 * k)
            }
        }
    }
}
