import Foundation

/// Turns petting into XP. Fed by the app's 10 Hz tick, it counts the
/// seconds the pet was petted and sends them to the server
/// (`report_petting`) for the pets on screen, which works out the XP itself:
/// when the hand lifts (at most every `minGap`), and every `interval` while
/// the petting goes on.
///
/// Meanwhile it guesses the XP live, by the server's own rules, so the
/// number climbs as you pet: `liveXP` is what's been earned but not yet
/// confirmed, and `onGain` fires for every whole point. A confirmed report
/// replaces the guess with the server's number.
///
/// Seconds go out once or not at all: a report that fails (offline, or the
/// server says no) loses its seconds rather than saving them for later, so
/// petting offline earns nothing, and the guess stops until a report gets
/// through again.
@MainActor
public final class XPReporter: ObservableObject {
    /// The longest a report waits while petting goes on; the server credits
    /// at most this many seconds per report.
    public static let interval: TimeInterval = 60
    /// The shortest gap between reports.
    public static let minGap: TimeInterval = 10
    /// The longest gap between ticks still counted, so a Mac waking from
    /// sleep doesn't count the nap as petting.
    static let maxTickGap: TimeInterval = 0.5
    /// The server's streak rules: a break this long ends a streak, and the
    /// XP per second drops after `fullUntil` and again after `halfUntil`.
    static let streakGap: TimeInterval = 90
    static let fullUntil: TimeInterval = 600
    static let halfUntil: TimeInterval = 1200

    /// What the last report earned, one row per pet.
    @Published public private(set) var latest: [PettingResult] = []
    /// XP earned by each pet on screen that the server hasn't confirmed yet.
    @Published public private(set) var liveXP: Double = 0
    /// Called with each report's results.
    public var onReport: (([PettingResult]) -> Void)?
    /// Called for each whole point of live XP, as it's earned.
    public var onGain: ((Int) -> Void)?
    /// Off while signed out: nothing is counted or sent.
    public var isEnabled = true {
        didSet { if !isEnabled { reset() } }
    }

    private let backend: CloudBackend
    /// The server ids of the pets on screen.
    private let petIDs: () -> [UUID]
    /// Petted seconds not yet sent.
    private(set) var pettedSeconds: TimeInterval = 0
    private var lastSent: Date?
    /// When the petting now being counted began, for the `interval` limit.
    private var countingSince: Date?
    private var lastTick: Date?
    /// Continuous petting so far, as the server will count it.
    private var streak: TimeInterval = 0
    private var lastPetted: Date?
    /// Live XP not yet sent, and the part already on its way.
    private var guessed: Double = 0
    private var guessedInFlight: Double = 0
    /// Every point guessed since launch, for `onGain`; never wound back.
    private var earned: Double = 0
    /// After a failed report, or once the daily cap stops the XP, nothing
    /// is guessed until a report earns something again.
    private var guessing = true
    /// Reports are numbered, so a slow one can't overwrite a newer one's XP.
    private var sent = 0
    private var shown = 0
    /// The report on its way, if any; tests wait on it.
    private(set) var inFlight: Task<Void, Never>?

    public init(backend: CloudBackend, petIDs: @escaping () -> [UUID]) {
        self.backend = backend
        self.petIDs = petIDs
    }

    /// One beat of the app's clock. `petted` is the same test that drives
    /// the mood: a hand on the sensor while the pet is shown, or the
    /// pointer stroking it.
    public func tick(petted: Bool, now: Date) {
        guard isEnabled else { return }
        defer { lastTick = now }
        if let last = lastPetted, now.timeIntervalSince(last) >= Self.streakGap { streak = 0 }
        if petted, let last = lastTick {
            let dt = min(Self.maxTickGap, max(0, now.timeIntervalSince(last)))
            if countingSince == nil { countingSince = last }
            pettedSeconds += dt
            streak += dt
            lastPetted = now
            guess(dt)
        }

        guard pettedSeconds >= 1 else { return }
        // Long petting goes out every `interval`; the rest once the hand
        // lifts, but never sooner than `minGap` after the last report.
        let counting = countingSince.map { now.timeIntervalSince($0) } ?? 0
        let sinceSent = lastSent.map { now.timeIntervalSince($0) } ?? .infinity
        if (petted && counting >= Self.interval) || (!petted && sinceSent >= Self.minGap) {
            report(now: now, petted: petted)
        }
    }

    /// Live XP for `dt` petted seconds, at the server's rate for the streak.
    private func guess(_ dt: TimeInterval) {
        guard guessing, !petIDs().isEmpty else { return }
        let factor = streak <= Self.fullUntil ? 1 : streak <= Self.halfUntil ? 0.5 : 0.25
        guessed += dt * factor
        liveXP = guessed + guessedInFlight
        let before = Int(earned)
        earned += dt * factor
        if Int(earned) > before { onGain?(Int(earned) - before) }
    }

    /// Sends the whole petted seconds so far, keeping the fraction for the
    /// next report.
    private func report(now: Date, petted: Bool) {
        // (A hair of slack: ten 0.1 s ticks can sum to 0.999… s.)
        let seconds = min(Int(Self.interval), Int(pettedSeconds + 1e-6))
        pettedSeconds = max(0, pettedSeconds - Double(seconds))
        lastSent = now
        countingSince = petted ? now : nil
        let ids = petIDs()
        let guess = guessed
        guessed = 0
        guard !ids.isEmpty else {
            liveXP = guessedInFlight
            return
        }
        guessedInFlight += guess
        sent += 1
        let number = sent
        inFlight = Task { [weak self, backend] in
            let results = try? await backend.reportPetting(petIDs: ids, seconds: seconds)
            self?.settle(guess, results: results, number: number, seconds: seconds)
        }
    }

    /// A report came back (or failed): its guess gives way to the server's
    /// number, or to nothing.
    private func settle(_ guess: Double, results: [PettingResult]?, number: Int, seconds: Int) {
        guessedInFlight = max(0, guessedInFlight - guess)
        if let results {
            // Seconds that earned nothing: the day's cap is reached.
            guessing = !(seconds >= 8 && results.allSatisfy { $0.xpGained == 0 })
            if number > shown {
                shown = number
                latest = results
                onReport?(results)
            }
        } else {
            // Offline, or refused: this petting earns nothing.
            guessing = false
        }
        if !guessing { guessed = 0 }
        liveXP = guessed + guessedInFlight
    }

    private func reset() {
        pettedSeconds = 0
        lastSent = nil
        countingSince = nil
        lastTick = nil
        streak = 0
        lastPetted = nil
        guessed = 0
        guessedInFlight = 0
        guessing = true
        liveXP = 0
    }
}
