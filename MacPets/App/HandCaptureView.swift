import AVFoundation
import PetKit
import SwiftUI

/// The camera window's face: a live, mirrored preview with the pose to copy
/// drawn over it and one big line of coaching; then the hand painted from
/// the photo, resting on Mochi, to keep or retake.
struct HandCaptureView: View {
    @ObservedObject var model: HandCaptureModel

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text("Show Mac Pets your hand")
                    .font(Theme.rounded(20, .bold))
                    .foregroundStyle(Theme.ink)
                Text("Back of your hand to the camera, fingers up and together, beside your face.")
                    .font(Theme.rounded(12))
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)

            Group {
                switch model.stage {
                case .asking:
                    Stage(symbol: "camera.fill", title: "Asking for the camera…",
                          caption: "Mac Pets takes one photo of your hand. It stays on your Mac.")
                case .denied:
                    Stage(symbol: "video.slash.fill", title: "Mac Pets can't see the camera",
                          caption: "Allow Mac Pets under Privacy & Security › Camera, then open this again. "
                              + "You may need to quit and reopen Mac Pets.") {
                        Button("Open System Settings") { model.openPrivacySettings() }
                            .buttonStyle(SoftButtonStyle(prominent: true))
                    }
                case .noCamera:
                    Stage(symbol: "video.slash.fill", title: "No camera found",
                          caption: "Is another app using it? Close it and try again.") {
                        Button("Try again") { model.retake() }
                            .buttonStyle(SoftButtonStyle(prominent: true))
                    }
                case .live, .processing:
                    LiveStage(model: model)
                case .review(let hand):
                    ReviewStage(image: hand.image, retake: model.retake, use: { model.use(hand) })
                case .failed(let message):
                    Stage(symbol: "hand.raised.slash.fill", title: "That didn't work", caption: message) {
                        Button("Try again") { model.retake() }
                            .buttonStyle(SoftButtonStyle(prominent: true))
                    }
                }
            }
            .frame(maxHeight: .infinity)

            if case .review = model.stage {} else {
                Button("Cancel") { model.cancel() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(.top, 30)
        .padding(.bottom, 18)
        .padding(.horizontal, 18)
        .frame(width: HandCaptureController.size.width, height: HandCaptureController.size.height)
        .background(Theme.paper)
        .tint(Theme.berry)
    }
}

// MARK: Live

private struct LiveStage: View {
    @ObservedObject var model: HandCaptureModel

    private var ready: Bool { model.advice == .ready }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                CameraPreview(session: model.camera.session)
                HandGuideOverlay(pose: model.pose, ready: ready)
                if let n = model.countdown {
                    Text("\(n)")
                        .font(Theme.rounded(84, .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 8)
                        .id(n)
                        .transition(.scale(scale: 1.6).combined(with: .opacity))
                }
                if model.stage == .processing {
                    Color.black.opacity(0.45)
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("Drawing your hand…")
                            .font(Theme.rounded(14, .semibold)).foregroundStyle(.white)
                    }
                }
                Color.white.opacity(model.flash ? 0.9 : 0).allowsHitTesting(false)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: model.countdown)
            .aspectRatio(model.aspect, contentMode: .fit)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.15), radius: 10, y: 4)

            Text(model.stage == .processing ? "Nice one!" : model.advice.message)
                .font(Theme.rounded(20, .semibold))
                .foregroundStyle(ready ? Theme.mint : Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 52)
                .animation(.easeOut(duration: 0.15), value: model.advice)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

/// The pose to copy: a hand outline beside where the face usually is,
/// following whichever side the hand is on, plus dots on the fingertips
/// Vision is tracking. Everything is drawn in the mirrored preview's space,
/// so camera x becomes 1 - x (and Vision's y-up becomes y-down).
private struct HandGuideOverlay: View {
    let pose: HandGuide.Pose?
    let ready: Bool

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            // Preview-space position of a joint.
            let place = { (p: CGPoint) in CGPoint(x: (1 - p.x) * size.width, y: (1 - p.y) * size.height) }
            // A right hand raised shows on the preview's right; follow the
            // hand if it's on the left instead.
            let wrist = pose?.point(.wrist).map(place)
            let onLeft = (wrist?.x ?? size.width) < size.width / 2
            let height = size.height * 0.62
            let centre = CGPoint(x: size.width * (onLeft ? 0.26 : 0.74), y: size.height * 0.5)
            HandOutline(thumbOnLeft: onLeft)
                .stroke(ready ? Theme.mint : Color.white.opacity(0.85),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: ready ? [] : [8, 6]))
                .frame(width: height * 0.62, height: height)
                .position(centre)
                .shadow(color: .black.opacity(0.35), radius: 3)
                .animation(.easeOut(duration: 0.25), value: onLeft)
            if let pose {
                ForEach([HandGuide.Joint.wrist] + [.thumbTip, .indexTip, .middleTip, .ringTip, .littleTip],
                        id: \.self) { joint in
                    if let p = pose.point(joint) {
                        Circle()
                            .fill(ready ? Theme.mint : Color.white)
                            .frame(width: 8, height: 8)
                            .position(place(p))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A raised hand, back towards the viewer, fingers up and together, in a
/// unit box. `thumbOnLeft` picks which side the thumb sticks out.
private struct HandOutline: Shape {
    var thumbOnLeft: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        // Drawn with the thumb on the right, x in 0...1 and y 0 (top) to 1.
        let fingers: [(x: CGFloat, top: CGFloat)] = [(0.12, 0.13), (0.30, 0.02), (0.48, 0.05), (0.64, 0.14)]
        let fingerWidth: CGFloat = 0.17
        path.move(to: CGPoint(x: 0.15, y: 1.0))
        path.addLine(to: CGPoint(x: 0.12, y: 0.62))
        path.addLine(to: CGPoint(x: fingers[0].x, y: 0.48))
        for (i, f) in fingers.enumerated() {
            path.addLine(to: CGPoint(x: f.x, y: f.top + fingerWidth / 2))
            path.addArc(center: CGPoint(x: f.x + fingerWidth / 2, y: f.top + fingerWidth / 2), radius: fingerWidth / 2,
                        startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            // Together: only a shallow notch down to the next finger.
            let next = i + 1 < fingers.count ? fingers[i + 1].top : 0.34
            path.addLine(to: CGPoint(x: f.x + fingerWidth, y: max(f.top, next) + fingerWidth / 2 + 0.06))
        }
        path.addLine(to: CGPoint(x: 0.81, y: 0.42))
        // The thumb, angled out.
        path.addLine(to: CGPoint(x: 0.81, y: 0.56))
        path.addLine(to: CGPoint(x: 0.93, y: 0.40))
        path.addQuadCurve(to: CGPoint(x: 0.99, y: 0.50), control: CGPoint(x: 1.0, y: 0.40))
        path.addLine(to: CGPoint(x: 0.84, y: 0.76))
        path.addLine(to: CGPoint(x: 0.76, y: 0.84))
        path.addLine(to: CGPoint(x: 0.74, y: 1.0))
        var transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width, y: rect.height)
        if thumbOnLeft {
            transform = transform.translatedBy(x: 1, y: 0).scaledBy(x: -1, y: 1)
        }
        return path.applying(transform)
    }
}

/// The camera, mirrored like a mirror (or FaceTime).
private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: Review

private struct ReviewStage: View {
    let image: CGImage
    let retake: () -> Void
    let use: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.13, green: 0.10, blue: 0.10))
                // The hand reaching down onto Mochi, the way it will pet.
                VStack(spacing: -26) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxWidth: 110, maxHeight: 150)
                        .zIndex(1)
                    if let mochi = MochiPreview.image {
                        Image(decorative: mochi, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(height: 96)
                    }
                }
                .padding(.vertical, 14)
            }
            .frame(height: 260)
            .accessibilityLabel("Your hand, drawn from the photo")

            HStack(spacing: 10) {
                Button("Retake", action: retake)
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Use this hand", action: use)
                    .buttonStyle(SoftButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

private enum MochiPreview {
    static let image = DefaultPet.image(size: 240)
}

// MARK: Messages

/// A centred symbol, a title, a caption and an optional button.
private struct Stage<Actions: View>: View {
    let symbol: String
    let title: String
    let caption: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Theme.berry)
                .frame(width: 60, height: 60)
                .background(Theme.wash, in: Circle())
            Text(title)
                .font(Theme.rounded(17, .semibold))
                .foregroundStyle(Theme.ink)
            Text(caption)
                .font(Theme.rounded(13))
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 340)
            actions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension Stage where Actions == EmptyView {
    init(symbol: String, title: String, caption: String) {
        self.init(symbol: symbol, title: title, caption: caption) { EmptyView() }
    }
}
