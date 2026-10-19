import CLightSensor
import Foundation

/// Writes readings to a trace file, the format `tests/traces` holds and
/// `SensorEngine.openReplay` plays back. The sensor test records one, so a
/// tester's Mac can be replayed on yours. Times start at the first reading.
///
/// Used from the sensor thread while `LightSensor` holds it under its lock.
public final class SensorRecorder: @unchecked Sendable {
    public let url: URL
    private var writer: OpaquePointer?
    private var origin: Double?

    public init(url: URL, note: String) throws {
        var err = [CChar](repeating: 0, count: 256)
        guard let writer = ls_trace_open_write(url.path, note, &err, err.count) else {
            throw SensorEngine.Error.open(String(cString: err))
        }
        self.url = url
        self.writer = writer
    }

    deinit {
        close()
    }

    /// One reading, at the engine's time; a negative `lux` is a dropped read.
    public func write(timeMs: Double, lux: Double) {
        guard let writer else { return }
        let origin = self.origin ?? timeMs
        self.origin = origin
        ls_trace_write(writer, timeMs - origin, lux)
    }

    /// Flushes and closes the file; anything written after is dropped.
    public func close() {
        guard let writer else { return }
        ls_trace_close_write(writer)
        self.writer = nil
    }
}
