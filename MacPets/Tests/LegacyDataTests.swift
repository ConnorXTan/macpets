import XCTest
@testable import PetKit

final class LegacyDataTests: XCTestCase {
    var support: URL!
    var suite: String!
    var defaults: UserDefaults!

    override func setUp() {
        support = FileManager.default.temporaryDirectory.appendingPathComponent("legacy-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        suite = "legacy-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: support)
        defaults.removePersistentDomain(forName: suite)
    }

    func testMovesTheOldFolder() throws {
        let pets = support.appendingPathComponent("NotchPet/pets")
        try FileManager.default.createDirectory(at: pets, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: pets.appendingPathComponent("pet.json"))

        LegacyData.moveSupportFolder(in: support)

        XCTAssertFalse(FileManager.default.fileExists(atPath: pets.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: support.appendingPathComponent("MacPets/pets/pet.json").path))
    }

    func testLeavesAnExistingNewFolderAlone() throws {
        let old = support.appendingPathComponent("NotchPet/pets")
        let new = support.appendingPathComponent("MacPets/pets")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)

        LegacyData.moveSupportFolder(in: support)

        XCTAssertTrue(FileManager.default.fileExists(atPath: old.path), "never merges into or overwrites the new folder")
        XCTAssertTrue(FileManager.default.fileExists(atPath: new.path))
    }

    func testNoOldFolderIsFine() {
        LegacyData.moveSupportFolder(in: support)
        XCTAssertFalse(FileManager.default.fileExists(atPath: support.appendingPathComponent("MacPets").path))
    }

    func testCopiesSettingsOnce() {
        LegacyData.copySettings(from: ["petOpacity": 0.6, "purr": true], into: defaults)
        XCTAssertEqual(defaults.double(forKey: "petOpacity"), 0.6)
        XCTAssertTrue(defaults.bool(forKey: "purr"))

        // Changed after the move; a second launch must not copy the old value back.
        defaults.set(0.9, forKey: "petOpacity")
        LegacyData.copySettings(from: ["petOpacity": 0.6], into: defaults)
        XCTAssertEqual(defaults.double(forKey: "petOpacity"), 0.9)
    }

    func testNoOldSettingsStillMarksDone() {
        LegacyData.copySettings(from: nil, into: defaults)
        XCTAssertTrue(defaults.bool(forKey: LegacyData.migratedKey))
    }
}
