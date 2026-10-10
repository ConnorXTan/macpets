import Foundation

/// How often the pet is drawn. Every frame costs energy, so only quick
/// motion (petting, the afterglow's bounces, hearts, "+1"s, a hop) gets the
/// full rate; breathing gets less, sleep less again, and a pet that isn't
/// moving at all (the still setting, idle) isn't redrawn.
public enum DrawRate: Equatable {
    case fast, idle, slow, stopped

    /// Seconds between frames (`stopped` draws when something changes).
    public var interval: Double {
        switch self {
        case .fast: return 1.0 / 60
        case .idle: return 1.0 / 24
        case .slow: return 1.0 / 12
        case .stopped: return 1
        }
    }

    /// The rate for `activity` at `t` on the drawing clock, given whether
    /// hearts or "+1"s are still in the air (`quickEffects`).
    public static func of(_ activity: Mood.Activity, at t: Double, gloom: Double, still: Bool,
                          quickEffects: Bool) -> DrawRate {
        if quickEffects { return .fast }
        switch activity {
        case .petted, .glowing:
            return .fast
        case .awake where still, .sleepy where still:
            // Frozen in place: nothing moves until it's petted.
            return .stopped
        case .awake:
            return PetAnimator.hops(at: t, gloom: gloom) ? .fast : .idle
        case .sleepy:
            // Slow breaths and drifting z's.
            return .slow
        }
    }
}
