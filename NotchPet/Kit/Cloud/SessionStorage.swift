import Foundation
import Supabase

/// Where the signed-in session is kept between launches.
///
/// Release builds use the Keychain. A debug build is signed afresh every
/// time it's built, which the Keychain takes for a different app and so asks
/// for your password each launch; debug builds keep the session in a file
/// only you can read instead.
enum SessionStorage {
    static func makeDefault() -> any AuthLocalStorage {
        #if DEBUG
        FileSessionStorage(directory: FileSessionStorage.defaultDirectory)
        #else
        KeychainLocalStorage(service: "com.connortan.notchpet")
        #endif
    }
}

/// The session as files in one folder: the folder 0700, each file 0600.
struct FileSessionStorage: AuthLocalStorage {
    let directory: URL

    /// `~/Library/Application Support/NotchPet/session`, or
    /// `$NOTCHPET_SESSION_DIR` for development.
    static var defaultDirectory: URL {
        LibraryFolder.defaultDirectory("session", override: "NOTCHPET_SESSION_DIR")
    }

    func store(key: String, value: Data) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let file = url(for: key)
        try value.write(to: file, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    func retrieve(key: String) throws -> Data? {
        let file = url(for: key)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try Data(contentsOf: file)
    }

    func remove(key: String) throws {
        let file = url(for: key)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.removeItem(at: file)
    }

    /// One file per key, its name kept to safe characters.
    func url(for key: String) -> URL {
        let safe = String(key.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" })
        return directory.appendingPathComponent("\(safe).json")
    }
}
