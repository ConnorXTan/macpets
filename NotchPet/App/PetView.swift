import PetKit
import SwiftUI

/// The pet and its hearts and z's, redrawn every display frame from the
/// model's activity and the clock. Feet near the bottom edge, centred.
struct PetView: View {
    @ObservedObject var model: PetModel
    let petHeight: Double

    /// What a frame is drawn from, other than the clock and the particles.
    struct State {
        var sprite: PetModel.Sprite
        var activity: Mood.Activity
        /// Seconds on the drawing clock when `activity` began.
        var activitySince: Double
        var gloom: Double
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let state = State(sprite: model.sprite, activity: model.activity,
                                  activitySince: model.activitySince, gloom: model.gloom)
                Self.draw(in: &ctx, size: size, at: timeline.date.timeIntervalSinceReferenceDate,
                          state: state, floaters: &model.floaters, petHeight: petHeight)
            }
        }
        .allowsHitTesting(false)
    }

    /// The pet's size and where its feet stand in a canvas of `size`.
    static func layout(_ image: CGImage, in size: CGSize, petHeight: Double) -> (pet: CGSize, feet: CGPoint) {
        let pet = petSize(image, height: petHeight, maxWidth: NotchWindow.maxPetWidth(petHeight))
        return (pet, CGPoint(x: size.width / 2, y: size.height - NotchWindow.feetInset(pet)))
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

    /// A grey-blue cloud over the top half, the "dark mood" shading.
    private static func shade(_ ctx: inout GraphicsContext, rect: CGRect, gloom: Double) {
        guard gloom > 0 else { return }
        let slate = Color(red: 0.24, green: 0.26, blue: 0.38)
        ctx.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [slate.opacity(0.55 * gloom), slate.opacity(0)]),
            startPoint: CGPoint(x: rect.midX, y: rect.minY),
            endPoint: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.6)))
    }

    /// Manga gloom lines hanging over the pet's head, swaying a little.
    /// Dark with a pale halo so they read on a black cat and a white one.
    private static func gloomLines(_ ctx: inout GraphicsContext, rect: CGRect, gloom: Double, at t: Double) {
        guard gloom > 0.01 else { return }
        let lengths = [0.30, 0.42, 0.26, 0.46, 0.34, 0.28]
        for (i, length) in lengths.enumerated() {
            let k = Double(i) / Double(lengths.count - 1)
            let x = rect.midX + rect.width * (-0.3 + 0.6 * k) + 0.8 * sin(t * 1.3 + Double(i))
            let top = rect.minY + rect.height * 0.03
            // Lines grow down from the top as the gloom deepens.
            let bottom = top + rect.height * length * (0.4 + 0.6 * gloom)
            var line = Path()
            line.move(to: CGPoint(x: x, y: top))
            line.addLine(to: CGPoint(x: x, y: bottom))
            let shimmer = 0.8 + 0.2 * sin(t * 1.7 + Double(i) * 0.9)
            ctx.stroke(line, with: .color(.white.opacity(0.22 * gloom * shimmer)),
                       style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            ctx.stroke(line, with: .color(Color(red: 0.20, green: 0.21, blue: 0.32).opacity(0.95 * gloom * shimmer)),
                       style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }

    /// One frame at time `t`: a pure function of `state` and the clock, apart
    /// from `floaters`, which it advances (call once per frame, in order).
    static func draw(in ctx: inout GraphicsContext, size: CGSize, at t: Double, state: State,
                     floaters: inout Floaters, petHeight: Double) {
        let sprite = state.sprite
        let (pet, feet) = layout(sprite.image, in: size, petHeight: petHeight)
        let gloom = state.gloom
        let pose = PetAnimator.pose(state.activity, time: t, since: state.activitySince, gloom: gloom)

        var body = ctx
        body.opacity = pose.opacity
        body.translateBy(x: feet.x, y: feet.y - pose.lift)
        body.rotate(by: .degrees(pose.rotation))
        body.scaleBy(x: pose.scaleX, y: pose.scaleY)
        let rect = CGRect(x: -pet.width / 2, y: -pet.height, width: pet.width, height: pet.height)
        let image = Image(decorative: sprite.image, scale: 1)
        if gloom > 0 {
            // The colour drains out of a lonely pet.
            body.addFilter(.saturation(1 - 0.85 * gloom))
            body.addFilter(.brightness(-0.06 * gloom))
        }
        if sprite.isCutout {
            body.addFilter(.shadow(color: .black.opacity(0.35), radius: 3, y: 2))
            body.drawLayer { layer in
                layer.draw(image, in: rect)
                // Shade only where the pet is, not the air around it.
                layer.blendMode = .sourceAtop
                Self.shade(&layer, rect: rect, gloom: gloom)
            }
        } else {
            // A photo Vision couldn't cut out: framed like a polaroid.
            let frame = Path(roundedRect: rect, cornerRadius: 12)
            body.fill(frame.offsetBy(dx: 0, dy: 2), with: .color(.black.opacity(0.3)))
            var photo = body
            photo.clip(to: frame)
            photo.draw(image, in: rect)
            Self.shade(&photo, rect: rect, gloom: gloom)
            body.stroke(frame, with: .color(.white.opacity(0.85)), lineWidth: 3)
        }
        Self.gloomLines(&body, rect: rect, gloom: gloom, at: t)

        if let hand = PetAnimator.hand(state.activity, time: t, since: state.activitySince) {
            // Rest on the pet's own outline under the hand, not its box.
            let across = 0.5 + hand.x
            let edge = PetCutout.top(of: sprite.topEdge, from: across - 0.15, to: across + 0.15)
            let top = feet.y - pose.lift - pet.height * pose.scaleY * (1 - edge)
            Self.hand(&ctx, hand, pet: pet, headX: feet.x, top: top)
        }

        // Hearts while petted, z's while asleep.
        let emitting: Floaters.Kind? = switch state.activity {
        case .petted: .heart
        case .sleepy: .zee
        default: nil
        }
        floaters.tick(at: t, emitting: emitting)
        let top = CGPoint(x: feet.x, y: feet.y - pet.height)
        for f in floaters.frames(at: t, width: pet.width) {
            var p = ctx
            p.opacity = f.opacity
            let text: Text = f.kind == .heart
                ? Text(Image(systemName: "heart.fill")).font(.system(size: 14 * f.scale)).foregroundColor(.pink)
                : Text("z").font(.system(size: 15 * f.scale, weight: .bold, design: .rounded)).foregroundColor(.white)
            p.draw(p.resolve(text), at: CGPoint(x: top.x + f.x, y: top.y - f.y))
        }
    }

    /// A hand reaching down out of the notch to stroke the pet, the on-screen
    /// twin of the one over the sensor. Fingertips rest just below `top`
    /// (the pet's outline under the hand) and sink a little as it presses;
    /// the sleeve runs up off the top of the window.
    private static func hand(_ ctx: inout GraphicsContext, _ hand: HandPose, pet: CGSize,
                             headX: Double, top: Double) {
        let w = min(pet.height, 1.2 * pet.width) * 0.6
        let rest = top + pet.height * 0.07 + 4 * hand.press
        // Fully raised, the fingertips are above the top of the window.
        let tip = CGPoint(x: headX + hand.x * pet.width,
                          y: rest - (1 - hand.reach) * (rest + w * 0.2))
        var h = ctx
        h.translateBy(x: tip.x, y: tip.y)
        h.rotate(by: .degrees(hand.rotation))
        h.addFilter(.shadow(color: .black.opacity(0.28), radius: 3, y: 2))

        // Drawn with the fingertips at the origin, pointing down.
        var shape = Path()
        shape.addRoundedRect(in: CGRect(x: -0.34 * w, y: -1.3 * w, width: 0.68 * w, height: 0.6 * w),
                             cornerSize: .zero)
        shape.addRoundedRect(in: CGRect(x: -0.5 * w, y: -1.0 * w, width: w, height: 0.72 * w),
                             cornerSize: CGSize(width: 0.24 * w, height: 0.24 * w))
        let fingers: [(x: Double, tip: Double)] = [(-0.36, -0.12), (-0.12, -0.03), (0.12, 0), (0.36, -0.07)]
        let fw = 0.25 * w
        for f in fingers {
            let bottom = f.tip * w
            shape.addRoundedRect(in: CGRect(x: f.x * w - fw / 2, y: -0.5 * w, width: fw, height: bottom + 0.5 * w),
                                 cornerSize: CGSize(width: fw / 2, height: fw / 2))
        }
        var thumb = Path(roundedRect: CGRect(x: -fw / 2, y: 0, width: fw, height: 0.44 * w),
                         cornerSize: CGSize(width: fw / 2, height: fw / 2))
        thumb = thumb.applying(CGAffineTransform(rotationAngle: -.pi / 5)
            .concatenating(CGAffineTransform(translationX: 0.44 * w, y: -0.74 * w)))
        shape.addPath(thumb)
        // A sweater sleeve up into the notch, with a ribbed cuff at the wrist.
        let sleeve = Path(CGRect(x: -0.46 * w, y: -4000, width: 0.92 * w, height: 4000 - 1.12 * w))
        let cuff = Path(roundedRect: CGRect(x: -0.5 * w, y: -1.34 * w, width: w, height: 0.26 * w),
                        cornerSize: CGSize(width: 0.08 * w, height: 0.08 * w))

        let skin = Color(red: 0.98, green: 0.80, blue: 0.67)
        let outline = Color(red: 0.78, green: 0.54, blue: 0.42)
        let knit = Color(red: 0.55, green: 0.62, blue: 0.86)
        let knitEdge = Color(red: 0.36, green: 0.42, blue: 0.66)
        // Outline first and the fill over it, so only the silhouette's edge
        // shows, not the seams between palm and fingers.
        h.stroke(shape, with: .color(outline), lineWidth: 2.4)
        h.fill(shape, with: .color(skin))
        h.stroke(sleeve, with: .color(knitEdge), lineWidth: 2.4)
        h.fill(sleeve, with: .color(knit))
        h.stroke(cuff, with: .color(knitEdge), lineWidth: 2.4)
        h.fill(cuff, with: .color(knit))
        for i in 1..<6 {
            let x = -0.5 * w + Double(i) * w / 6
            var rib = Path()
            rib.move(to: CGPoint(x: x, y: -1.3 * w))
            rib.addLine(to: CGPoint(x: x, y: -1.12 * w))
            h.stroke(rib, with: .color(knitEdge.opacity(0.5)), lineWidth: 1)
        }
        // Knuckle creases.
        for f in fingers.dropFirst().dropLast() {
            var crease = Path()
            crease.move(to: CGPoint(x: f.x * w - fw * 0.28, y: -0.36 * w))
            crease.addQuadCurve(to: CGPoint(x: f.x * w + fw * 0.28, y: -0.36 * w),
                                control: CGPoint(x: f.x * w, y: -0.32 * w))
            h.stroke(crease, with: .color(outline.opacity(0.55)), lineWidth: 1)
        }
    }
}
