import Foundation

/// Carries data over from when the app was called NotchPet: the Application
/// Support folder and the settings domain both had the old name. Runs once at
/// launch, before anything reads either; after the first run it does nothing.
public enum LegacyData {
    /// The bundled app's old settings domain, and the one `swift run` used.
    static let oldBundleID = "com.connortan.notchpet"
    static let oldExecutable = "NotchPet"
    /// Set once settings have been copied, so a later reset isn't undone.
    static let migratedKey = "migratedFromNotchPet"

    public static func migrate() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        moveSupportFolder(in: support)
        let oldDomain = Bundle.main.bundleIdentifier == nil ? oldExecutable : oldBundleID
        copySettings(from: UserDefaults.standard.persistentDomain(forName: oldDomain), into: .standard)
    }

    /// Renames `<support>/NotchPet` to `<support>/MacPets`, unless there is
    /// no old folder or the new one already exists.
    static func moveSupportFolder(in support: URL, fileManager: FileManager = .default) {
        let old = support.appendingPathComponent(oldExecutable, isDirectory: true)
        let new = support.appendingPathComponent("MacPets", isDirectory: true)
        guard fileManager.fileExists(atPath: old.path), !fileManager.fileExists(atPath: new.path) else { return }
        try? fileManager.moveItem(at: old, to: new)
    }

    /// Copies every old setting into `defaults` the first time it runs.
    static func copySettings(from old: [String: Any]?, into defaults: UserDefaults) {
        guard !defaults.bool(forKey: migratedKey) else { return }
        for (key, value) in old ?? [:] {
            defaults.set(value, forKey: key)
        }
        defaults.set(true, forKey: migratedKey)
    }
}
