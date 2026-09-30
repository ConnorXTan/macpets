import XCTest
@testable import PetKit

final class PettingSoundTests: XCTestCase {
    func testDogsGetTheDogSoundEverythingElsePurrs() {
        XCTAssertEqual(Species.dog.pettingSound(purr: .mysid, dog: .pant), "dog-pant")
        XCTAssertEqual(Species.cat.pettingSound(purr: .mysid, dog: .pant), "purr-mysid")
        XCTAssertEqual(Species.unknown.pettingSound(purr: .jupey, dog: .pant), "purr-jupey")
    }

    func testMochiPurrs() {
        XCTAssertEqual(DefaultPet.species, .cat)
    }

    func testResourcesAreDistinctAndPrefixed() {
        let purrs = PurrSound.allCases.map(\.resource)
        let dogs = DogSound.allCases.map(\.resource)
        XCTAssertFalse(dogs.isEmpty)
        XCTAssertTrue(purrs.allSatisfy { $0.hasPrefix("purr-") })
        XCTAssertTrue(dogs.allSatisfy { $0.hasPrefix("dog-") })
        XCTAssertEqual(Set(purrs + dogs).count, purrs.count + dogs.count)
        XCTAssertTrue(DogSound.allCases.allSatisfy { !$0.label.isEmpty })
    }

    func testDefaultsRegisterBothSoundsUnderSeparateKeys() throws {
        let name = "petting-sound-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        Preferences.register(defaults)
        // The purr keeps its original key, so existing settings still apply.
        XCTAssertEqual(Preferences.purrSoundKey, "purrSound")
        XCTAssertEqual(defaults.string(forKey: Preferences.purrSoundKey), PurrSound.sgerbic.rawValue)
        XCTAssertEqual(defaults.string(forKey: Preferences.dogSoundKey), DogSound.pant.rawValue)
        XCTAssertNotEqual(Preferences.dogSoundKey, Preferences.purrSoundKey)
    }
}
