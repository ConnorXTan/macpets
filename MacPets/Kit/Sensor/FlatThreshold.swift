import Foundation

/// "Petted" as a fixed amount of light, whatever the room: under `coverLux`
/// a hand is on the notch, over `uncoverLux` it has gone. A firm cover reads
/// 0 lux and a loose one 12–26 (measured in a 175–310 lux room), so the line
/// sits low enough that only a real cover crosses it. The gap between the
/// two keeps light resting on the line from flickering, and `debounce`
/// readings in a row either side make the change, so one odd reading can't.
///
/// A room darker than `coverLux` reads as petted the whole time; that's
/// accepted. No calibration, no sensitivity.
public struct FlatThreshold {
    public static let coverLux = 15.0
    public static let uncoverLux = 25.0
    public static let debounce = 3

    public private(set) var covered = false
    private var streak = 0

    public init() {}

    /// The next reading; returns the edge it completes, if any. Negative
    /// readings (dropped reads) are ignored.
    public mutating func read(_ lux: Double) -> SensorEngine.Event? {
        guard lux >= 0 else { return nil }
        let crossing = covered ? lux > Self.uncoverLux : lux < Self.coverLux
        streak = crossing ? streak + 1 : 0
        guard streak >= Self.debounce else { return nil }
        streak = 0
        covered.toggle()
        return covered ? .cover : .uncover
    }
}
