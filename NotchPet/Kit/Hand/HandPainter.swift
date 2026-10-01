import CoreGraphics
import Foundation

/// Paints the petting hand from a `HandProfile`: a hand seen from the side,
/// cupped over the pet's head the way people pet animals. The forearm
/// comes in from the top left and fades out past the wrist, the back of the
/// hand arches over, the fingers curl down the far side of the head and the
/// thumb runs along under the palm. Smooth silhouettes with soft gradient
/// shading, lit from the top left, in the skin tones the profile measured;
/// a polished illustration rather than a photo. CoreGraphics only;
/// deterministic.
///
/// Every picture is a square canvas; the palm rests on the pet at
/// `contact`, and the canvas is `sizeToPet` times the pet's height.
public enum HandPainter {
    /// Which painter drew a saved hand. Bump it whenever the painting
    /// changes, so hands saved with a profile are painted again (see
    /// `HandStore`). 1 was the first painter (nothing stored); 2 the back of
    /// a hand, fingers down, with a curl; 3 the cupped hand from the side.
    public static let version = 3

    /// How hard a still picture of the hand (the library's tile) presses.
    public static let tileCurl = 0.3
    /// How many press stages `stages` paints by default.
    public static let stageCount = 6

    /// Where the palm rests on the pet's head, as a fraction of the canvas
    /// (x right, y down).
    public static let contact = CGPoint(x: 330.0 / 512, y: 262.0 / 512)
    /// The canvas's side over the pet's height.
    public static let sizeToPet = 1.7

    /// A transparent square picture `height` pixels a side. `curl` runs from
    /// 0, resting, to 1, pressing: the hand sinks a little and the fingers
    /// wrap further round the head. Every curl is painted in the same frame,
    /// so the pictures can be swapped as the hand presses.
    public static func render(_ profile: HandProfile, height: Int = 512, curl: Double = tileCurl) -> CGImage {
        Cupped(profile.clamped(), size: max(48, height), press: min(1, max(0, curl))).paint()
    }

    /// `count` pictures of the hand pressing from 0 to 1, as `render` paints
    /// them, all the same size. Painted in parallel; call off the main thread.
    public static func stages(_ profile: HandProfile, height: Int, count: Int = stageCount) -> [CGImage] {
        let n = max(2, count)
        var images = [CGImage?](repeating: nil, count: n)
        images.withUnsafeMutableBufferPointer { out in
            DispatchQueue.concurrentPerform(iterations: n) { k in
                out[k] = render(profile, height: height, curl: Double(k) / Double(n - 1))
            }
        }
        return images.compactMap { $0 }
    }

    /// The hand in `photo`, measured and painted: what importing a photo
    /// or the camera produces. Slow (Vision); call it off the main thread.
    /// Throws `HandCutout.Failure.noHand` when there's no hand to measure.
    public static func paint(from photo: CGImage, hint: HandGuide.Pose? = nil) throws -> PaintedHand {
        let profile = try HandProfile.measure(photo, hint: hint)
        return PaintedHand(image: render(profile), profile: profile)
    }

    /// Nail colours for a skin: lighter than it and in its own warm hue,
    /// nudged towards pink and never into violet, from fair to deep skin.
    static func nailTones(_ lab: Lab) -> (bed: HandProfile.Colour, moon: HandProfile.Colour, tip: HandProfile.Colour) {
        let chroma = hypot(lab.a, lab.b), hue = atan2(lab.b, lab.a) * 180 / .pi
        let lift = 5 + 0.16 * max(0, 80 - lab.l)
        let bedHue = max(36, hue - 8)
        let bed = Lab(l: min(88, lab.l + lift), chroma: chroma * 0.82 + 3, hue: bedHue)
        let moon = Lab(l: min(92, lab.l + lift + 8), chroma: chroma * 0.5 + 2, hue: hue + 4)
        let tip = Lab(l: min(93, lab.l + lift + 16), chroma: max(6, chroma * 0.4), hue: max(hue, 66))
        return (bed.colour, moon.colour, tip.colour)
    }
}

/// A painted hand and the measurements it was painted from.
public struct PaintedHand: Equatable {
    public var image: CGImage
    public var profile: HandProfile

    public init(image: CGImage, profile: HandProfile) {
        self.image = image
        self.profile = profile
    }
}

// MARK: - The cupped hand

/// One picture of the cupped hand. Drawn in a 512-unit design space (y
/// down) scaled to the canvas.
struct Cupped {
    let size: Int
    let press: Double
    let skin: RGB, shadow: RGB, light: RGB, warm: RGB, deep: RGB, nail: RGB

    struct RGB {
        var r, g, b: Double
        init(r: Double, g: Double, b: Double) { (self.r, self.g, self.b) = (r, g, b) }
        init(_ c: HandProfile.Colour) { (r, g, b) = (c.red, c.green, c.blue) }
        func cg(_ a: Double = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
        func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
    }

    init(_ profile: HandProfile, size: Int, press: Double) {
        self.size = size
        self.press = press
        skin = RGB(profile.skin)
        shadow = RGB(profile.shadow)
        light = RGB(profile.highlight)
        warm = skin.mix(RGB(r: 0.80, g: 0.42, b: 0.36), 0.45)
        deep = shadow.mix(RGB(r: 0.25, g: 0.12, b: 0.10), 0.45)
        nail = RGB(HandPainter.nailTones(Lab(profile.skin)).bed)
    }

    private static let space = CGColorSpaceCreateDeviceRGB()

    func paint() -> CGImage {
        let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: Self.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let s = Double(size) / 512
        // y down, in design units.
        ctx.translateBy(x: 0, y: Double(size))
        ctx.scaleBy(x: s, y: -s)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        draw(ctx)
        fadeForearm(ctx)
        return ctx.makeImage()!
    }

    // MARK: Shapes

    /// One finger from the side: from the knuckle over the back of the
    /// finger, round the tip and back along the pad to its base. `wrap` is
    /// how far it curls round the head.
    func finger(dx: Double, dy: Double, scale: Double, wrap w: Double) -> CGPath {
        let pts: [(Double, Double)] = [
            (400, 128), (436, 150), (458, 186 + 4 * w), (462, 226 + 8 * w), (452, 262 + 12 * w),
            (434 - 6 * w, 288 + 14 * w), (414 - 6 * w, 290 + 14 * w), (406 - 4 * w, 270 + 12 * w),
            (414, 238 + 8 * w), (412, 206 + 4 * w), (396, 184), (372, 176),
        ]
        return Self.smooth(pts.map { CGPoint(x: 400 + ($0.0 - 400) * scale + dx, y: 128 + ($0.1 - 128) * scale + dy) })
    }

    /// The forearm and the hand up to the knuckles: the back on top, the
    /// cupped palm beneath.
    static let body = smooth([
        (120, -160), (200, -50), (262, 30), (318, 72), (370, 98), (408, 120),
        (424, 150), (400, 182), (360, 186), (318, 182), (282, 176),
        (244, 160), (205, 126), (160, 76), (100, 0), (20, -110), (-10, -160),
    ].map { CGPoint(x: $0.0, y: $0.1) })

    func thumb() -> CGPath {
        let k = press
        return Self.smooth([
            (226, 128), (270, 150), (318, 170), (354, 190 + 4 * k), (378, 204 + 6 * k),
            (382, 220 + 6 * k), (364, 226 + 6 * k),
            (334, 216 + 4 * k), (292, 202), (256, 186), (222, 160),
        ].map { CGPoint(x: $0.0, y: $0.1) })
    }

    // MARK: Painting

    func draw(_ ctx: CGContext) {
        let k = press
        ctx.saveGState()
        // The hand's place in the design space; pressing sinks it a little.
        ctx.translateBy(x: -40, y: 70 + 6 * k)

        // Fingers behind first: little, ring, middle (further away: up and
        // right, smaller, darker).
        for (i, f) in [(6.0, -26.0, 0.78, 0.7), (6, -17, 0.88, 0.55), (4, -8, 0.96, 0.35)].enumerated() {
            let path = finger(dx: f.0, dy: f.1, scale: f.2, wrap: k + f.3 * 0.4)
            gradient(ctx, path, [skin.mix(shadow, 0.35 - Double(i) * 0.08), shadow.mix(deep, 0.3)],
                     from: CGPoint(x: 460, y: 180), to: CGPoint(x: 400, y: 240))
            stroke(ctx, path, deep.cg(0.6), 1.3)
        }

        // The thumb, before the hand so its base tucks under the heel of the palm.
        let thumb = thumb()
        withShadow(ctx, dx: 2, dy: 5, blur: 9, alpha: 0.3) { ctx.addPath(thumb); ctx.setFillColor(skin.cg()); ctx.fillPath() }
        gradient(ctx, thumb, [light, skin, shadow.mix(deep, 0.3)], from: CGPoint(x: 300, y: 180), to: CGPoint(x: 292, y: 222))
        nailShape(ctx, [(362, 192 + 5 * k), (378, 200 + 6 * k), (380, 214 + 6 * k), (368, 212 + 6 * k)])
        stroke(ctx, thumb, deep.cg(0.5), 1.3)

        // The hand.
        let body = Self.body
        withShadow(ctx, dx: 3, dy: 8, blur: 16, alpha: 0.35) { ctx.addPath(body); ctx.setFillColor(skin.cg()); ctx.fillPath() }
        gradient(ctx, body, [light, skin, shadow.mix(deep, 0.2)], from: CGPoint(x: 300, y: 60), to: CGPoint(x: 250, y: 175))

        // The index finger in front: both outlines first and the fills over
        // them, so the finger grows out of the knuckles without a seam.
        let index = finger(dx: 0, dy: 0, scale: 1, wrap: k)
        for p in [body, index] { stroke(ctx, p, deep.cg(0.5), 2.6) }
        gradient(ctx, body, [light, skin, shadow.mix(deep, 0.2)], from: CGPoint(x: 300, y: 60), to: CGPoint(x: 250, y: 175))
        withShadow(ctx, dx: -2, dy: 3, blur: 6, alpha: 0.3) { ctx.addPath(index); ctx.setFillColor(skin.cg()); ctx.fillPath() }
        gradient(ctx, index, [light, skin, shadow], from: CGPoint(x: 452, y: 170), to: CGPoint(x: 404, y: 210))
        // A warmer fingertip.
        radial(ctx, clip: index, at: CGPoint(x: 428, y: 282 + 14 * k), radius: 34, warm.cg(0.45))
        nailShape(ctx, [(452, 256 + 12 * k), (458, 266 + 13 * k), (448, 284 + 14 * k), (438, 288 + 14 * k), (442, 272 + 13 * k)])
        for (a, b) in [((452.0, 180 + 4 * k), (461.0, 190 + 4 * k)), ((455.0, 250 + 12 * k), (462.0, 258 + 12 * k))] {
            ctx.move(to: CGPoint(x: a.0, y: a.1)); ctx.addLine(to: CGPoint(x: b.0, y: b.1))
            ctx.setStrokeColor(deep.cg(0.35)); ctx.setLineWidth(1.2); ctx.strokePath()
        }

        // Light on the knuckle and the back of the wrist, a tendon hint.
        radial(ctx, clip: body, at: CGPoint(x: 398, y: 124), radius: 26, light.cg(0.75))
        radial(ctx, clip: body, at: CGPoint(x: 300, y: 64), radius: 50, light.cg(0.75))
        ctx.saveGState(); ctx.addPath(body); ctx.clip()
        ctx.move(to: CGPoint(x: 282, y: 66)); ctx.addQuadCurve(to: CGPoint(x: 392, y: 122), control: CGPoint(x: 340, y: 86))
        ctx.setStrokeColor(shadow.cg(0.18)); ctx.setLineWidth(5); ctx.strokePath()
        ctx.restoreGState()
        ctx.restoreGState()
    }

    /// Fades the forearm out along its length, from just past the wrist, so
    /// the hand ends softly inside the pet's window rather than at its edge.
    func fadeForearm(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.setBlendMode(.destinationOut)
        let fade = CGGradient(colorsSpace: Self.space,
                              colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray,
                              locations: [0, 1])!
        ctx.drawLinearGradient(fade, start: CGPoint(x: 205, y: 140), end: CGPoint(x: 245, y: 176),
                               options: [.drawsBeforeStartLocation])
        ctx.restoreGState()
    }

    func nailShape(_ ctx: CGContext, _ pts: [(Double, Double)]) {
        let path = Self.smooth(pts.map { CGPoint(x: $0.0, y: $0.1) })
        ctx.addPath(path); ctx.setFillColor(nail.cg()); ctx.fillPath()
        ctx.addPath(path); ctx.setStrokeColor(shadow.cg(0.55)); ctx.setLineWidth(1); ctx.strokePath()
    }

    func gradient(_ ctx: CGContext, _ path: CGPath, _ colours: [RGB], from: CGPoint, to: CGPoint) {
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        let locations: [CGFloat] = colours.count == 3 ? [0, 0.45, 1] : [0, 1]
        let g = CGGradient(colorsSpace: Self.space, colors: colours.map { $0.cg() } as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    func radial(_ ctx: CGContext, clip: CGPath, at p: CGPoint, radius: Double, _ colour: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip); ctx.clip()
        let g = CGGradient(colorsSpace: Self.space, colors: [colour, colour.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    func stroke(_ ctx: CGContext, _ path: CGPath, _ colour: CGColor, _ width: Double) {
        ctx.addPath(path); ctx.setStrokeColor(colour); ctx.setLineWidth(width); ctx.strokePath()
    }

    func withShadow(_ ctx: CGContext, dx: Double, dy: Double, blur: Double, alpha: Double, _ body: () -> Void) {
        ctx.saveGState()
        // The context is flipped (y down), so a shadow "down" is negative.
        ctx.setShadow(offset: CGSize(width: dx * Double(size) / 512, height: -dy * Double(size) / 512),
                      blur: blur * Double(size) / 512, color: CGColor(gray: 0, alpha: alpha))
        body()
        ctx.restoreGState()
    }

    /// A smooth closed curve through `p` (Catmull-Rom as Béziers).
    static func smooth(_ p: [CGPoint]) -> CGPath {
        let path = CGMutablePath(), n = p.count
        path.move(to: p[0])
        for i in 0..<n {
            let p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n]
            path.addCurve(to: p2, control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        path.closeSubpath()
        return path
    }
}
