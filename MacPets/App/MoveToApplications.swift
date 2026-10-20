import AppKit
import PetKit

/// Offers to move the app into Applications when it's opened from the disk
/// image or Downloads, where it can't update itself (see AppMove). Runs first
/// at launch. Moving copies the app in, trashes the original (or ejects the
/// disk image) and reopens the copy.
///
/// Only builds that update ask (`make release` gives them a feed): a
/// development build runs from build/ and should stay there.
@MainActor
enum MoveToApplications {
    /// Set by "Don't ask again".
    static let dontAskKey = "moveToApplications.dontAsk"

    /// Asks, if the app should move. True when it's quitting to reopen from
    /// Applications; the launch should stop there.
    static func offerIfNeeded() -> Bool {
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") is String,
              !UserDefaults.standard.bool(forKey: dontAskKey) else { return false }
        let folders = applicationFolders
        let bundle = AppMove.original(of: Bundle.main.bundleURL)
        let place = AppMove.place(of: bundle, applicationFolders: folders)
        guard place != .applications else { return false }

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Move Mac Pets to your Applications folder?"
        if case .diskImage = place {
            alert.informativeText = "It's open from the disk image, so it can't keep itself up to date, "
                + "and it goes away when the disk image is ejected. Your pets stay as they are."
        } else {
            alert.informativeText = "It can only keep itself up to date from the Applications folder. "
                + "Your pets stay as they are."
        }
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Don't Move")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again"
        let answer = alert.runModal()
        if alert.suppressionButton?.state == .on {
            UserDefaults.standard.set(true, forKey: dontAskKey)
        }
        guard answer == .alertFirstButtonReturn else { return false }

        do {
            try move(bundle, from: place, into: folders)
            return true
        } catch {
            let failed = NSAlert()
            failed.messageText = "Mac Pets couldn't move itself"
            failed.informativeText = "\(error.localizedDescription)\n\nYou can drag it into Applications in Finder."
            failed.runModal()
            return false
        }
    }

    /// Development aid: `MACPETS_APPLICATIONS=<dir>` stands in for the
    /// Applications folders, to try a move without touching the real ones.
    private static var applicationFolders: [URL] {
        if let dir = ProcessInfo.processInfo.environment["MACPETS_APPLICATIONS"], !dir.isEmpty {
            return [URL(fileURLWithPath: dir, isDirectory: true)]
        }
        return AppMove.applicationFolders
    }

    private static func move(_ bundle: URL, from place: AppMove.Place, into folders: [URL]) throws {
        guard let folder = AppMove.destinationFolder(among: folders) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let destination = folder.appendingPathComponent(bundle.lastPathComponent, isDirectory: true)
        quitCopy(at: destination)
        let copy = try AppMove.copy(bundle, into: folder) { old in
            try FileManager.default.trashItem(at: old, resultingItemURL: nil)
        }
        var volume = ""
        switch place {
        case .diskImage(let url): volume = url.path
        case .elsewhere: try? FileManager.default.trashItem(at: bundle, resultingItemURL: nil)
        case .applications: break
        }
        // Once this process is gone: eject the disk image, open the copy.
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", """
            while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.1; done
            [ -n "$3" ] && /usr/bin/hdiutil detach "$3" -quiet
            /usr/bin/open "$2"
            """, "sh", String(getpid()), copy.path, volume]
        try relaunch.run()
        NSApp.terminate(nil)
    }

    /// A copy already running from where this one is going (an older
    /// version) is quit first, so it can be replaced.
    private static func quitCopy(at destination: URL) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != .current && $0.bundleURL?.standardizedFileURL == destination.standardizedFileURL }
        for app in running {
            app.terminate()
            let deadline = Date().addingTimeInterval(5)
            while !app.isTerminated, Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            }
            if !app.isTerminated { app.forceTerminate() }
        }
    }
}
