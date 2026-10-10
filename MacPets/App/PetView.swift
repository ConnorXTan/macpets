import PetKit
import SwiftUI

/// The pet and its hearts and z's, redrawn every display frame from the
/// model's activity and the clock. Feet near the bottom edge, centred.
struct PetView: View {
    @ObservedObject var model: PetModel
    let petHeight: Double
    /// A portrait of the pet (in Settings or the menu bar panel) rather than
    /// the pet under the notch: no "+1"s.
    var isPreview = false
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
    /// user's photo at several curls, relaxed to pressing, all the same size
    /// (see `HandPainter.stages`), so its fingers flex with each stroke.
    enum HandLook {
        case emoji
        case image(CGImage)
        case painted([CGImage])
    }

    /// How tall painted hand stages are painted: twice the tallest a hand
    /// is drawn (0.8 of the largest pet, 160 points), which covers Retina.
    static let paintedHandHeight = Int(2 * 0.8 * 160.0)

    var body: some View {
        // As often as what the pet is doing needs (`DrawRate`): 60 frames a
        // second for petting, hearts and hops, fewer for breathing and
        // sleep, none while it stands still or can't be seen. A portrait in
        // Settings or the menu panel is drawn whatever the pet's window does.
        let rate = model.drawRate
        let paused = rate == .stopped || (!isPreview && !model.petShown)
        // Rendered here, when the pet changes, never inside a frame.
        let body = PetBody.image(model.sprite, height: petHeight, gloom: model.gloom)
        TimelineView(.animation(minimumInterval: rate.interval, paused: paused)) { timeline in
            Canvas { ctx, size in
                let state = State(sprite: model.sprite, activity: model.activity,
                                  activitySince: model.activitySince, gloom: model.gloom,
                                  hand: model.hand, still: still)
                Self.draw(in: &ctx, size: size, at: timeline.date.timeIntervalSinceReferenceDate,
                          state: state, floaters: &model.floaters,
                          bursts: isPreview ? XPBursts() : model.xpBursts, petHeight: petHeight, body: body)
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

    /// The pet at rest in `rect`: its picture with a drop shadow (a cut-out)
    /// or a polaroid frame (a whole photo), and the colour a lonely pet loses.
    static func drawBody(_ body: inout GraphicsContext, sprite: PetModel.Sprite, rect: CGRect, gloom: Double) {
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
    /// `body` is the pet already rendered (`PetBody`); without it the body
    /// is drawn from scratch, filters and all.
    static func draw(in ctx: inout GraphicsContext, size: CGSize, at t: Double, state: State,
                     floaters: inout Floaters, bursts: XPBursts = XPBursts(), petHeight: Double,
                     body rendered: PetBody.Rendered? = nil) {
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
        if let rendered, rendered.matches(sprite, size: pet) {
            let m = PetBody.margin
            body.draw(Image(decorative: rendered.image, scale: PetBody.scale), in: rect.insetBy(dx: -m, dy: -m))
        } else {
            var live = body
            Self.drawBody(&live, sprite: sprite, rect: rect, gloom: gloom)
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
        // Pictures, not text: see `Sprites`.
        let heart = Sprites.heart().map { Image(decorative: $0, scale: Sprites.scale) }
        let zee = Sprites.zee().map { Image(decorative: $0, scale: Sprites.scale) }
        for f in floaters.frames(at: t, width: pet.width) {
            guard let picture = f.kind == .heart ? heart : zee else { continue }
            var p = ctx
            p.opacity = f.opacity
            p.translateBy(x: top.x + f.x, y: top.y - f.y)
            p.scaleBy(x: f.scale, y: f.scale)
            p.draw(picture, at: .zero)
        }

        // "+1"s all around the pet as it earns XP.
        let center = CGPoint(x: feet.x, y: feet.y - pet.height / 2)
        for f in bursts.frames(at: t, width: pet.width, height: pet.height) {
            Self.burst(&ctx, f, at: center, petHeight: pet.height)
        }
    }

    /// The burst pastels: pink, peach, butter, mint, sky, lavender.
    static let burstTints: [NSColor] = [
        NSColor(srgbRed: 1.00, green: 0.45, blue: 0.68, alpha: 1), NSColor(srgbRed: 1.00, green: 0.60, blue: 0.35, alpha: 1),
        NSColor(srgbRed: 0.98, green: 0.76, blue: 0.20, alpha: 1), NSColor(srgbRed: 0.25, green: 0.80, blue: 0.55, alpha: 1),
        NSColor(srgbRed: 0.30, green: 0.62, blue: 0.98, alpha: 1), NSColor(srgbRed: 0.62, green: 0.45, blue: 0.98, alpha: 1),
    ]

    /// One "+1": a chubby rounded number in a pastel, outlined in white so it
    /// reads on any wallpaper, with a sparkle twinkling at its shoulder.
    private static func burst(_ ctx: inout GraphicsContext, _ f: XPBursts.Frame, at center: CGPoint,
                              petHeight: Double) {
        let size = min(18, max(12, petHeight * 0.16))
        let tint = burstTints[f.tint % burstTints.count]
        var b = ctx
        b.opacity = f.opacity
        b.translateBy(x: center.x + f.x, y: center.y - f.y)
        b.rotate(by: .degrees(f.rotation))
        b.scaleBy(x: f.scale, y: f.scale)

        // Pictures, not text: see `Sprites`.
        if let label = Sprites.points(f.points, size: size, color: tint) {
            b.draw(Image(decorative: label, scale: Sprites.scale), at: .zero)
        }
        guard let star = Sprites.sparkle(size: size, color: tint) else { return }
        var sparkle = b
        sparkle.opacity = f.opacity * (0.45 + 0.55 * f.twinkle)
        sparkle.translateBy(x: size * 0.95, y: -size * 0.6)
        sparkle.scaleBy(x: 0.5 + 0.2 * f.twinkle, y: 0.5 + 0.2 * f.twinkle)
        sparkle.draw(Image(decorative: star, scale: Sprites.scale), at: .zero)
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
        let rest = top + pet.height * sink + 4 * hand.press
        let contact = CGPoint(x: headX + hand.x * pet.width, y: rest - (1 - hand.reach) * 0.8 * size.height)
        var h = ctx
        h.opacity = hand.reach
        h.translateBy(x: contact.x, y: contact.y)
        h.rotate(by: .degrees(hand.rotation))
        h.addFilter(.shadow(color: .black.opacity(0.28), radius: 3, y: 2))
        switch look {
        case .emoji:
            // A picture, not text: see `Sprites`.
            if let emoji = Sprites.emoji("\u{1FAF3}", size: size.height) {
                h.draw(Image(decorative: emoji, scale: Sprites.scale), at: .zero, anchor: .bottom)
            }
        case .image(let image):
            // Fingertips (the bottom centre) on the contact point.
            h.draw(Image(decorative: image, scale: 1),
                   in: CGRect(x: -size.width / 2, y: -size.height, width: size.width, height: size.height))
        case .painted(let stages):
            // The stage for how hard it presses, cross-faded with the next
            // so the fingers flex smoothly. Every stage has its lowest
            // fingertip on the bottom edge, so the contact point holds.
            guard !stages.isEmpty else { return }
            let rect = CGRect(x: -size.width / 2, y: -size.height, width: size.width, height: size.height)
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
    /// captured hand about 0.8 of the pet tall, but no wider than the pet.
    private static func handSize(_ look: HandLook, pet: CGSize) -> CGSize {
        switch look {
        case .emoji:
            let size = min(pet.height, 1.2 * pet.width) * 0.75
            return CGSize(width: size, height: size)
        case .image(let image):
            return pictureSize(image, pet: pet)
        case .painted(let stages):
            guard let first = stages.first else { return .zero }
            return pictureSize(first, pet: pet)
        }
    }

    /// A picture of a hand about 0.8 of the pet tall, no wider than the pet.
    private static func pictureSize(_ image: CGImage, pet: CGSize) -> CGSize {
        let aspect = Double(image.width) / Double(max(1, image.height))
        let height = min(0.8 * pet.height, pet.width / max(aspect, 0.01))
        return CGSize(width: height * aspect, height: height)
    }
}

/// The pet's body as it stands, rendered once: picture, drop shadow and the
/// colour a lonely pet loses. Every frame draws this image moved, tilted and
/// squashed by the pose, instead of an offscreen pass and a blur 60 times a
/// second. Rendered again when the picture, its size or the gloom (in 2%
/// steps) changes; the few most recent are kept, for the pet on screen and
/// its portraits in Settings and the menu panel.
@MainActor
enum PetBody {
    struct Rendered {
        let image: CGImage
        /// What it was rendered from: the very picture, at this size.
        let source: CGImage
        let size: CGSize
        let gloom: Int

        func matches(_ sprite: PetModel.Sprite, size: CGSize) -> Bool {
            source === sprite.image && self.size == size
        }
    }

    /// Room around the pet for its shadow, in points.
    static let margin = 8.0
    static let scale = 2.0
    private static var kept: [Rendered] = []

    static func image(_ sprite: PetModel.Sprite, height: Double, gloom: Double) -> Rendered? {
        let size = PetView.petSize(sprite.image, height: height, maxWidth: NotchWindow.maxPetWidth(height))
        let step = Int((gloom * 50).rounded())
        if let hit = kept.first(where: { $0.matches(sprite, size: size) && $0.gloom == step }) { return hit }
        let g = Double(step) / 50
        let canvas = Canvas { ctx, frame in
            var body = ctx
            let rect = CGRect(x: margin, y: margin, width: size.width, height: size.height)
            PetView.drawBody(&body, sprite: sprite, rect: rect, gloom: g)
        }
        .frame(width: size.width + 2 * margin, height: size.height + 2 * margin)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        let rendered = Rendered(image: image, source: sprite.image, size: size, gloom: step)
        kept.insert(rendered, at: 0)
        if kept.count > 4 { kept.removeLast() }
        return rendered
    }
}
