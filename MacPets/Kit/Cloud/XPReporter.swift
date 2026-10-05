import Foundation

/// Turns petting into XP. Fed by the app's 10 Hz tick, it counts the
/// seconds the pet was petted and once a minute sends them to the server
/// (`report_petting`) for the pets on screen, which works out the XP itself.
///
/// Seconds go out once or not at all: a report that fails (offline, or the
/// server says no) loses its seconds rather than saving them for later, so
/// petting offline earns nothing. A minute without petting sends nothing.
@MainActor
public final class XPReporter: ObservableObject {
    /// Seconds between reports; the server credits at most this many per report.
    public static let interval: TimeInterval = 60
    /// The longest gap between ticks still counted, so a Mac waking from
    /// sleep doesn't count the nap as petting.
    static let maxTickGap: TimeInterval = 0.5

    /// What the last report earned, one row per pet.
    @Published public private(set) var latest: [PettingResult] = []
    /// Called with each report's results.
    public var onReport: (([PettingResult]) -> Void)?
    /// Off while signed out: nothing is counted or sent.
    public var isEnabled = true {
        didSet { if !isEnabled { reset() } }
    }

    private let backend: CloudBackend
    /// The server ids of the pets on screen.
    private let petIDs: () -> [UUID]
    /// Petted seconds this window, not yet sent.
    private(set) var pettedSeconds: TimeInterval = 0
    private var windowStart: Date?
    private var lastTick: Date?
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
        let start = windowStart ?? now
        windowStart = start
        if petted, let last = lastTick {
            pettedSeconds += min(Self.maxTickGap, max(0, now.timeIntervalSince(last)))
        }
        if now.timeIntervalSince(start) >= Self.interval {
            report()
            windowStart = now
        }
    }

    /// Sends this window's petted seconds, if there were any, and starts
    /// the next window at zero whatever happens to them.
    private func report() {
        let seconds = min(Int(Self.interval), Int(pettedSeconds.rounded()))
        pettedSeconds = 0
        let ids = petIDs()
        guard seconds > 0, !ids.isEmpty else { return }
        sent += 1
        let number = sent
        inFlight = Task { [weak self, backend] in
            guard let results = try? await backend.reportPetting(petIDs: ids, seconds: seconds) else { return }
            self?.show(results, number: number)
        }
    }

    private func show(_ results: [PettingResult], number: Int) {
        guard number > shown else { return }
        shown = number
        latest = results
        onReport?(results)
    }

    private func reset() {
        pettedSeconds = 0
        windowStart = nil
        lastTick = nil
    }
}
