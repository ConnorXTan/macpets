import AppKit
import PetKit

extension DeviceReport {
    /// This Mac as it is right now.
    @MainActor
    static func current(model: PetModel, account: Account, updates: Updates) -> DeviceReport {
        let status = model.sensor.status
        var trouble: String?
        if case .unavailable(let why) = status { trouble = why }
        return DeviceReport(
            version: updates.version,
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "none",
            model: hardwareModel,
            chip: sysctl("machdep.cpu.brand_string") ?? "unknown chip",
            system: ProcessInfo.processInfo.operatingSystemVersionString,
            screens: NSScreen.screens.enumerated().map { index, screen in
                let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
                return Screen(name: screen.localizedName,
                              width: Int(screen.frame.width), height: Int(screen.frame.height),
                              scale: screen.backingScaleFactor,
                              builtIn: id.map { CGDisplayIsBuiltin($0) != 0 } ?? false,
                              notch: screen.safeAreaInsets.top,
                              main: index == 0)
            },
            lidClosed: model.lidClosed,
            sensor: SensorStatusText.short(status),
            sensorTrouble: trouble,
            lux: model.sensor.lux,
            room: model.sensor.room,
            coverSensor: Preferences.sensorEnabled,
            pointer: Preferences.pointerPetting,
            username: account.username,
            sensorTest: model.sensorTest.lastSummary)
    }

    /// "Mac17,2".
    static var hardwareModel: String { sysctl("hw.model") ?? "unknown Mac" }

    private static func sysctl(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return String(cString: value)
    }
}
