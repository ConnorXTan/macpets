import Foundation
import os

/// The ambient light sensor as a button, published for the UI.
///
/// Runs a `SensorEngine` on its own thread (the live read blocks to pace
/// itself, so a dispatch queue would be the wrong tool) and forwards what
/// matters to the main actor: a status, a lux readout for Settings, and
/// `onCover` / `onUncover` when a hand arrives and leaves. Whether a hand is
/// there is a share of the room's light (`RoomThreshold`): the engine only
/// supplies readings.
@MainActor
public final class LightSensor: ObservableObject {
    public enum Status: Equatable {
        /// Not running.
        case off
        /// Ready: covering the sensor will fire.
        case armed
        /// The hand is there.
        case covered
        /// The room is too dark to feel a hand in, so the dark counts as one:
        /// petted (and AFK after five minutes) until the light's back.
        case dark
        /// The sensor could not be opened; the text says why.
        case unavailable(String)
        /// Stopped while the lid is shut: the sensor is in the lid, and would
        /// read the dark under it as a hand.
        case lidClosed
    }

    @Published public private(set) var status: Status = .off
    @Published public private(set) var lux: Double = 0
    /// The room's light as the sensor estimates it.
    @Published public private(set) var room: Double = 0
    @Published public private(set) var lastEvent: SensorEngine.Event?

    /// Called on the main actor when the debounced cover edge fires.
    public var onCover: (() -> Void)?
    /// Called on the main actor when the debounced release edge fires.
    public var onUncover: (() -> Void)?

    /// How the engine reads the sensor (its poll rate); its detector's
    /// thresholds go unused.
    public let config: SensorEngine.Config

    private var pendingEngine: SensorEngine?
    private var thread: Thread?
    /// Bumped by every start and stop, so readings a stopped thread left
    /// queued for the main actor are dropped rather than applied late.
    private var generation = 0
    private let finished = DispatchSemaphore(value: 0)
    private let flags = OSAllocatedUnfairLock(initialState: Flags())

    private struct Flags {
        var stop = false
        var recalibrate = false
        /// Takes every reading, dropped ones too, while the sensor test runs.
        var recorder: SensorRecorder?
    }

    /// The live sensor, opened by `start()`.
    public init(config: SensorEngine.Config = .default) {
        self.config = config
    }

    /// Drive the sensor from an engine you already opened, such as a replay
    /// of a recorded trace. Everything else behaves exactly as live.
    public init(engine: SensorEngine) {
        self.config = engine.config
        self.pendingEngine = engine
    }

    public var isRunning: Bool { thread != nil }

    // MARK: Control

    public func start() {
        guard thread == nil else { return }

        let engine: SensorEngine
        if let pending = pendingEngine {
            engine = pending
            pendingEngine = nil
        } else {
            do {
                engine = try SensorEngine.openIOKit(config: config)
            } catch SensorEngine.Error.open(let reason) {
                status = .unavailable(reason)
                return
            } catch {
                status = .unavailable(error.localizedDescription)
                return
            }
        }

        flags.withLock { flags in
            flags.stop = false
            flags.recalibrate = false
        }
        status = .armed
        generation += 1
        let run = generation

        let thread = Thread { [weak self, engine] in
            self?.run(engine, generation: run)
            self?.finished.signal()
        }
        thread.name = "macpets.sensor"
        thread.qualityOfService = .userInitiated
        self.thread = thread
        thread.start()
    }

    /// Stops polling and waits for the thread to exit. Returns within one
    /// poll period for the live sensor (the read paces itself), sooner for
    /// a replay.
    public func stop() {
        guard thread != nil else { return }
        flags.withLock { $0.stop = true }
        _ = finished.wait(timeout: .now() + 2)
        thread = nil
        generation += 1
        status = .off
        release()
        lastEvent = nil
    }

    /// Stops while the lid is shut (the app watches the lid); `start()` it
    /// again once the lid opens.
    public func stopForClosedLid() {
        stop()
        status = .lidClosed
    }

    /// Writes every reading the sensor takes from now on to `recorder`,
    /// until `stopRecording()`. A stopped sensor takes none until it starts.
    public func startRecording(_ recorder: SensorRecorder) {
        flags.withLock { $0.recorder = recorder }
    }

    /// Stops writing readings and closes the recording.
    public func stopRecording() {
        let recorder = flags.withLock { flags in
            defer { flags.recorder = nil }
            return flags.recorder
        }
        recorder?.close()
    }

    /// Forgets the room's light and learns it again from the next readings,
    /// for when the room may have changed behind the app's back (the Mac
    /// slept). Light: it takes a fraction of a second, nothing restarts.
    public func recalibrate() {
        guard thread != nil else { return }
        flags.withLock { $0.recalibrate = true }
    }

    /// A sensor that stops has no hand on it, so whoever heard the cover
    /// edge must hear the matching release, or the pet stays petted.
    private func release() {
        guard lastEvent == .cover else { return }
        lastEvent = .uncover
        onUncover?()
    }

    // MARK: The loop (sensor thread)

    private nonisolated func run(_ engine: SensorEngine, generation: Int) {
        var threshold = RoomThreshold()
        var lastPublishedLux = -1.0
        var lastPublishTime = Date.distantPast

        while !flags.withLock({ $0.stop }) {
            let recalibrate = flags.withLock { flags in
                defer { flags.recalibrate = false }
                return flags.recalibrate
            }
            if recalibrate {
                let event = threshold.recalibrate()
                publish(status: .armed, lux: nil, room: nil, event: event, generation: generation)
                lastPublishedLux = -1
            }
            guard let sample = engine.step() else {
                // Stream ended (a replay ran out, or the read failed).
                publish(status: .off, lux: nil, room: nil, event: nil, generation: generation)
                return
            }
            flags.withLock { $0.recorder?.write(timeMs: sample.timeMs, lux: sample.lux) }
            if sample.lux < 0 { continue } // dropped read; nothing new to say

            let event = threshold.read(sample.lux)
            let now = Date()
            let luxMoved = lastPublishedLux < 0
                || abs(sample.lux - lastPublishedLux) > max(1, lastPublishedLux * 0.01)
            let dueForReadout = now.timeIntervalSince(lastPublishTime) >= 0.1
            guard event != nil || (luxMoved && dueForReadout) else { continue }

            let status: Status = threshold.inTheDark ? .dark : threshold.covered ? .covered : .armed
            publish(status: status, lux: sample.lux, room: threshold.baseline, event: event, generation: generation)
            lastPublishedLux = sample.lux
            lastPublishTime = now
        }
    }

    private nonisolated func publish(status: Status, lux: Double?, room: Double?,
                                     event: SensorEngine.Event?, generation: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == generation else { return }
            self.status = status
            if let lux { self.lux = lux }
            if let room { self.room = room }
            if let event {
                self.lastEvent = event
                switch event {
                case .cover: self.onCover?()
                case .uncover: self.onUncover?()
                }
            }
        }
    }
}
