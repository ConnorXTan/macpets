import PetKit
import SwiftUI

/// The pet and its hearts and z's, redrawn every display frame from the
/// model's activity and the clock. Feet on the bottom edge, centred.
struct PetView: View {
    @ObservedObject var model: PetModel
    let petHeight: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                draw(in: &ctx, size: size, at: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .allowsHitTesting(false)
    }

    /// The pet's size in points: `petHeight` tall, as wide as the picture
    /// says, but never wider than the window.
    static func petSize(_ image: CGImage, height: Double, maxWidth: Double) -> CGSize {
        let aspect = Double(image.width) / Double(max(1, image.height))
        var size = CGSize(width: height * aspect, height: height)
        if size.width > maxWidth {
            size = CGSize(width: maxWidth, height: maxWidth / aspect)
        }
        return size
    }

    private func draw(in ctx: inout GraphicsContext, size: CGSize, at t: Double) {
        let sprite = model.sprite
        let pet = Self.petSize(sprite.image, height: petHeight, maxWidth: size.width - 16)
        let feet = CGPoint(x: size.width / 2, y: size.height - NotchWindow.footMargin)
        let pose = PetAnimator.pose(model.activity, time: t, since: model.activitySince)

        var body = ctx
        body.opacity = pose.opacity
        body.translateBy(x: feet.x, y: feet.y - pose.lift)
        body.rotate(by: .degrees(pose.rotation))
        body.scaleBy(x: pose.scaleX, y: pose.scaleY)
        let rect = CGRect(x: -pet.width / 2, y: -pet.height, width: pet.width, height: pet.height)
        let image = Image(decorative: sprite.image, scale: 1)
        if sprite.isCutout {
            body.addFilter(.shadow(color: .black.opacity(0.35), radius: 3, y: 2))
            body.draw(image, in: rect)
        } else {
            // A photo Vision couldn't cut out: framed like a polaroid.
            let frame = Path(roundedRect: rect, cornerRadius: 12)
            body.fill(frame.offsetBy(dx: 0, dy: 2), with: .color(.black.opacity(0.3)))
            body.clip(to: frame)
            body.draw(image, in: rect)
            body.stroke(frame, with: .color(.white.opacity(0.85)), lineWidth: 3)
        }

        // Hearts while petted, z's while asleep.
        let emitting: Floaters.Kind? = switch model.activity {
        case .petted: .heart
        case .sleepy: .zee
        default: nil
        }
        model.floaters.tick(at: t, emitting: emitting)
        let top = CGPoint(x: feet.x, y: feet.y - pet.height)
        for f in model.floaters.frames(at: t, width: pet.width) {
            var p = ctx
            p.opacity = f.opacity
            let text: Text = f.kind == .heart
                ? Text(Image(systemName: "heart.fill")).font(.system(size: 14 * f.scale)).foregroundColor(.pink)
                : Text("z").font(.system(size: 15 * f.scale, weight: .bold, design: .rounded)).foregroundColor(.white)
            p.draw(p.resolve(text), at: CGPoint(x: top.x + f.x, y: top.y - f.y))
        }
    }
}
