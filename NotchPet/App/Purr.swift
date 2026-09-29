import AVFoundation
import os

/// A purr, synthesized: low-passed noise pulsed at about 26 Hz (the rate a
/// cat's larynx twitches), swelling on each breath. No bundled sound, and
/// the audio engine only runs while it is audible.
@MainActor
final class Purr {
    private var engine: AVAudioEngine?
    private var stopWork: DispatchWorkItem?
    /// Target loudness, read by the render thread once per buffer.
    private let target = OSAllocatedUnfairLock(initialState: Float(0))

    /// Loudness at full volume.
    static let loudest: Float = 0.7

    /// Starts purring, or follows a change of `volume` (0 to 1) if already
    /// purring.
    func start(volume level: Double) {
        stopWork?.cancel()
        stopWork = nil
        let volume = Self.loudest * Float(level)
        target.withLock { $0 = volume }
        guard engine == nil else { return }

        let engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        let rate = Float(format.sampleRate > 0 ? format.sampleRate : 44_100)
        let target = self.target
        var gain: Float = 0, phase: Float = 0, breath: Float = 0, low: Float = 0
        var seed: UInt32 = 0x9E37_79B9

        let source = AVAudioSourceNode { _, _, frames, buffers -> OSStatus in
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
        let mono = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
        do {
            try engine.start()
            self.engine = engine
        } catch {
            // No output device; the pet just purrs silently.
        }
    }

    /// Fades out, then releases the audio device.
    func stop() {
        guard engine != nil, stopWork == nil else { return }
        target.withLock { $0 = 0 }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.engine?.stop()
                self?.engine = nil
                self?.stopWork = nil
            }
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }
}
