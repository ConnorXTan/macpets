import AppKit
import Sparkle

/// Updates, through Sparkle: once a day (and on "Check for Updates…") the
/// app reads the site's appcast, and an update is only installed if its
/// EdDSA signature matches `SUPublicEDKey` in Info.plist and it's signed by
/// the same developer.
///
/// A new version shouldn't wait a day to be seen, so on launch, on waking and
/// every `watchInterval` a quiet probe reads the appcast too, and the
/// first time it finds a build it hasn't announced, the update window opens
/// as if "Check for Updates…" was chosen. Only once per build: "Remind Me
/// Later" still means Sparkle's daily reminder, and a skipped version is
/// never found. Off when automatic checks are off.
///
/// Only builds with `SUFeedURL` update, which `make release` adds: a
/// development or cloud build never replaces itself with the public one.
@MainActor
final class Updates: NSObject, ObservableObject {
    /// For views drawn without a running app (the demo renderer): never
    /// updates.
    static let off = Updates()

    /// Nil in builds that don't update.
    private var controller: SPUStandardUpdaterController?
    /// False while a check or an install is under way.
    @Published private(set) var canCheck = false

    /// How often the probe reads the appcast while the Mac stays awake. Every
    /// copy of the app asks the site, so this is most of the site's traffic:
    /// every 5 minutes (0.7 to 0.13) was about 3,600 requests per Mac a month,
    /// and Vercel's free plan stops at a million. Launch and wake still check.
    static let watchInterval: TimeInterval = 6 * 60 * 60
    /// The build the probe last opened the update window for.
    private static let announcedKey = "updates.announcedBuild"
    private var watch: Timer?
    private var wakeObserver: NSObjectProtocol?
    /// What the probe running now found, if anything.
    private var probed: String?

    /// This build updates itself.
    var isEnabled: Bool { controller != nil }

    /// "0.3", as people see it.
    var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
    }

    func start() {
        guard controller == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") is String else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self,
                                                      userDriverDelegate: self)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)

        // The first probe waits a little, clear of Sparkle's own check at launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.probe() }
        watch = Timer.scheduledTimer(withTimeInterval: Self.watchInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.probe() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.probe() }
        }
    }

    /// Reads the appcast without showing anything; `announce` follows if
    /// there's a build to announce.
    private func probe() {
        guard let updater = controller?.updater, updater.automaticallyChecksForUpdates,
              !updater.sessionInProgress else { return }
        probed = nil
        updater.checkForUpdateInformation()
    }

    /// The probe is done: opens the update window if it found a build that
    /// hasn't been announced yet.
    private func announce(attempt: Int = 0) {
        let defaults = UserDefaults.standard
        guard let build = probed, build != defaults.string(forKey: Self.announcedKey) else { return }
        if controller?.updater.sessionInProgress == true {
            // The probe's session hasn't quite closed; a check now would be ignored.
            guard attempt < 10 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.announce(attempt: attempt + 1) }
            return
        }
        probed = nil
        defaults.set(build, forKey: Self.announcedKey)
        check()
    }

    func check() {
        // A menu bar app isn't frontmost; Sparkle's window should be.
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
}

extension Updates: SPUUpdaterDelegate {
    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let build = item.versionString
        MainActor.assumeIsolated { probed = build }
    }

    nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                             error: (any Error)?) {
        guard updateCheck == .updateInformation else { return }
        // Sparkle's session ends after this returns; the window opens after it.
        DispatchQueue.main.async { [weak self] in self?.announce() }
    }
}

extension Updates: SPUStandardUserDriverDelegate {
    // The app has no Dock icon, so an update found by the daily check would
    // otherwise open behind whatever is in front. Sparkle still shows it;
    // this brings it forward.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                               forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        guard handleShowingUpdate, !state.userInitiated else { return }
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
    }
}
