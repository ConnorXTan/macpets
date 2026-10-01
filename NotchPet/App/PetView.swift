import PetKit
import SwiftUI

/// The pet and its hearts and z's, redrawn every display frame from the
/// model's activity and the clock. Feet near the bottom edge, centred.
struct PetView: View {
    @ObservedObject var model: PetModel
    let petHeight: Double
    @AppStorage(Preferences.stillKey) private var still = false

    /// What a frame is drawn from, other than the clock and the particles.
    struct State {
        var sprite: PetModel.Sprite
        var activity: Mood.Activity
        /// Seconds on the drawing clock when `activity` began.
        var activitySince: Double
        var gloom: Double
        /// The hand that strokes the pet while it is petted; nil for none.
        var hand: HandLook?
        /// Only moves while petted; see `Preferences.stillKey`.
        var still = false
    }

    /// What the petting hand looks like: the built-in emoji, a picture of
    /// a hand (fingertips on its bottom edge), or a hand painted from the
    /// user's photo, cupped over the head, at several presses, all the same
    /// size (see `HandPainter.stages`), so it presses and wraps with each
    /// stroke.
    enum HandLook {
        case emoji
        case image(CGImage)
        case painted([CGImage])
    }

    /// How big painted hand stages are painted: twice (for Retina) the
    /// canvas of the tallest pet.
    static let paintedHandHeight = Int(2 * HandPainter.sizeToPet * 160.0)

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let state = State(sprite: model.sprite, activity: model.activity,
                                  activitySince: model.activitySince, gloom: model.gloom,
                                  hand: model.hand, still: still)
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
        let pose = PetAnimator.pose(state.activity, time: t, since: state.activitySince, gloom: gloom,
                                    still: state.still)
        // A still pet's gloom lines hang motionless too, unless it is petted.
        let idle = state.activity == .awake || state.activity == .sleepy
        let lineClock = state.still && idle ? 0 : t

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
        Self.gloomLines(&body, rect: rect, gloom: gloom, at: lineClock)

        if let look = state.hand, let hand = PetAnimator.hand(state.activity, time: t, since: state.activitySince) {
            // Rest on the pet's own outline under the hand, not its box.
            let across = 0.5 + hand.x
            let edge = PetCutout.top(of: sprite.topEdge, from: across - 0.15, to: across + 0.15)
            let top = feet.y - pose.lift - pet.height * pose.scaleY * (1 - edge)
            Self.hand(&ctx, hand, look: look, pet: pet, headX: feet.x, top: top)
        }

        // Hearts while petted, z's while asleep.
        let emitting: Floaters.Kind? = switch state.activity {
        case .petted: .heart
        case .sleepy where !state.still: .zee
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

    /// A hand stroking the pet, the on-screen twin of the one over the
    /// sensor: the palm-down hand emoji, or a captured hand. Its fingertips
    /// rest just below `top` (the pet's outline under the hand) and sink a
    /// little as it presses; it drops in and fades in as it arrives, and
    /// lifts and fades out as it leaves.
    private static func hand(_ ctx: inout GraphicsContext, _ hand: HandPose, look: HandLook, pet: CGSize,
                             headX: Double, top: Double) {
        let size = handSize(look, pet: pet)
        // The emoji's glyph has room under its fingers, so it sinks deeper
        // to look the same; a painted hand's fingertips are its bottom edge.
        let sink: Double
        switch look {
        case .emoji: sink = 0.16
        case .image, .painted: sink = 0.05
        }
        // A painted hand cups the head: its palm rests on top, and the
        // pictures press and wrap by themselves.
        let rest: Double
        if case .painted = look { rest = top - pet.height * 0.1 } else { rest = top + pet.height * sink + 4 * hand.press }
        let contact = CGPoint(x: headX + hand.x * pet.width, y: rest - (1 - hand.reach) * 0.4 * size.height)
        var h = ctx
        h.opacity = hand.reach
        h.translateBy(x: contact.x, y: contact.y)
        h.rotate(by: .degrees(hand.rotation))
        h.addFilter(.shadow(color: .black.opacity(0.28), radius: 3, y: 2))
        switch look {
        case .emoji:
            h.draw(h.resolve(Text("\u{1FAF3}").font(.system(size: size.height))), at: .zero, anchor: .bottom)
        case .image(let image):
            // Fingertips (the bottom centre) on the contact point.
            h.draw(Image(decorative: image, scale: 1),
                   in: CGRect(x: -size.width / 2, y: -size.height, width: size.width, height: size.height))
        case .painted(let stages):
            // The stage for how hard it presses, cross-faded with the next
            // so the fingers wrap smoothly. Every stage shares one frame,
            // with the palm at `HandPainter.contact` on the contact point.
            guard !stages.isEmpty else { return }
            let rect = CGRect(x: -HandPainter.contact.x * size.width, y: -HandPainter.contact.y * size.height,
                              width: size.width, height: size.height)
            let at = min(1, max(0, hand.press)) * Double(stages.count - 1)
            let lower = min(stages.count - 1, Int(at)), upper = min(stages.count - 1, lower + 1)
            let blend = at - Double(lower)
            h.drawLayer { layer in
                layer.opacity = 1 - blend
                layer.draw(Image(decorative: stages[lower], scale: 1), in: rect)
                guard blend > 0.001, upper != lower else { return }
                // Added, not laid over: a true mix of the two, opaque
                // wherever both are.
                layer.blendMode = .plusLighter
                layer.opacity = blend
                layer.draw(Image(decorative: stages[upper], scale: 1), in: rect)
            }
        }
    }

    /// The hand's size: for the emoji its font size (as the height), for a
    /// picture of a hand about 0.8 of the pet tall but no wider than the
    /// pet, for a painted hand its square canvas.
    private static func handSize(_ look: HandLook, pet: CGSize) -> CGSize {
        switch look {
        case .emoji:
            let size = min(pet.height, 1.2 * pet.width) * 0.75
            return CGSize(width: size, height: size)
        case .image(let image):
            return pictureSize(image, pet: pet)
        case .painted:
            // A square canvas around the cupped hand, scaled to the pet.
            let side = HandPainter.sizeToPet * pet.height
            return CGSize(width: side, height: side)
        }
    }

    /// A picture of a hand about 0.8 of the pet tall, no wider than the pet.
    private static func pictureSize(_ image: CGImage, pet: CGSize) -> CGSize {
        let aspect = Double(image.width) / Double(max(1, image.height))
        let height = min(0.8 * pet.height, pet.width / max(aspect, 0.01))
        return CGSize(width: height * aspect, height: height)
    }
}
