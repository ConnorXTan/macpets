import Foundation

/// How hard you have to shade the sensor before it counts as a hand.
public enum Sensitivity: String, CaseIterable, Identifiable {
    case low
    case normal
    case high

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .low: return "Low (a firm cover)"
        case .normal: return "Normal"
        case .high: return "High (a shadow is enough)"
        }
    }

    /// The one line: with the light below this share of the room, a hand
    /// is on the pet; above it, it is not.
    public var threshold: Double {
        switch self {
        case .low: return 0.35
        case .normal: return 0.50
        case .high: return 0.70
        }
    }

    /// The engine insists on separate cover and release edges, so they sit
    /// a hair either side of `threshold`. With its three-sample debounce
    /// that is enough to keep light resting on the line from flickering.
    public static let margin = 0.01

    /// The detector's tuning for this level: the engine's defaults, with
    /// both edges pinned to `threshold`.
    public var config: SensorEngine.Config {
        var c = SensorEngine.Config.default
        c.coverRatio = threshold - Self.margin
        c.uncoverRatio = threshold + Self.margin
        return c
    }
}

/// Which cat's purr plays: each is a recording, looped.
public enum PurrSound: String, CaseIterable, Identifiable {
    case sgerbic
    case mysid
    case puderer
    case jupey

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .sgerbic: return "Steady"
        case .mysid: return "Gentle"
        case .puderer: return "Cozy"
        case .jupey: return "Sleepy"
        }
    }

    /// The recording's file name in the Sounds resources.
    public var resource: String { "purr-\(rawValue)" }
}

/// Which dog sound plays: each is a recording, looped. A new one is a case
/// here plus `dog-<case>.m4a` in Resources/Sounds.
public enum DogSound: String, CaseIterable, Identifiable {
    case pant

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .pant: return "Panting"
        }
    }

    /// The recording's file name in the Sounds resources.
    public var resource: String { "dog-\(rawValue)" }
}

extension Species {
    /// The recording played while this pet is petted: a dog sounds like a
    /// dog, and anything else purrs.
    public func pettingSound(purr: PurrSound, dog: DogSound) -> String {
        self == .dog ? dog.resource : purr.resource
    }
}

/// UserDefaults keys and defaults, shared by the app and `@AppStorage`.
public enum Preferences {
    public static let showPetKey = "showPet"
    public static let sensorEnabledKey = "sensorEnabled"
    /// Recalibrate the light sensor by itself now and then (see `AutoCalibration`).
    public static let autoRecalibrateKey = "autoRecalibrate"
    public static let sensitivityKey = "sensitivity"
    public static let purrKey = "purr"
    public static let purrVolumeKey = "purrVolume"
    public static let purrSoundKey = "purrSound"
    public static let dogSoundKey = "dogSound"
    public static let pointerPettingKey = "pointerPetting"
    /// The pet holds still unless it is being petted: no idle breathing,
    /// swaying, hopping or dozing off.
    public static let stillKey = "still"
    public static let activePetKey = "activePet"
    /// The petting hand: "" for none, "emoji", or a captured hand's UUID.
    public static let handKey = "hand"
    public static let moodKey = "mood"
    public static let petHeightKey = "petHeight"
    /// Where the pet was dragged to, "x,y" of its feet; empty under the notch.
    public static let petPositionKey = "petPosition"

    public static func register(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            showPetKey: true,
            sensorEnabledKey: true,
            autoRecalibrateKey: true,
            sensitivityKey: Sensitivity.normal.rawValue,
            purrKey: false,
            purrVolumeKey: 0.5,
            purrSoundKey: PurrSound.sgerbic.rawValue,
            dogSoundKey: DogSound.pant.rawValue,
            pointerPettingKey: false,
            stillKey: false,
            petHeightKey: 100.0,
            petPositionKey: "",
            handKey: "",
        ])
    }

    public static var showPet: Bool { UserDefaults.standard.bool(forKey: showPetKey) }
    public static var sensorEnabled: Bool { UserDefaults.standard.bool(forKey: sensorEnabledKey) }
    public static var autoRecalibrate: Bool { UserDefaults.standard.bool(forKey: autoRecalibrateKey) }
    /// Whether the pet makes its sound (a purr, or a dog's) while petted.
    public static var purr: Bool { UserDefaults.standard.bool(forKey: purrKey) }
    /// How loud that sound is, 0 to 1.
    public static var purrVolume: Double {
        min(1, max(0, UserDefaults.standard.double(forKey: purrVolumeKey)))
    }
    public static var purrSound: PurrSound {
        PurrSound(rawValue: UserDefaults.standard.string(forKey: purrSoundKey) ?? "") ?? .sgerbic
    }
    public static var dogSound: DogSound {
        DogSound(rawValue: UserDefaults.standard.string(forKey: dogSoundKey) ?? "") ?? .pant
    }
    /// The recording to play while a pet of `species` is petted.
    public static func pettingSound(for species: Species) -> String {
        species.pettingSound(purr: purrSound, dog: dogSound)
    }
    public static var pointerPetting: Bool { UserDefaults.standard.bool(forKey: pointerPettingKey) }
    public static var still: Bool { UserDefaults.standard.bool(forKey: stillKey) }

    public static var sensitivity: Sensitivity {
        Sensitivity(rawValue: UserDefaults.standard.string(forKey: sensitivityKey) ?? "") ?? .normal
    }

    public static var petHeight: Double {
        let h = UserDefaults.standard.double(forKey: petHeightKey)
        return h > 0 ? min(160, max(60, h)) : 100
    }

    /// Where the pet's feet were dragged to, in screen points, or nil for
    /// its home under the notch.
    public static var petPosition: CGPoint? {
        get {
            let parts = (UserDefaults.standard.string(forKey: petPositionKey) ?? "")
                .split(separator: ",").compactMap { Double($0) }
            return parts.count == 2 ? CGPoint(x: parts[0], y: parts[1]) : nil
        }
        set {
            UserDefaults.standard.set(newValue.map { "\($0.x),\($0.y)" } ?? "", forKey: petPositionKey)
        }
    }

    /// The pet shown, or nil for the built-in one.
    public static var activePet: UUID? {
        get { UserDefaults.standard.string(forKey: activePetKey).flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: activePetKey) }
    }

    /// The hand that strokes the pet, as chosen; no hand until one is.
    /// Check it against the library with `HandStore.resolve`.
    public static var hand: HandChoice {
        get { HandChoice(rawValue: UserDefaults.standard.string(forKey: handKey) ?? "") }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: handKey) }
    }

    public static func loadMood(now: Date = Date()) -> Mood {
        guard let data = UserDefaults.standard.data(forKey: moodKey),
              var mood = try? JSONDecoder().decode(Mood.self, from: data) else { return Mood(now: now) }
        // Catch up on the drain while the app was closed, but a pet that was
        // mid-stroke when the app quit is not still being stroked.
        mood.endPetting()
        mood.advance(to: now, petting: false)
        return mood
    }

    public static func save(_ mood: Mood) {
        if let data = try? JSONEncoder().encode(mood) {
            UserDefaults.standard.set(data, forKey: moodKey)
        }
    }
}
