import AVFoundation
import PetKit
import os

/// The sound a pet makes while petted: a recording (a real cat's purr, or
/// a dog's), looped. Each recording remembers where it got to, so a pet
/// picks it up where the last one left off. The audio engine only runs
/// while it is audible. A recording missing from the bundle plays nothing.
@MainActor
final class Purr {
    private var engine: AVAudioEngine?
    private var playing: String?
    private var stopWork: DispatchWorkItem?
    /// Target loudness, read by the render thread once per buffer.
    private let target = OSAllocatedUnfairLock(initialState: Float(0))
    /// Decoded recordings, ready to loop.
    private var loops: [String: Loop] = [:]

    /// Loudness at full volume.
    static let loudest: Float = 0.7

    /// Starts looping the Sounds resource `sound`, or follows a change of
    /// `volume` (0 to 1) or `sound` if already playing.
    func start(volume level: Double, sound: String) {
        stopWork?.cancel()
        stopWork = nil
        if engine != nil, playing != sound {
            engine?.stop()
            engine = nil
        }
        let volume = Self.loudest * Float(level)
        target.withLock { $0 = volume }
        guard engine == nil, let loop = loop(for: sound) else { return }

        let engine = AVAudioEngine()
        let source = Self.player(loop, target: target)
        let mono = AVAudioFormat(standardFormatWithSampleRate: loop.rate, channels: 1)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
        do {
            try engine.start()
            self.engine = engine
            playing = sound
        } catch {
            // No output device; the pet just purrs silently.
        }
    }

    /// Plays a recording round and round from its saved place, easing
    /// towards the target loudness. Once faded to silence it stops
    /// moving, so the fade-out tail is not skipped next time.
    private static func player(_ loop: Loop, target: OSAllocatedUnfairLock<Float>) -> AVAudioSourceNode {
        let samples = loop.samples
        var gain: Float = 0
        return AVAudioSourceNode { _, _, frames, buffers -> OSStatus in
            let goal = target.withLock { $0 }
            var at = loop.position.withLock { $0 }
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            for i in 0..<Int(frames) {
                gain += (goal - gain) * 0.0004
                var sample: Float = 0
                if goal > 0 || gain > 0.0005 {
                    sample = samples[at] * gain
                    at += 1
                    if at == samples.count { at = 0 }
                }
                for buffer in list {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[i] = sample
                }
            }
            let end = at
            loop.position.withLock { $0 = end }
            return noErr
        }
    }

    // MARK: Recordings

    /// A recording in memory, its tail crossfaded into its head so it loops
    /// without a seam.
    private final class Loop: Sendable {
        let samples: [Float]
        let rate: Double
        /// Where playback got to, kept between pets.
        let position = OSAllocatedUnfairLock(initialState: 0)

        init(samples: [Float], rate: Double) {
            self.samples = samples
            self.rate = rate
        }
    }

    private func loop(for sound: String) -> Loop? {
        if let loop = loops[sound] { return loop }
        guard let url = Self.url(for: sound),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil,
              let data = buffer.floatChannelData else { return nil }
        let rate = file.processingFormat.sampleRate
        let raw = Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
        let fade = min(Int(rate * 0.5), raw.count / 4)
        guard fade > 0 else { return nil }
        var samples = Array(raw[..<(raw.count - fade)])
        for i in 0..<fade {
            let t = Float(i) / Float(fade)
            samples[i] = raw[i] * t + raw[raw.count - fade + i] * (1 - t)
        }
        let loop = Loop(samples: samples, rate: rate)
        loops[sound] = loop
        return loop
    }

    /// The bundled app keeps its sounds in Resources/Sounds; a dev build
    /// reads them straight from the source tree.
    private static func url(for name: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: "m4a", subdirectory: "Sounds") {
            return url
        }
        let dev = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Sounds/\(name).m4a")
        return FileManager.default.fileExists(atPath: dev.path) ? dev : nil
    }

    /// Fades out, then releases the audio device.
    func stop() {
        guard engine != nil, stopWork == nil else { return }
        target.withLock { $0 = 0 }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.engine?.stop()
                self?.engine = nil
                self?.playing = nil
                self?.stopWork = nil
            }
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }
}
