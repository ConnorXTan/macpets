import AppKit
import PetKit

/// The sensor test in Settings → Account, start to finish: a minute of
/// prompts while the sensor records, then how this Mac did, and the
/// recording to save and send along with a device report. Kept by the
/// model, so closing Settings doesn't lose a test under way.
@MainActor
final class SensorTestRun: ObservableObject {
    enum Phase: Equatable {
        case idle
        case running(since: Date)
        case done(SensorTest.Result)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    /// The last result, for the device report.
    private(set) var lastSummary: String?

    private let sensor: LightSensor
    /// The recording, in the temporary folder until it's saved.
    private var recording: URL?
    private var timer: Timer?

    init(sensor: LightSensor) {
        self.sensor = sensor
    }

    /// The sensor is reading, so there's something to record.
    var canStart: Bool {
        switch sensor.status {
        case .armed, .covered, .dark: return true
        case .off, .unavailable, .lidClosed: return false
        }
    }

    func start() {
        guard canStart, timer == nil else { return }
        discardRecording()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("macpets-sensor-test-\(UUID().uuidString).lstrace")
        do {
            let note = "Mac Pets sensor test v1, \(DeviceReport.hardwareModel), "
                + ProcessInfo.processInfo.operatingSystemVersionString
            sensor.startRecording(try SensorRecorder(url: url, note: note))
        } catch {
            phase = .failed("Couldn't record: \(error.localizedDescription)")
            return
        }
        recording = url
        phase = .running(since: Date())
        timer = Timer.scheduledTimer(withTimeInterval: SensorTest.seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        sensor.stopRecording()
        discardRecording()
        phase = .idle
    }

    /// Back to the Start button; a saved recording stays where it was saved.
    func reset() {
        discardRecording()
        phase = .idle
    }

    /// Asks where to keep the recording, named for this Mac, and shows it
    /// in the Finder.
    func save() {
        guard let recording else { return }
        let panel = NSSavePanel()
        panel.title = "Save the sensor test"
        let day = Date().formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "Mac Pets sensor test \(DeviceReport.hardwareModel) \(day).lstrace"
        NSApp.activate()
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: recording, to: destination)
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        } catch {
            phase = .failed("Couldn't save the recording: \(error.localizedDescription)")
        }
    }

    private func finish() {
        timer = nil
        sensor.stopRecording()
        guard let recording else { return }
        do {
            let result = try SensorTest.grade(traceAt: recording.path)
            lastSummary = result.summary
            phase = .done(result)
        } catch {
            phase = .failed("Couldn't read the recording back: \(error.localizedDescription)")
        }
    }

    private func discardRecording() {
        if let recording { try? FileManager.default.removeItem(at: recording) }
        recording = nil
    }
}
