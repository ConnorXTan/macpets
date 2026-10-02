import Foundation

/// When to recalibrate the light sensor without being asked. The detector
/// already follows slow drift while the sensor is uncovered, but not a light
/// going off (the sudden dark reads as a hand, and the pet is petted for
/// ever) or a room too dark to arm in (it stays faulted until someone clicks
/// Recalibrate). Recalibrating is cheap: it re-averages two seconds of the
/// readings the sensor takes anyway. The care is in not doing it under a
/// hand, which would teach it that dark is normal.
///
/// Fed the sensor's state on every tick; says when to recalibrate and why.
public struct AutoCalibration {
    /// A routine fresh baseline this often, when nobody is petting.
    public static let every: TimeInterval = 5 * 60
    /// No cover at all for this long before a routine recalibration.
    public static let quietFor: TimeInterval = 30
    /// Covered without a break for this long is a light going off, not a hand.
    public static let stuckCovered: TimeInterval = 90
    /// How often to try again while the room is too dark to arm.
    public static let faultRetry: TimeInterval = 60

    /// The sensor's state, as far as this cares.
    public enum Reading: Equatable {
        case armed, covered, fault
        /// Calibrating (by hand or by us): the baseline is fresh.
        case calibrating
        /// Off or unavailable: nothing to do.
        case off
    }

    public enum Reason: Equatable {
        case routine, stuckCovered, fault
    }

    public private(set) var lastCalibration: Date
    private var coveredSince: Date?
    private var lastCovered: Date?

    public init(now: Date) {
        lastCalibration = now
    }

    /// Notes `reading` at `now`; returns why to recalibrate now, or nil.
    public mutating func check(_ reading: Reading, now: Date) -> Reason? {
        if reading == .covered {
            coveredSince = coveredSince ?? now
            lastCovered = now
        } else {
            coveredSince = nil
        }

        let reason: Reason?
        switch reading {
        case .covered:
            reason = now.timeIntervalSince(coveredSince!) >= Self.stuckCovered ? .stuckCovered : nil
        case .fault:
            reason = now.timeIntervalSince(lastCalibration) >= Self.faultRetry ? .fault : nil
        case .armed:
            let quiet = lastCovered.map { now.timeIntervalSince($0) >= Self.quietFor } ?? true
            reason = quiet && now.timeIntervalSince(lastCalibration) >= Self.every ? .routine : nil
        case .calibrating:
            lastCalibration = now
            reason = nil
        case .off:
            reason = nil
        }
        if reason != nil {
            lastCalibration = now
            coveredSince = nil
        }
        return reason
    }
}
