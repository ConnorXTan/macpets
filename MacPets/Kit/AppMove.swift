import Foundation

/// Moving the app into Applications when it's opened from somewhere else.
///
/// Opened straight from the disk image or from Downloads, the app can't
/// update itself: the disk image is read-only, and macOS runs an app opened
/// where it was downloaded from a hidden read-only copy (App Translocation).
/// Sparkle can't replace either, so that copy would never update again, and
/// the disk image's goes away when it's ejected. The app shell asks first
/// (MoveToApplications); this finds where the app is and does the copying.
public enum AppMove {
    /// Where the app is, as far as moving it goes.
    public enum Place: Equatable {
        /// In an Applications folder, or a folder inside one: stays put.
        case applications
        /// On a read-only volume (the disk image): copied, then the volume ejected.
        case diskImage(volume: URL)
        /// Anywhere else (Downloads, usually): copied, then the original trashed.
        case elsewhere
    }

    /// /Applications and ~/Applications.
    public static var applicationFolders: [URL] {
        FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
    }

    /// Where `bundle` is. `readOnlyVolume` gives the read-only volume a URL
    /// is on, if it's on one.
    public static func place(of bundle: URL, applicationFolders: [URL],
                             readOnlyVolume: (URL) -> URL? = AppMove.readOnlyVolume(of:)) -> Place {
        let path = bundle.resolvingSymlinksInPath().path
        for folder in applicationFolders where path.hasPrefix(folder.resolvingSymlinksInPath().path + "/") {
            return .applications
        }
        if let volume = readOnlyVolume(bundle) { return .diskImage(volume: volume) }
        return .elsewhere
    }

    /// The volume `url` is on, if that volume is read-only.
    public static func readOnlyVolume(of url: URL) -> URL? {
        let values = try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey, .volumeURLKey])
        guard values?.volumeIsReadOnly == true else { return nil }
        return values?.volume
    }

    /// Where a translocated app really is (Downloads, or the disk image),
    /// through Security's translocation calls; any other URL comes back as it
    /// is. The calls aren't in the public headers, so they're looked up.
    public static func original(of bundle: URL) -> URL {
        typealias IsTranslocated = @convention(c) (CFURL, UnsafeMutablePointer<Bool>, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool
        typealias OriginalPath = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        guard let security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
              let isSymbol = dlsym(security, "SecTranslocateIsTranslocatedURL"),
              let originalSymbol = dlsym(security, "SecTranslocateCreateOriginalPathForURL") else { return bundle }
        let isTranslocated = unsafeBitCast(isSymbol, to: IsTranslocated.self)
        let originalPath = unsafeBitCast(originalSymbol, to: OriginalPath.self)
        var translocated = false
        guard isTranslocated(bundle as CFURL, &translocated, nil), translocated,
              let original = originalPath(bundle as CFURL, nil)?.takeRetainedValue() else { return bundle }
        return original as URL
    }

    /// The first of `folders` the app can be copied into: /Applications for
    /// an admin, else ~/Applications, made if it isn't there yet.
    public static func destinationFolder(among folders: [URL], fileManager: FileManager = .default) -> URL? {
        for folder in folders {
            if !fileManager.fileExists(atPath: folder.path) {
                try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            if fileManager.isWritableFile(atPath: folder.path) { return folder }
        }
        return nil
    }

    /// Copies `bundle` into `folder` and returns the copy. A copy already
    /// there (an older version, say) goes to the Trash first, through `trash`.
    ///
    /// The copy's quarantine flag is cleared: Finder clears it when you drag
    /// an app in, and without that macOS would translocate the copy too. The
    /// app was already opened (and checked by Gatekeeper) to get this far.
    public static func copy(_ bundle: URL, into folder: URL, fileManager: FileManager = .default,
                            trash: (URL) throws -> Void) throws -> URL {
        let destination = folder.appendingPathComponent(bundle.lastPathComponent, isDirectory: true)
        if fileManager.fileExists(atPath: destination.path) {
            try trash(destination)
        }
        do {
            try fileManager.copyItem(at: bundle, to: destination)
        } catch {
            // Never leave half an app behind.
            try? fileManager.removeItem(at: destination)
            throw error
        }
        clearQuarantine(destination, fileManager: fileManager)
        return destination
    }

    static func clearQuarantine(_ bundle: URL, fileManager: FileManager = .default) {
        let inside = fileManager.enumerator(atPath: bundle.path)?.compactMap { $0 as? String } ?? []
        for path in [bundle.path] + inside.map({ bundle.appendingPathComponent($0).path }) {
            removexattr(path, "com.apple.quarantine", XATTR_NOFOLLOW)
        }
    }
}
