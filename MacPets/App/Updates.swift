import AppKit
import Sparkle

/// Updates, through Sparkle: once a day (and on "Check for Updates…") the
/// app reads the site's appcast, and an update is only installed if its
/// EdDSA signature matches `SUPublicEDKey` in Info.plist and it's signed by
/// the same developer.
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

    /// This build updates itself.
    var isEnabled: Bool { controller != nil }

    /// "0.3", as people see it.
    var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
    }

    /// The daily check; on unless turned off in Settings.
    var checksAutomatically: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }

    func start() {
        guard controller == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") is String else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil,
                                                      userDriverDelegate: self)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    func check() {
        // A menu bar app isn't frontmost; Sparkle's window should be.
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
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
