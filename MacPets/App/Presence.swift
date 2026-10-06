import AppKit

/// Whether anyone could be at the Mac: not while the screen is locked, the
/// display is asleep, or the screensaver is running. Petting then earns no
/// XP; the pet itself carries on as usual.
@MainActor
final class Presence {
    private(set) var isAway = false

    private var locked = false
    private var displayAsleep = false
    private var screensaver = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func start() {
        guard observers.isEmpty else { return }
        locked = Self.screenIsLocked()
        update()
        let distributed = DistributedNotificationCenter.default()
        watch(distributed, "com.apple.screenIsLocked") { $0.locked = true }
        watch(distributed, "com.apple.screenIsUnlocked") { $0.locked = false }
        watch(distributed, "com.apple.screensaver.didstart") { $0.screensaver = true }
        watch(distributed, "com.apple.screensaver.didstop") { $0.screensaver = false }
        let workspace = NSWorkspace.shared.notificationCenter
        watch(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.displayAsleep = true }
        watch(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { $0.displayAsleep = false }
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

    /// Locked right now, for a launch behind the lock screen.
    private static func screenIsLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
