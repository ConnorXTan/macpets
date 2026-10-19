import AppKit
import IOKit

/// Whether anyone could be at the Mac: not while the screen is locked, the
/// display is asleep, or the screensaver is running. Petting then earns no
/// XP; the pet itself carries on as usual.
///
/// Also says when the Mac wakes (the system, or the display: a closed lid
/// is both), so the light sensor can learn the room again, and when the lid
/// shuts with the Mac awake on another display, since the sensor in the lid
/// then sees only the dark.
@MainActor
final class Presence {
    private(set) var isAway = false
    /// The lid is shut and the Mac is still awake (clamshell, on an external
    /// display). Always false on a Mac without a lid.
    private(set) var lidClosed = false
    /// Called on the main actor when the Mac or its display wakes.
    var onWake: (() -> Void)?
    /// Called on the main actor when the lid opens or shuts.
    var onLid: (() -> Void)?

    private var locked = false
    private var displayAsleep = false
    private var screensaver = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func start() {
        guard observers.isEmpty else { return }
        locked = Self.screenIsLocked()
        lidClosed = Self.lidIsClosed()
        update()
        let distributed = DistributedNotificationCenter.default()
        watch(distributed, "com.apple.screenIsLocked") { $0.locked = true }
        watch(distributed, "com.apple.screenIsUnlocked") { $0.locked = false }
        watch(distributed, "com.apple.screensaver.didstart") { $0.screensaver = true }
        watch(distributed, "com.apple.screensaver.didstop") { $0.screensaver = false }
        let workspace = NSWorkspace.shared.notificationCenter
        watch(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.displayAsleep = true }
        watch(workspace, NSWorkspace.screensDidWakeNotification.rawValue) {
            $0.displayAsleep = false
            $0.onWake?()
        }
        watch(workspace, NSWorkspace.didWakeNotification.rawValue) {
            $0.onWake?()
            $0.checkLid()
        }
        // Shutting or opening the lid on an external display takes the
        // built-in screen away or brings it back. Looked at again a moment
        // later in case the flag lags the screens.
        watch(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification.rawValue) { presence in
            presence.checkLid()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak presence] in presence?.checkLid() }
        }
    }

    func stop() {
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
    }

    private func watch(_ center: NotificationCenter, _ name: String, _ change: @escaping (Presence) -> Void) {
        let observer = center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                change(self)
                self.update()
            }
        }
        observers.append((center, observer))
    }

    private func update() {
        isAway = locked || displayAsleep || screensaver
    }

    private func checkLid() {
        let closed = Self.lidIsClosed()
        guard closed != lidClosed else { return }
        lidClosed = closed
        onLid?()
    }

    /// The clamshell flag on the power manager; a Mac without a lid has none.
    private static func lidIsClosed() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return state?.takeRetainedValue() as? Bool ?? false
    }

    /// Locked right now, for a launch behind the lock screen.
    private static func screenIsLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
