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

/// The petting hand drawn over the pet: where it is on the pet's head and
/// how hard it is pressing, so the pet can squish under it.
public struct HandPose: Equatable {
    /// Across the head, as a fraction of the pet's width from its centre.
    public var x: Double
    /// 0 lifted clear, 1 pressing into the fur.
    public var press: Double
    /// 0 out of sight above (in the notch), 1 down on the pet's head.
    public var reach: Double
    /// Degrees, positive clockwise: the wrist trails the stroke.
    public var rotation: Double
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
    ///   - still: the pet only moves while petted and in the afterglow;
    ///     idle or asleep it stands frozen (still slumped if gloomy).
    public static func pose(_ activity: Mood.Activity, time t: Double, since: Double,
                            gloom: Double = 0, still: Bool = false) -> PetPose {
        let age = max(0, t - since)
        let g = min(1, max(0, gloom))
        let awake = { (t: Double, g: Double) in still ? rest(gloom: g) : Self.awake(t, gloom: g) }
        switch activity {
        case .awake:
            return awake(t, g)

        case .petted:
            // Leaning up into the hand between strokes, squished down under
            // each one and springing back, tilting with the stroke. Eased in
            // so the change of posture reads as a response.
            let ease = smooth(min(1, age / 0.3))
            let stroke = strokePress(age)
            let press = stroke.press * ease
            let base = awake(t, g)
            return PetPose(scaleX: mix(base.scaleX, 0.97 + 0.07 * press, ease),
                           scaleY: mix(base.scaleY, 1.05 - 0.12 * press, ease),
                           rotation: mix(base.rotation, 4 * stroke.glide, ease),
                           lift: mix(base.lift, 2 - 2 * press, ease))

        case .glowing:
            // Little bounces that die away over the afterglow.
            let fade = max(0, 1 - age / Mood.afterglow)
            let bounce = abs(sin(2 * .pi * t / 0.7))
            let base = awake(t, g)
            return PetPose(scaleX: base.scaleX + 0.02 * fade * (1 - bounce),
                           scaleY: base.scaleY - 0.03 * fade * (1 - bounce),
                           rotation: base.rotation + 2.5 * fade * sin(2 * .pi * t / 1.4),
                           lift: base.lift + 5 * fade * bounce)

        case .sleepy where still:
            return awake(t, g)

        case .sleepy:
            // Curled up: lower, slow deep breaths, slightly dimmed, eased in.
            let ease = smooth(min(1, age / 1.5))
            let breath = sin(2 * .pi * t / 5)
            let base = awake(t, g)
            return PetPose(scaleX: mix(base.scaleX, 1.03 - 0.008 * breath, ease),
                           scaleY: mix(base.scaleY, 0.93 + 0.025 * breath, ease),
                           rotation: mix(base.rotation, -3, ease),
                           lift: mix(base.lift, 0, ease),
                           opacity: mix(1, 0.9, ease))
        }
    }

    /// How long one stroke of the petting hand takes, there and back.
    public static let strokePeriod = 1.3
    /// How long the hand takes to come down from the notch, or go back up.
    public static let handReach = 0.35

    /// The petting hand while petted, and lifting away at the start of the
    /// afterglow; nil when nobody is petting. `since` is when the activity
    /// began, on the same clock as `time`.
    public static func hand(_ activity: Mood.Activity, time t: Double, since: Double) -> HandPose? {
        let age = max(0, t - since)
        switch activity {
        case .petted:
            let stroke = strokePress(age)
            let reach = smooth(min(1, age / handReach))
            return HandPose(x: 0.2 * stroke.glide, press: stroke.press * reach, reach: reach,
                            rotation: 6 * stroke.glide)
        case .glowing where age < handReach:
            return HandPose(x: 0, press: 0, reach: 1 - smooth(age / handReach), rotation: 0)
        default:
            return nil
        }
    }

    /// One stroke: press down at the back of the head and glide forward
    /// (the first 60%), then lift and slide back. `glide` runs -1 to 1 along
    /// the head, `press` 0 to 1.
    static func strokePress(_ age: Double) -> (glide: Double, press: Double) {
        let p = (age / strokePeriod).truncatingRemainder(dividingBy: 1)
        if p < 0.6 {
            let k = p / 0.6
            return (-1 + 2 * smooth(k), sin(.pi * k))
        }
        let k = (p - 0.6) / 0.4
        return (1 - 2 * smooth(k), 0)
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
        let n = (t / hopWindow).rounded(.down)
        let start = hopStart(n)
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

    /// Idle hops: one in each `hopWindow` seconds, `hopLength` long.
    static let hopWindow = 9.0
    static let hopLength = 0.55

    /// When the hop in window `n` starts.
    static func hopStart(_ n: Double) -> Double {
        n * hopWindow + hash(n) * (hopWindow - hopLength)
    }

    /// Whether an idle hop is under way at `t`, or starts within `ahead`
    /// seconds. A pet slumped by gloom barely hops, so it doesn't count.
    public static func hops(at t: Double, ahead: Double = 0.25, gloom: Double = 0) -> Bool {
        guard gloom < 0.9 else { return false }
        let n = (t / hopWindow).rounded(.down)
        return [n, n + 1].contains { t + ahead >= hopStart($0) && t <= hopStart($0) + hopLength }
    }

    /// Standing perfectly still, slumped by `gloom`: `awake` with its
    /// motion taken out.
    static func rest(gloom g: Double) -> PetPose {
        PetPose(scaleX: 1 + 0.025 * g, scaleY: 1 - 0.06 * g, rotation: -4 * g)
    }

    /// A stable pseudo-random number in [0, 1) for a window index.
    static func hash(_ n: Double) -> Double {
        let x = sin(n * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    static func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
}
