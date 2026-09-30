import AVFoundation
import PetKit
import os

/// A purr: a looped recording of a real cat, or a synthesized one
/// (low-passed noise pulsed at about 26 Hz, the rate a cat's larynx
/// twitches, swelling on each breath). The audio engine only runs while
/// it is audible.
@MainActor
final class Purr {
    private var engine: AVAudioEngine?
    private var playing: PurrSound?
    private var stopWork: DispatchWorkItem?
    /// Target loudness, read by the render thread once per buffer.
    private let target = OSAllocatedUnfairLock(initialState: Float(0))
    /// Decoded recordings, ready to loop.
    private var loops: [PurrSound: Loop] = [:]

    /// Loudness at full volume.
    static let loudest: Float = 0.7

    /// Starts purring, or follows a change of `volume` (0 to 1) or `sound`
    /// if already purring.
    func start(volume level: Double, sound: PurrSound) {
        stopWork?.cancel()
        stopWork = nil
        let volume = Self.loudest * Float(level)
        if engine != nil, playing != sound {
            engine?.stop()
            engine = nil
        }
        target.withLock { $0 = volume }
        guard engine == nil else { return }

        let engine = AVAudioEngine()
        let output = engine.outputNode.inputFormat(forBus: 0).sampleRate
        let source: AVAudioSourceNode
        let rate: Double
        if let loop = loop(for: sound) {
            rate = loop.rate
            source = Self.player(loop, target: target)
        } else {
            rate = output > 0 ? output : 44_100
            source = Self.synth(rate: Float(rate), target: target)
        }
        let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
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

    /// Plays a recording round and round, easing towards the target loudness.
    private static func player(_ loop: Loop, target: OSAllocatedUnfairLock<Float>) -> AVAudioSourceNode {
        let samples = loop.samples
        var gain: Float = 0, at = 0
        return AVAudioSourceNode { _, _, frames, buffers -> OSStatus in
            let goal = target.withLock { $0 }
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            for i in 0..<Int(frames) {
                gain += (goal - gain) * 0.0004
                let sample = samples[at] * gain
                at += 1
                if at == samples.count { at = 0 }
                for buffer in list {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[i] = sample
                }
            }
            return noErr
        }
    }

    /// The synthesized purr.
    private static func synth(rate: Float, target: OSAllocatedUnfairLock<Float>) -> AVAudioSourceNode {
        var gain: Float = 0, phase: Float = 0, breath: Float = 0, low: Float = 0
        var seed: UInt32 = 0x9E37_79B9
        return AVAudioSourceNode { _, _, frames, buffers -> OSStatus in
            let goal = target.withLock { $0 }
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            for i in 0..<Int(frames) {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = Float(Int32(bitPattern: seed)) / Float(Int32.max)
                low += 0.02 * (noise - low)
                phase += 26 / rate
                if phase >= 1 { phase -= 1 }
                breath += 1 / (2.4 * rate)
                if breath >= 1 { breath -= 1 }
                gain += (goal - gain) * 0.0004
                let pulse = pow(max(0, sinf(2 * .pi * phase)), 3)
                let swell = 0.55 + 0.45 * sinf(2 * .pi * breath)
                let sample = low * pulse * swell * gain * 6
                for buffer in list {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[i] = sample
                }
            }
            return noErr
        }
    }

    // MARK: Recordings

    /// A recording in memory, its tail crossfaded into its head so it loops
    /// without a seam.
    private struct Loop {
        var samples: [Float]
        var rate: Double
    }

    private func loop(for sound: PurrSound) -> Loop? {
        if let loop = loops[sound] { return loop }
        guard let name = sound.resource, let url = Self.url(for: name),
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
