import Foundation

/// One frame of the pet: how to squash, tilt and lift the cut-out photo.
/// Scales are about the pet's feet (bottom centre), so it breathes and
/// stretches like it is standing on something.
public struct PetPose: Equatable {
    public var scaleX: Double = 1
    public var scaleY: Double = 1
    /// Degrees, positive clockwise.
    public var rotation: Double = 0
    /// Points, positive up.
    public var lift: Double = 0
    public var opacity: Double = 1

    public init(scaleX: Double = 1, scaleY: Double = 1, rotation: Double = 0,
                lift: Double = 0, opacity: Double = 1) {
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.rotation = rotation
        self.lift = lift
        self.opacity = opacity
    }
}

/// Procedural animation: a pure function of the activity and the clock, so a
/// still photo gets a body without any per-pet rigging, and any frame can be
/// reproduced in a test.
public enum PetAnimator {
    /// - Parameters:
    ///   - time: seconds on any steady clock.
    ///   - since: seconds on the same clock when the activity began, for
    ///     easing in and out of it.
    ///   - gloom: `Mood.gloom`; a lonely pet slumps, breathes slowly and
    ///     stops hopping, whatever it is doing.
    public static func pose(_ activity: Mood.Activity, time t: Double, since: Double,
                            gloom: Double = 0) -> PetPose {
        let age = max(0, t - since)
        let g = min(1, max(0, gloom))
        switch activity {
        case .awake:
            return awake(t, gloom: g)

        case .petted:
            // Leaning up into the hand: taller and narrower, a quick happy
            // wiggle, eased in so the change of posture reads as a response.
            let ease = smooth(min(1, age / 0.3))
            let nuzzle = sin(2 * .pi * t / 0.9)
            let wiggle = sin(2 * .pi * t / 0.55)
            let base = awake(t, gloom: g)
            return PetPose(scaleX: mix(base.scaleX, 0.965 - 0.01 * nuzzle, ease),
                           scaleY: mix(base.scaleY, 1.055 + 0.02 * nuzzle, ease),
                           rotation: mix(base.rotation, 5 * wiggle, ease),
                           lift: mix(base.lift, 2, ease))

        case .glowing:
            // Little bounces that die away over the afterglow.
            let fade = max(0, 1 - age / Mood.afterglow)
            let bounce = abs(sin(2 * .pi * t / 0.7))
            let base = awake(t, gloom: g)
            return PetPose(scaleX: base.scaleX + 0.02 * fade * (1 - bounce),
                           scaleY: base.scaleY - 0.03 * fade * (1 - bounce),
                           rotation: base.rotation + 2.5 * fade * sin(2 * .pi * t / 1.4),
                           lift: base.lift + 5 * fade * bounce)

        case .sleepy:
            // Curled up: lower, slow deep breaths, slightly dimmed, eased in.
            let ease = smooth(min(1, age / 1.5))
            let breath = sin(2 * .pi * t / 5)
            let base = awake(t, gloom: g)
            return PetPose(scaleX: mix(base.scaleX, 1.03 - 0.008 * breath, ease),
                           scaleY: mix(base.scaleY, 0.93 + 0.025 * breath, ease),
                           rotation: mix(base.rotation, -3, ease),
                           lift: mix(base.lift, 0, ease),
                           opacity: mix(1, 0.9, ease))
        }
    }

    /// Idle: breathing, a slow sway, a blink-like squash every few seconds
    /// and a hop at an irregular moment roughly every nine. With `gloom` it
    /// slumps and hangs its head, breathes slower and shallower, sways less
    /// and the hops fade out.
    static func awake(_ t: Double, gloom g: Double = 0) -> PetPose {
        let breath = sin(2 * .pi * t / (3.2 + 2.2 * g))
        var pose = PetPose(scaleX: 1 - 0.006 * breath + 0.025 * g,
                           scaleY: 1 + (0.018 - 0.008 * g) * breath - 0.06 * g,
                           rotation: (1.5 - g) * sin(2 * .pi * t / 7.3) - 4 * g)

        // Blink: a 0.14 s dip every 4.7 s.
        let blink = t.truncatingRemainder(dividingBy: 4.7)
        if blink < 0.14 {
            let k = sin(.pi * blink / 0.14)
            pose.scaleY -= 0.035 * k
            pose.scaleX += 0.012 * k
        }

        // Hop: once per 9 s window, at a pseudo-random offset within it.
        let window = 9.0, hopLength = 0.55
        let n = (t / window).rounded(.down)
        let start = n * window + hash(n) * (window - hopLength)
        let p = (t - start) / hopLength
        if p >= 0, p < 1 {
            // Crouch, leap, land: squash at both ends, stretch in the air.
            let air = sin(.pi * p) * (1 - g)
            pose.lift += 9 * air
            let squash = (p < 0.15 ? sin(.pi * p / 0.15) : (p > 0.85 ? sin(.pi * (1 - p) / 0.15) : 0)) * (1 - g)
            pose.scaleY += 0.05 * air - 0.07 * squash
            pose.scaleX += 0.05 * squash - 0.02 * air
        }
        return pose
    }

    /// A stable pseudo-random number in [0, 1) for a window index.
    static func hash(_ n: Double) -> Double {
        let x = sin(n * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    static func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
}
