import XCTest
@testable import PetKit

/// Moving the app into Applications: where it counts as already there, and
/// the copy (replacing an old one, clearing the quarantine flag, keeping the
/// bundle intact).
final class AppMoveTests: XCTestCase {
    var root: URL!
    var applications: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("appmove-\(UUID().uuidString)")
        applications = root.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        // A test may have made a folder read-only.
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: applications.path)
        try? FileManager.default.removeItem(at: root)
    }

    /// A small app bundle: an executable, the Info.plist, and a framework
    /// with the `Versions/Current` symlink real frameworks have.
    func makeApp(in folder: URL, name: String = "MacPets.app") throws -> URL {
        let app = folder.appendingPathComponent(name, isDirectory: true)
        let macOS = app.appendingPathComponent("Contents/MacOS")
        let framework = app.appendingPathComponent("Contents/Frameworks/Sparkle.framework")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: framework.appendingPathComponent("Versions/B"),
                                                withIntermediateDirectories: true)
        try Data("<plist/>".utf8).write(to: app.appendingPathComponent("Contents/Info.plist"))
        let executable = macOS.appendingPathComponent("MacPets")
        try Data("#!/bin/sh\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try FileManager.default.createSymbolicLink(atPath: framework.appendingPathComponent("Versions/Current").path,
                                                   withDestinationPath: "B")
        return app
    }

    func quarantine(_ url: URL) {
        let flag = "0081;6510a000;Safari;"
        XCTAssertEqual(setxattr(url.path, "com.apple.quarantine", flag, flag.utf8.count, 0, XATTR_NOFOLLOW), 0)
    }

    func isQuarantined(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    func testAnAppInApplicationsStays() throws {
        let app = try makeApp(in: applications)
        XCTAssertEqual(AppMove.place(of: app, applicationFolders: [applications], readOnlyVolume: { _ in nil }),
                       .applications)
    }

    func testAFolderInsideApplicationsCounts() throws {
        let games = applications.appendingPathComponent("Games")
        try FileManager.default.createDirectory(at: games, withIntermediateDirectories: true)
        let app = try makeApp(in: games)
        XCTAssertEqual(AppMove.place(of: app, applicationFolders: [applications], readOnlyVolume: { _ in nil }),
                       .applications)
    }

    func testDownloadsAndLookalikeFoldersDont() throws {
        let downloads = root.appendingPathComponent("Downloads")
        let lookalike = root.appendingPathComponent("Applications Old")
        for folder in [downloads, lookalike] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let app = try makeApp(in: folder)
            XCTAssertEqual(AppMove.place(of: app, applicationFolders: [applications], readOnlyVolume: { _ in nil }),
                           .elsewhere, folder.lastPathComponent)
        }
    }

    func testTheDiskImage() {
        let volume = URL(fileURLWithPath: "/Volumes/Mac Pets", isDirectory: true)
        let app = volume.appendingPathComponent("MacPets.app")
        XCTAssertEqual(AppMove.place(of: app, applicationFolders: [applications], readOnlyVolume: { _ in volume }),
                       .diskImage(volume: volume))
    }

    /// The disk is writable here, so it isn't mistaken for a disk image.
    func testAWritableDiskIsntADiskImage() throws {
        XCTAssertNil(AppMove.readOnlyVolume(of: root))
    }

    func testAnAppThatIsntTranslocatedIsWhereItIs() throws {
        let app = try makeApp(in: root)
        XCTAssertEqual(AppMove.original(of: app), app)
    }

    func testCopiesTheAppWhole() throws {
        let downloads = root.appendingPathComponent("Downloads")
        let app = try makeApp(in: downloads)

        let copy = try AppMove.copy(app, into: applications) { _ in XCTFail("nothing to replace") }

        XCTAssertEqual(copy, applications.appendingPathComponent("MacPets.app", isDirectory: true))
        let executable = copy.appendingPathComponent("Contents/MacOS/MacPets").path
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: executable))
        let current = copy.appendingPathComponent("Contents/Frameworks/Sparkle.framework/Versions/Current").path
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: current), "B",
                       "framework symlinks stay symlinks, or the signature breaks")
        XCTAssertTrue(FileManager.default.fileExists(atPath: app.path), "the original is the shell's to trash")
    }

    func testTheCopyIsntQuarantined() throws {
        let app = try makeApp(in: root.appendingPathComponent("Downloads"))
        let executable = "Contents/MacOS/MacPets"
        quarantine(app)
        quarantine(app.appendingPathComponent(executable))

        let copy = try AppMove.copy(app, into: applications) { _ in }

        XCTAssertFalse(isQuarantined(copy))
        XCTAssertFalse(isQuarantined(copy.appendingPathComponent(executable)))
        XCTAssertTrue(isQuarantined(app), "only the copy is cleared")
    }

    func testClearsTheFlagThroughoutTheBundle() throws {
        let app = try makeApp(in: root)
        let inside = app.appendingPathComponent("Contents/Frameworks/Sparkle.framework/Versions/B")
        quarantine(app)
        quarantine(inside)

        AppMove.clearQuarantine(app)

        XCTAssertFalse(isQuarantined(app))
        XCTAssertFalse(isQuarantined(inside))
    }

    func testAnOldCopyIsReplaced() throws {
        let old = try makeApp(in: applications)
        try Data("old".utf8).write(to: old.appendingPathComponent("Contents/old-version"))
        let app = try makeApp(in: root.appendingPathComponent("Downloads"))
        var trashed: [URL] = []

        let copy = try AppMove.copy(app, into: applications) { url in
            trashed.append(url)
            try FileManager.default.removeItem(at: url)
        }

        XCTAssertEqual(trashed, [copy])
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.appendingPathComponent("Contents/old-version").path))
    }

    func testAnOldCopyThatCantBeTrashedStopsTheMove() throws {
        let old = try makeApp(in: applications)
        let app = try makeApp(in: root.appendingPathComponent("Downloads"))

        XCTAssertThrowsError(try AppMove.copy(app, into: applications) { _ in throw CocoaError(.fileWriteNoPermission) })
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.appendingPathComponent("Contents/Info.plist").path),
                      "the old copy is left as it was")
    }

    /// A non-admin can't write to /Applications: ~/Applications instead,
    /// made if it isn't there.
    func testFallsBackToAWritableFolder() throws {
        let home = root.appendingPathComponent("home/Applications", isDirectory: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: applications.path)

        XCTAssertEqual(AppMove.destinationFolder(among: [applications, home]), home)
        XCTAssertTrue(FileManager.default.fileExists(atPath: home.path))
    }

    func testPrefersTheFirstFolder() {
        XCTAssertEqual(AppMove.destinationFolder(among: [applications, root.appendingPathComponent("other")]),
                       applications)
    }
}
