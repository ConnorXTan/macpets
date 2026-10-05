import AVFoundation
import CoreImage
import PetKit
import Vision

/// The front camera for the hand photo: a session to preview, about ten
/// Vision reads a second of where the hand (and face) are, and the latest
/// frame on demand.
///
/// Mirroring: frames reach Vision and the snapshot unmirrored, exactly as
/// the camera sees them (someone facing you). Only the preview layer is
/// mirrored, like FaceTime, so moving your hand left moves it left on screen.
final class HandCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum SetupError: Error { case noCamera }

    /// One Vision read of a frame.
    struct Reading {
        var pose: HandGuide.Pose?
        var face: CGRect?
        /// The frame's width over its height.
        var aspect: Double
    }

    let session = AVCaptureSession()
    /// Called on the main thread with each reading.
    var onReading: ((Reading) -> Void)?

    private let queue = DispatchQueue(label: "com.connortan.notchpet.handcamera")
    private let output = AVCaptureVideoDataOutput()
    private var configured = false
    // Touched only on `queue`.
    private var latest: CVPixelBuffer?
    private var lastRead: CFTimeInterval = 0
    private var reading = true

    /// Minimum time between Vision reads.
    static let readInterval: CFTimeInterval = 0.1

    /// Adds the front (built-in) camera, falling back to any camera.
    func configure() throws {
        guard !configured else { return }
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            ?? AVCaptureDevice.default(for: .video)
        guard let device, let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { throw SetupError.noCamera }
        session.beginConfiguration()
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        session.addInput(input)
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }
        // Pin the frames Vision and the snapshot get to unmirrored, rather
        // than trusting whatever the default is for this camera.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        session.commitConfiguration()
        configured = true
    }

    func start() {
        queue.async { [self] in
            reading = true
            latest = nil
            if !session.isRunning { session.startRunning() }
        }
    }

    /// Stops the camera (its light goes off) and drops the held frame.
    func stop() {
        queue.async { [self] in
            reading = false
            latest = nil
            if session.isRunning { session.stopRunning() }
        }
    }

    /// The latest frame as a full-resolution image, unmirrored, on the main
    /// thread. Stops the Vision reads so none arrive after the shot.
    func snapshot(_ done: @escaping (CGImage?) -> Void) {
        queue.async { [self] in
            reading = false
            var image: CGImage?
            if let buffer = latest {
                let ci = CIImage(cvPixelBuffer: buffer)
                image = CIContext().createCGImage(ci, from: ci.extent)
            }
            DispatchQueue.main.async { done(image) }
        }
    }

    // MARK: Frames (on `queue`)

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard reading, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        latest = buffer
        let now = CACurrentMediaTime()
        guard now - lastRead >= Self.readInterval else { return }
        lastRead = now
        let result = Self.read(buffer)
        DispatchQueue.main.async { [weak self] in self?.onReading?(result) }
    }

    /// Where the hand and face are in `buffer`. Slow-ish (tens of ms).
    static func read(_ buffer: CVPixelBuffer) -> Reading {
        let aspect = Double(CVPixelBufferGetWidth(buffer)) / Double(max(1, CVPixelBufferGetHeight(buffer)))
        let hands = VNDetectHumanHandPoseRequest()
        hands.maximumHandCount = 2
        let faces = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
        try? handler.perform([hands, faces])
        let pose = HandGuide.Pose.largest(hands.results ?? [], aspect: aspect)
        let face = (faces.results ?? []).max { $0.boundingBox.width < $1.boundingBox.width }?.boundingBox
        return Reading(pose: pose, face: face, aspect: aspect)
    }
}
