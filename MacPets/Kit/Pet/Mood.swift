import Foundation

/// How the pet feels, as plain numbers so it can be tested without a clock.
///
/// Happiness fills while the pet is being petted and drains slowly while it
/// is not, so a pet ignored all afternoon is visibly glum by evening but one
/// good scratch brings it back. Time only moves forward through `advance`,
/// which the app calls from its tick and tests call with made-up dates.
public struct Mood: Codable, Equatable {
    /// What the pet is doing right now, which picks its animation.
    public enum Activity: String, Equatable {
        /// A hand (or the pointer) is on it.
        case petted
        /// Just after a pet: a few seconds of happy bouncing.
        case glowing
        /// Awake and idle: breathing, swaying, the odd hop.
        case awake
        /// Nobody has touched it in a while.
        case sleepy
    }

    /// 0 (miserable) to 1 (couldn't be happier).
    public private(set) var happiness: Double
    /// When a pet last ended, or nil if never.
    public private(set) var lastPetted: Date?
    /// When the current pet started, or nil if nobody is petting it.
    public private(set) var pettingSince: Date?
    /// The last time `advance` ran; the next call accrues from here.
    public private(set) var updated: Date

    /// A full bar takes about 12 s of continuous petting from empty.
    public static let fillPerSecond = 1.0 / 12
    /// Half a bar a day, roughly: noticeable over hours, never sudden.
    public static let drainPerHour = 0.02
    /// How long the happy bounce lasts after the hand lifts.
    public static let afterglow: TimeInterval = 4
    /// How long without petting before the pet dozes off.
    public static let defaultSleepAfter: TimeInterval = 15 * 60

    public init(happiness: Double = 0.6, now: Date = Date()) {
        self.happiness = min(1, max(0, happiness))
        self.updated = now
    }

    public var isPetted: Bool { pettingSince != nil }

    /// Moves the clock to `now`, with `petting` saying whether a hand has
    /// been on the pet since the last call. Going backwards (a clock change)
    /// accrues nothing.
    public mutating func advance(to now: Date, petting: Bool) {
        let dt = max(0, now.timeIntervalSince(updated))
        if pettingSince != nil {
            happiness += dt * Self.fillPerSecond
        } else {
            happiness -= dt / 3600 * Self.drainPerHour
        }
        happiness = min(1, max(0, happiness))
        updated = now

        if petting, pettingSince == nil {
            pettingSince = now
        } else if !petting, pettingSince != nil {
            pettingSince = nil
            lastPetted = now
        }
    }

    /// Ends a pet at the last update without accruing anything, for a mood
    /// restored from disk after the app quit mid-stroke.
    public mutating func endPetting() {
        guard pettingSince != nil else { return }
        pettingSince = nil
        lastPetted = updated
    }

    public func activity(at now: Date, sleepAfter: TimeInterval = Mood.defaultSleepAfter,
                         awakeSince: Date? = nil) -> Activity {
        if pettingSince != nil { return .petted }
        if let last = lastPetted, now.timeIntervalSince(last) < Self.afterglow { return .glowing }
        // Anything that woke it (a pet, launch, the pointer) counts as recent.
        let recent = [lastPetted, awakeSince].compactMap { $0 }.max()
        if let recent, now.timeIntervalSince(recent) < sleepAfter { return .awake }
        if recent == nil { return .awake }
        return .sleepy
    }

    /// How glum the pet looks, 0 (not at all) to 1 (grey, slumped, gloom
    /// lines over its head). Only a really lonely pet shows it: it creeps in
    /// below `gloomStarts` and is complete by `gloomFull`, so a few seconds
    /// of petting visibly lifts it.
    public var gloom: Double {
        let k = (Self.gloomStarts - happiness) / (Self.gloomStarts - Self.gloomFull)
        return PetAnimator.smooth(min(1, max(0, k)))
    }

    public static let gloomStarts = 0.25
    public static let gloomFull = 0.08

    /// A word for the menu.
    public var label: String {
        switch happiness {
        case ..<0.2: return "lonely"
        case ..<0.45: return "a bit bored"
        case ..<0.75: return "content"
        case ..<0.95: return "happy"
        default: return "over the moon"
        }
    }
}
