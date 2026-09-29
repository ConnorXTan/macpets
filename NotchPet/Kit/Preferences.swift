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

    /// The detector's thresholds for this level. Normal is the engine's
    /// measured default (cover below 45% of the room, release above 75%);
    /// the others move both edges together so the Schmitt gap stays.
    public var config: SensorEngine.Config {
        var c = SensorEngine.Config.default
        switch self {
        case .low:
            c.coverRatio = 0.30
            c.uncoverRatio = 0.65
        case .normal:
            break
        case .high:
            c.coverRatio = 0.62
            c.uncoverRatio = 0.85
        }
        return c
    }
}

/// UserDefaults keys and defaults, shared by the app and `@AppStorage`.
public enum Preferences {
    public static let showPetKey = "showPet"
    public static let sensorEnabledKey = "sensorEnabled"
    public static let sensitivityKey = "sensitivity"
    public static let purrKey = "purr"
    public static let purrVolumeKey = "purrVolume"
    public static let pointerPettingKey = "pointerPetting"
    public static let activePetKey = "activePet"
    public static let moodKey = "mood"
    public static let petHeightKey = "petHeight"
    /// Where the pet was dragged to, "x,y" of its feet; empty under the notch.
    public static let petPositionKey = "petPosition"

    public static func register(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            showPetKey: true,
            sensorEnabledKey: true,
            sensitivityKey: Sensitivity.normal.rawValue,
            purrKey: false,
            purrVolumeKey: 0.5,
            pointerPettingKey: false,
            petHeightKey: 100.0,
            petPositionKey: "",
        ])
    }

    public static var showPet: Bool { UserDefaults.standard.bool(forKey: showPetKey) }
    public static var sensorEnabled: Bool { UserDefaults.standard.bool(forKey: sensorEnabledKey) }
    public static var purr: Bool { UserDefaults.standard.bool(forKey: purrKey) }
    /// How loud the purr is, 0 to 1.
    public static var purrVolume: Double {
        min(1, max(0, UserDefaults.standard.double(forKey: purrVolumeKey)))
    }
    public static var pointerPetting: Bool { UserDefaults.standard.bool(forKey: pointerPettingKey) }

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
