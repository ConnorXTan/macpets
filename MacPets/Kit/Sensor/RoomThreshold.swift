import Foundation

/// "Petted" as a share of the room's light: under `coverShare` of it a hand
/// is on the notch, over `releaseShare` it has gone. The room is a running
/// estimate (`baseline`) that follows a brighter room quickly and a dimmer
/// one slowly, and stands still while a hand is there, so a hand never
/// teaches it that dark is normal. `debounce` readings in a row either side
/// make a change, so one odd reading can't.
///
/// `recalibrate` forgets the room, to learn it again from the next
/// readings: after the Mac wakes, the room may be nothing like it was.
///
/// A room under `darkestRoom` lux can't be told from a covered sensor (a
/// share of nothing is nothing), so rather than switch off, the dark counts
/// as a hand left on: after `settle` readings of it the pet is petted, and
/// AFK by the usual five minutes, until the room is over `lightAgain`. The
/// light going off in a lit room looks like a hand and counts as petting until
/// it comes back on; that's accepted.
///
/// After `afkAfter` (five minutes, when XP halves for AFK) a cover is looked
/// at again. A hand or tape lets almost nothing through (a cupped hand let 3%
/// of an 85 lux room through, measured 2026-10-07), so anything under
/// `afkShare` of the room is still a hand, someone AFK. Anything between that
/// and `releaseShare` held for `settle` readings is the room grown darker
/// under a pet that was never a hand (dusk, a lean in a dim room): the room
/// is learned again there and the pet let go, unless what it learned is too
/// dark to feel a hand in: then it stays petted, AFK, as in any dark room.
public struct RoomThreshold {
    public static let coverShare = 0.20
    public static let releaseShare = 0.30
    public static let debounce = 3
    public static let darkestRoom = 10.0
    /// A dark room's pet lets go over this: the same gap as cover and release.
    public static let lightAgain = 15.0
    public static let afkShare = 0.10
    /// Five minutes of readings.
    public static let afkAfter = 3000
    /// Ten seconds of readings: long enough that a hand shifting doesn't count.
    public static let settle = 100
    /// How far each reading pulls the room estimate: up fast, down slowly
    /// (the sensor reads ten times a second).
    static let rise = 0.3
    static let fall = 0.02

    /// The room's light as last estimated; nil before the first reading.
    public private(set) var baseline: Double?
    public private(set) var covered = false
    private var streak = 0
    /// Readings since the cover edge.
    private var coveredFor = 0
    /// Readings in a row too bright for a hand, once `afkAfter` has passed.
    private var dimmed = 0

    public init() {}

    /// Petted because the room is too dark to feel a hand in, not by one.
    public var inTheDark: Bool { covered && (baseline ?? 0) < Self.darkestRoom }

    /// Forgets the room; the next reading starts it again. Returns
    /// `.uncover` if a hand was on, so whoever heard the cover hears it go.
    public mutating func recalibrate() -> SensorEngine.Event? {
        let wasCovered = covered
        baseline = nil
        let event = letGo()
        return wasCovered ? event : nil
    }

    /// The next reading; returns the edge it completes, if any. Negative
    /// readings (dropped reads) are ignored.
    public mutating func read(_ lux: Double) -> SensorEngine.Event? {
        guard lux >= 0 else { return nil }
        guard let room = baseline else {
            baseline = lux
            return nil
        }
        // No room light to take a share of: the dark itself is the pet.
        let dim = room < Self.darkestRoom
        if covered {
            coveredFor += 1
            streak = lux > (dim ? Self.lightAgain : Self.releaseShare * room) ? streak + 1 : 0
            if streak >= Self.debounce { return letGo() }
            guard coveredFor >= Self.afkAfter, !dim else { return nil }
            dimmed = lux >= Self.afkShare * room ? dimmed + 1 : 0
            guard dimmed >= Self.settle else { return nil }
            baseline = lux
            return lux < Self.darkestRoom ? nil : letGo()
        }
        let dark = lux < (dim ? Self.darkestRoom : Self.coverShare * room)
        if !dark {
            // The room, as it is now; readings on their way under the line don't count.
            baseline = room + (lux - room) * (lux > room ? Self.rise : Self.fall)
        }
        streak = dark ? streak + 1 : 0
        // A dark room takes `settle` to count, so a sensor waking to nothing
        // for a moment isn't a pet.
        guard streak >= (dim ? Self.settle : Self.debounce) else { return nil }
        streak = 0
        covered = true
        return .cover
    }

    private mutating func letGo() -> SensorEngine.Event {
        covered = false
        streak = 0
        coveredFor = 0
        dimmed = 0
        return .uncover
    }
}
