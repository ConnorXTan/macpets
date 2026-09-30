import AppKit
import AVFoundation
import PetKit
import SwiftUI

/// The camera window that photographs the user's own hand for the petting
/// hand: live preview with a guide, coaching until the pose is right, a
/// 3-2-1 self-timer, then the hand painted from the photo to accept or
/// retake.
@MainActor enum HandCaptureWindow {
    private static var current: HandCaptureController?

    /// Opens the camera window; calls `done` with the painted hand (fingertips down, transparent) or nil if cancelled.
    static func present(done: @escaping (PaintedHand?) -> Void) {
        // One camera window at a time; a second request replaces the first
        // (which is told it was cancelled).
        current?.close()
        let controller = HandCaptureController { image in
            current = nil
            done(image)
        }
        current = controller
        controller.show()
    }
}

/// Owns the window and hands `done` its answer exactly once, however the
/// window goes away.
@MainActor
final class HandCaptureController: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 480, height: 470)

    private let model = HandCaptureModel()
    private let window: NSWindow
    private var done: ((PaintedHand?) -> Void)?

    init(done: @escaping (PaintedHand?) -> Void) {
        self.done = done
        window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                          styleMask: [.titled, .closable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        super.init()
        window.title = "Your hand"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = Theme.nsPaper
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.delegate = self
        window.contentView = NSHostingView(rootView: HandCaptureView(model: model))
        model.finish = { [weak self] image in self?.finish(image) }
    }

    func show() {
        position()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        model.start()
    }

    func close() {
        window.close()
    }

    /// Centred just under the notch: that's where the camera is, so the
    /// user looks at it while watching the preview.
    private func position() {
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else {
            window.center()
            return
        }
        window.setFrameOrigin(NSPoint(x: visible.midX - Self.size.width / 2,
                                      y: visible.maxY - Self.size.height - 10))
    }

    private func finish(_ hand: PaintedHand?) {
        guard let done else { return }
        self.done = nil
        model.stop()
        window.close()
        done(hand)
    }

    func windowWillClose(_ notification: Notification) {
        model.stop()
        finish(nil)
    }
}

/// The window's state machine.
@MainActor
final class HandCaptureModel: ObservableObject {
    enum Stage: Equatable {
        /// Waiting for the user to answer the camera prompt.
        case asking
        case denied
        case noCamera
        case live
        case processing
        case review(PaintedHand)
        case failed(String)
    }

    @Published private(set) var stage = Stage.asking
    @Published private(set) var advice = HandGuide.Advice.noHand
    /// The latest hand, for the guide dots (camera coordinates).
    @Published private(set) var pose: HandGuide.Pose?
    /// 3, 2, 1 while the self-timer runs.
    @Published private(set) var countdown: Int?
    @Published private(set) var flash = false
    /// The frame's width over its height, for the preview's shape.
    @Published private(set) var aspect: Double = 16.0 / 9.0

    let camera = HandCamera()
    var finish: ((PaintedHand?) -> Void)?

    private var shutter = HandShutter()
    private var previous: HandGuide.Pose?
    private var running = false

    init() {
        camera.onReading = { [weak self] reading in
            MainActor.assumeIsolated { self?.take(reading) }
        }
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startCamera()
        case .notDetermined:
            stage = .asking
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        if granted { self.startCamera() } else { self.stage = .denied }
                    }
                }
            }
        default:
            stage = .denied
        }
    }

    func stop() {
        running = false
        camera.stop()
    }

    func retake() {
        startCamera()
    }

    func use(_ hand: PaintedHand) {
        finish?(hand)
    }

    func cancel() {
        finish?(nil)
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private func startCamera() {
        do {
            try camera.configure()
        } catch {
            stage = .noCamera
            return
        }
        shutter.reset()
        previous = nil
        pose = nil
        countdown = nil
        advice = .noHand
        stage = .live
        running = true
        camera.start()
    }

    private func take(_ reading: HandCamera.Reading) {
        guard running, stage == .live else { return }
        aspect = reading.aspect
        // The palm/back check stays off: Vision's chirality is too often
        // wrong to hold the shutter on (see HandGuide.facesCamera). The
        // prompt asks for the back of the hand instead.
        let now = HandGuide.advise(reading.pose, previous: previous, face: reading.face)
        previous = reading.pose
        pose = reading.pose
        advice = now
        switch shutter.update(ready: now == .ready, at: CACurrentMediaTime()) {
        case .waiting, .settling:
            countdown = nil
        case .countdown(let n):
            countdown = n
        case .fire:
            countdown = nil
            shoot(hint: reading.pose)
        }
    }

    private func shoot(hint: HandGuide.Pose?) {
        running = false
        withAnimation(.easeOut(duration: 0.05)) { flash = true }
        withAnimation(.easeOut(duration: 0.5).delay(0.08)) { flash = false }
        NSSound(named: "Tink")?.play()
        camera.snapshot { [weak self] photo in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Camera off while we paint and while they look it over.
                self.camera.stop()
                guard let photo else {
                    self.stage = .failed("The camera didn't give us a picture. Try again?")
                    return
                }
                self.stage = .processing
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = Result { try HandPainter.paint(from: photo, hint: hint) }
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            guard self.stage == .processing else { return }
                            switch result {
                            case .success(let hand): self.stage = .review(hand)
                            case .failure(let error):
                                self.stage = .failed((error as? HandCutout.Failure)?.message
                                    ?? HandCutout.Failure.noHand.message)
                            }
                        }
                    }
                }
            }
        }
    }
}
