import Foundation

/// What to send along when Mac Pets misbehaves on someone's Mac, or when
/// trying it on a new one: the Mac, its screens and what the light sensor
/// sees, as plain text to paste anywhere. Nothing private beyond the
/// username: no email, no pictures.
public struct DeviceReport: Equatable {
    public struct Screen: Equatable {
        public var name: String
        /// Size in points.
        public var width: Int
        public var height: Int
        public var scale: Double
        public var builtIn: Bool
        /// Height of the notch in points; 0 for none.
        public var notch: Double
        /// The one with the menu bar.
        public var main: Bool

        public init(name: String, width: Int, height: Int, scale: Double, builtIn: Bool, notch: Double, main: Bool) {
            self.name = name
            self.width = width
            self.height = height
            self.scale = scale
            self.builtIn = builtIn
            self.notch = notch
            self.main = main
        }
    }

    public var version: String
    public var build: String
    /// The hardware model, "Mac17,2".
    public var model: String
    public var chip: String
    /// "Version 26.6.2 (Build 25G83)".
    public var system: String
    public var screens: [Screen]
    public var lidClosed: Bool
    /// The sensor's state in the app's words ("Cover the sensor to pet").
    public var sensor: String
    /// Why the sensor couldn't open, when it couldn't.
    public var sensorTrouble: String?
    public var lux: Double
    public var room: Double
    public var coverSensor: Bool
    public var pointer: Bool
    public var username: String?
    /// The last sensor test's summary, if one ran since launch.
    public var sensorTest: String?

    public init(version: String, build: String, model: String, chip: String, system: String,
                screens: [Screen], lidClosed: Bool, sensor: String, sensorTrouble: String?,
                lux: Double, room: Double, coverSensor: Bool, pointer: Bool,
                username: String?, sensorTest: String?) {
        self.version = version
        self.build = build
        self.model = model
        self.chip = chip
        self.system = system
        self.screens = screens
        self.lidClosed = lidClosed
        self.sensor = sensor
        self.sensorTrouble = sensorTrouble
        self.lux = lux
        self.room = room
        self.coverSensor = coverSensor
        self.pointer = pointer
        self.username = username
        self.sensorTest = sensorTest
    }

    public var text: String {
        var lines = [
            "Mac Pets \(version) (\(build))",
            "Mac: \(model), \(chip)",
            "macOS: \(system)",
            "Lid: \(lidClosed ? "closed" : "open")",
            "Screens: \(screens.count)",
        ]
        for screen in screens {
            var parts = ["\(screen.name), \(screen.width)×\(screen.height) pt @\(Self.number(screen.scale))x"]
            if screen.builtIn { parts.append("built-in") }
            if screen.notch > 0 { parts.append("notch \(Self.number(screen.notch)) pt") }
            if screen.main { parts.append("menu bar") }
            lines.append("  " + parts.joined(separator: ", "))
        }
        var sensorLine = "Light sensor: \(sensor)"
        if let sensorTrouble { sensorLine += " (\(sensorTrouble))" }
        lines.append(sensorLine)
        lines.append("  now \(Self.number(lux)) lux, room \(Self.number(room)) lux")
        lines.append("Ways to pet: cover the sensor \(coverSensor ? "on" : "off"), pointer \(pointer ? "on" : "off")")
        if let sensorTest { lines.append("Sensor test: \(sensorTest)") }
        lines.append("Account: \(username.map { "@\($0)" } ?? "no username")")
        return lines.joined(separator: "\n")
    }

    /// Whole numbers without a point; one decimal otherwise.
    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}
