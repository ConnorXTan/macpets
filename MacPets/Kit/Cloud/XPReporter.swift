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
/// through again. The one exception is a report the server turns away as
/// too soon after the last (`too_soon`): it counted nothing and kept its
/// clock, so those seconds simply go with the next report.
@MainActor
public final class XPReporter: ObservableObject {
    /// The longest a report waits while petting goes on; the server credits
    /// at most this many seconds per report.
    public static let interval: TimeInterval = 60
    /// The shortest gap between reports. The server refuses reports under
    /// 5 s apart (`too_soon`); this leaves room for network delays.
    public static let minGap: TimeInterval = 10
    /// The longest gap between ticks still counted, so a Mac waking from
    /// sleep doesn't count the nap as petting.
    static let maxTickGap: TimeInterval = 0.5
    /// The server's streak rules: five minutes of petting (`fullUntil`) earn
    /// in full, then `afkRate` until the hand lifts; this long without petting
    /// between two reports (a lifted hand) is a break, and the next petting
    /// starts a fresh five minutes. A report crossing the line is split there.
    static let streakGap: TimeInterval = 3
    static let fullUntil: TimeInterval = 300
    static let afkRate = 0.1

    /// What the last report earned, one row per pet.
    @Published public private(set) var latest: [PettingResult] = []
    /// XP earned by each pet on screen that the server hasn't confirmed yet.
    /// In whole points, so views redraw once a point rather than ten times a
    /// second.
    @Published public private(set) var liveXP: Double = 0
    /// Five minutes of petting without a break: XP comes at `afkRate` until
    /// the hand lifts for `streakGap` (the server's rule, mirrored for the UI).
    @Published public private(set) var afk = false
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
    /// The streak as the server counted it at the last report.
    private var streak: TimeInterval = 0
    /// Time since the last report not spent petting, which is what the
    /// server measures a break by. Unknown at launch, so a new streak.
    private var idle: TimeInterval = .infinity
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
        if let last = lastTick {
            let gap = max(0, now.timeIntervalSince(last))
            if petted {
                let dt = min(Self.maxTickGap, gap)
                if countingSince == nil { countingSince = last }
                pettedSeconds += dt
                // A nap with a hand on the sensor is time without petting.
                idle += gap - dt
                guess(dt)
            } else {
                idle += gap
            }
        }

        let afk = streakSoFar + pettedSeconds > Self.fullUntil
        if afk != self.afk { self.afk = afk }

        guard pettedSeconds >= 1 else { return }
        // Long petting goes out every `interval`; the rest once the hand
        // lifts, but never sooner than `minGap` after the last report.
        let counting = countingSince.map { now.timeIntervalSince($0) } ?? 0
        let sinceSent = lastSent.map { now.timeIntervalSince($0) } ?? .infinity
        if (petted && counting >= Self.interval) || (!petted && sinceSent >= Self.minGap) {
            report(now: now, petted: petted)
        }
    }

    /// The streak the next report will count towards: the one from the last
    /// report, unless there's been a break since.
    private var streakSoFar: TimeInterval {
        idle >= Self.streakGap ? 0 : streak
    }

    /// Live XP for the `dt` petted seconds just counted, at the server's rate
    /// for where they fall in the streak.
    private func guess(_ dt: TimeInterval) {
        guard guessing, !petIDs().isEmpty else { return }
        let end = streakSoFar + pettedSeconds
        let xp = Self.xp(from: end - dt, to: end)
        guessed += xp
        publishLive(guessed + guessedInFlight)
        // The same hair of slack as `publishLive`: a tenth a second, summed
        // tick by tick, lands just under each whole point.
        let before = Int(earned + 1e-6)
        earned += xp
        let after = Int(earned + 1e-6)
        if after > before { onGain?(after - before) }
    }

    /// The server's XP for streak seconds `start` to `end`: 1 per second up
    /// to `fullUntil`, `afkRate` beyond.
    static func xp(from start: TimeInterval, to end: TimeInterval) -> Double {
        func overlap(_ low: TimeInterval, _ high: TimeInterval) -> TimeInterval {
            max(0, min(end, high) - max(start, low))
        }
        return overlap(0, fullUntil) + afkRate * overlap(fullUntil, .infinity)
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
            publishLive(guessedInFlight)
            return
        }
        // The server's streak after this report, kept in case it's refused.
        let before = (streak: streak, idle: idle)
        streak = streakSoFar + Double(seconds)
        idle = 0
        guessedInFlight += guess
        sent += 1
        let number = sent
        inFlight = Task { [weak self, backend] in
            let outcome: Result<[PettingResult], CloudError>
            do {
                outcome = .success(try await backend.reportPetting(petIDs: ids, seconds: seconds))
            } catch {
                outcome = .failure(CloudError.from(error))
            }
            self?.settle(guess, outcome, number: number, seconds: seconds, before: before)
        }
    }

    /// A report came back (or failed): its guess gives way to the server's
    /// number, or to nothing.
    private func settle(_ guess: Double, _ outcome: Result<[PettingResult], CloudError>, number: Int, seconds: Int,
                        before: (streak: TimeInterval, idle: TimeInterval)) {
        guessedInFlight = max(0, guessedInFlight - guess)
        switch outcome {
        case .success(let results):
            // Seconds that earned nothing: the day's cap is reached.
            guessing = !(seconds >= 8 && results.allSatisfy { $0.xpGained == 0 })
            if number > shown {
                shown = number
                latest = results
                onReport?(results)
            }
        case .failure(.tooSoon):
            // Counted nothing and the server's clock didn't move: the seconds
            // and their guess wait for the next report.
            pettedSeconds += Double(seconds)
            guessed += guess
            if number == sent {
                streak = before.streak
                idle = before.idle + idle
            }
        case .failure:
            // Offline, or refused: this petting earns nothing.
            guessing = false
        }
        if !guessing { guessed = 0 }
        publishLive(guessed + guessedInFlight)
    }

    /// `value` in whole points, published only when that changes. (A hair
    /// of slack: ten 0.1 s ticks can sum to 0.999… of a point.)
    private func publishLive(_ value: Double) {
        let whole = (value + 1e-6).rounded(.down)
        if whole != liveXP { liveXP = whole }
    }

    private func reset() {
        pettedSeconds = 0
        lastSent = nil
        countingSince = nil
        lastTick = nil
        streak = 0
        idle = .infinity
        guessed = 0
        guessedInFlight = 0
        guessing = true
        liveXP = 0
        afk = false
    }
}
