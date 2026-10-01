import CoreGraphics
import Foundation

/// Paints the petting hand from a `HandProfile`: the back of a hand in a
/// relaxed petting pose, fingers pointing down and gently curved as if
/// stroking fur, the wrist fading out at the top. Semi-realistic
/// illustration rather than a photo: a bezier silhouette, then per-pixel
/// shading of a height field built from the hand's anatomy (each finger a
/// tapered cylinder bending away at its joints, a softly domed back of the
/// hand, knuckles, tendons, veins, nails, creases), lit from the top left
/// with toned shadows, soft cast shadows between the fingers and a warm
/// glow where light passes through the skin's edges.
/// CoreGraphics and arithmetic only; deterministic.
public enum HandPainter {
    /// Which painter drew a saved hand. Bump it whenever the painting
    /// changes, so hands saved with a profile are painted again (see
    /// `HandStore`). 1 was the first painter (nothing stored); 2 calibrated
    /// the proportions to Vision's joints, reworked the thumb and nails and
    /// added the petting curl.
    public static let version = 2

    /// The curl a still picture of the hand (the library's tile) is painted at.
    public static let tileCurl = 0.3
    /// How many curl stages `stages` paints by default.
    public static let stageCount = 6

    /// A transparent picture `height` pixels tall (as wide as the hand
    /// needs), fingertips on the bottom edge. `curl` runs from 0, relaxed
    /// and open, to 1, pressing into fur: the fingers flex more at their
    /// middle and end joints and the tips foreshorten. Every curl of one
    /// profile is painted at the same scale and width, the lowest
    /// fingertip on the bottom edge, so the pictures can be swapped as the
    /// hand presses without it jumping.
    public static func render(_ profile: HandProfile, height: Int = 512, curl: Double = tileCurl) -> CGImage {
        let shape = proportions(profile.clamped())
        let frame = Frame(shape, height: max(48, height))
        return Canvas(Anatomy(shape, curl: curl), frame: frame).paint()
    }

    /// `count` pictures of the hand curling from 0 to 1, as `render` paints
    /// them, all the same size. Painted in parallel; call off the main thread.
    public static func stages(_ profile: HandProfile, height: Int, count: Int = stageCount) -> [CGImage] {
        let shape = proportions(profile.clamped())
        let frame = Frame(shape, height: max(48, height))
        let n = max(2, count)
        var images = [CGImage?](repeating: nil, count: n)
        images.withUnsafeMutableBufferPointer { out in
            DispatchQueue.concurrentPerform(iterations: n) { k in
                out[k] = Canvas(Anatomy(shape, curl: Double(k) / Double(n - 1)), frame: frame).paint()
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

    // MARK: Proportions

    /// The hand the painter draws for `HandProfile.standard`, in the
    /// painter's own palm lengths (wrist to the middle knuckle): natural
    /// adult proportions. Vision's joints sit differently from anatomy (its
    /// wrist is often high, especially when the photo crops the forearm,
    /// which makes every finger look long), so measurements are never
    /// drawn as they are; `proportions` carries each person's differences
    /// from the standard over to this hand instead.
    static let natural = HandProfile(
        side: nil, skin: HandProfile.standard.skin, palmLength: 0, palmWidth: 0.88,
        index: .init(knuckle: 0.965, phalanges: [0.405, 0.245, 0.205], width: 0.215),
        middle: .init(knuckle: 1.00, phalanges: [0.445, 0.275, 0.21], width: 0.222),
        ring: .init(knuckle: 0.955, phalanges: [0.42, 0.265, 0.205], width: 0.207),
        little: .init(knuckle: 0.875, phalanges: [0.32, 0.20, 0.185], width: 0.182),
        thumb: .init(along: 0.20, out: 0.25, angle: 44, phalanges: [0.46, 0.33, 0.30], width: 0.26))

    /// What the painter draws for a measured (clamped) profile, in its own
    /// units: `natural`, with each measurement's difference from the
    /// standard hand carried over, damped and limited. Anything measured
    /// from the wrist (every length, and widths in palm lengths) shares
    /// the wrist's error, so the hand's overall size against its palm moves
    /// only a little; ratios that don't depend on the wrist (one finger
    /// against the others, the hand's breadth against its fingers) keep
    /// more of the person's own.
    static func proportions(_ m: HandProfile) -> HandProfile {
        let std = HandProfile.standard, nat = natural
        func ratio(_ a: Double, _ b: Double) -> Double { a.isFinite && a > 0 && b > 0 ? a / b : 1 }
        func damp(_ r: Double, _ power: Double, _ limit: Double) -> Double {
            min(1 + limit, max(1 - limit, pow(r, power)))
        }
        func bias(_ d: Double, _ limit: Double) -> Double { d.isFinite ? min(limit, max(-limit, d)) : 0 }

        let lengths = (0..<4).map { ratio(m.fingers[$0].length, std.fingers[$0].length) }
        let g = lengths.reduce(0, +) / 4
        let scale = damp(g, 0.3, 0.07)
        let wide = ratio(m.palmWidth, std.palmWidth)
        let breadth = damp(wide / g, 0.6, 0.1)
        let across = scale * breadth

        func finger(_ k: Int) -> HandProfile.Finger {
            let f = m.fingers[k], s = std.fingers[k], n = nat.fingers[k]
            let length = n.length * scale * damp(lengths[k] / g, 0.7, 0.1)
            // The split between its bones: the natural one, moved part way
            // by how the measured split differs from the standard's.
            let split = (0..<3).map { i in
                n.phalanges[i] / n.length
                    * damp(ratio(f.phalanges[i] / max(1e-6, f.length), s.phalanges[i] / s.length), 0.5, 0.12)
            }
            let total = split.reduce(0, +)
            return HandProfile.Finger(
                knuckle: k == 1 ? 1 : min(1, n.knuckle + bias(0.5 * (f.knuckle - s.knuckle), 0.04)),
                phalanges: split.map { $0 / total * length },
                width: n.width * across * damp(ratio(f.width, s.width) / wide, 0.4, 0.1))
        }
        // The thumb's place comes from the palm (see `Anatomy`); where
        // Vision put its base only nudges it, since Vision tends to put it
        // on the palm's edge, wherever the thumb really starts.
        let t = m.thumb, st = std.thumb, nt = nat.thumb
        let thumbLength = scale * damp(ratio(t.phalanges.reduce(0, +), st.phalanges.reduce(0, +)) / g, 0.5, 0.1)
        let thumb = HandProfile.Thumb(
            along: nt.along + bias(0.3 * (t.along - st.along), 0.04),
            out: nt.out * across + bias(0.25 * (t.out / m.palmWidth - st.out / std.palmWidth) * nat.palmWidth, 0.03),
            angle: nt.angle + bias(0.35 * (t.angle - st.angle), 6),
            phalanges: nt.phalanges.map { $0 * thumbLength },
            width: nt.width * scale * damp(ratio(t.width, st.width) / wide, 0.4, 0.1))

        var out = HandProfile(side: m.side, skin: m.skin, palmLength: m.palmLength,
                              palmWidth: nat.palmWidth * across,
                              index: finger(0), middle: finger(1), ring: finger(2), little: finger(3), thumb: thumb)
        out.shadow = m.shadow
        out.highlight = m.highlight
        return out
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

// MARK: - Anatomy

/// The hand's shape in palm lengths, y running down from the wrist (0) to
/// the middle knuckle (1), x across (the thumb on +x for a right hand), z
/// up out of the picture. Built from a profile already in the painter's
/// units (`HandPainter.proportions`).
struct Anatomy {
    let profile: HandProfile
    /// 0 relaxed, 1 pressing into fur.
    let curl: Double
    /// +1 for a right hand, -1 for a left: x is flipped on the way in, so
    /// the light still comes from the top left.
    let mirror: Double
    /// Index, middle, ring, little, then the thumb.
    var tubes: [Tube] = []
    var palm: [CGPoint] = []
    /// The palm's solid body for its relief: like `palm` but running on
    /// under the fingers instead of dipping into the webs, so its rounded
    /// edge is hidden beneath them.
    var body: [CGPoint] = []
    /// Where the forearm is cut: well above any picture's top edge, which
    /// is where it fades out.
    let top = -1.2
    /// The top edge of the picture of a straight, uncurled hand; `Frame`
    /// scales every curl to fit it.
    static let frameTop = -0.36
    /// The back of the hand's height over the table, in palm lengths.
    let palmHeight = 0.10
    var tendons: [[CGPoint]] = []
    var veins: [[CGPoint]] = []

    init(_ profile: HandProfile, curl: Double) {
        self.profile = profile
        let c = min(1, max(0, curl.isFinite ? curl : 0))
        self.curl = c
        mirror = profile.side == .left ? -1 : 1
        let m = mirror
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * m, y: y) }
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * c }

        let fingers = profile.fingers
        let w = fingers.map(\.width)
        // Knuckles side by side, spaced so the palm comes out its width.
        let unit = (w[1] + w[0]) / 2 + (w[1] + w[2]) / 2 + (w[2] + w[3]) / 2
        let spacing = min(1.2, max(0.92, (profile.palmWidth - (w[0] + w[3]) / 2 - 0.03) / unit))
        let xs = [spacing * (w[1] + w[0]) / 2, 0, -spacing * (w[1] + w[2]) / 2,
                  -spacing * ((w[1] + w[2]) / 2 + (w[2] + w[3]) / 2)]
        // A soft fan that closes a little as the hand cups: the outer
        // fingers turn in along their length, the little finger most.
        let spread = [mix(4.0, 2.5), mix(0.8, 0.5), mix(-2.6, -1.6), mix(-7.0, -4.5)]
        let bend = [mix(-2.0, -3.5), mix(-0.6, -1.0), mix(1.4, 2.6), mix(3.4, 5.5)]
        // Flexion, degrees, at the knuckle (MCP), middle (PIP) and end
        // (DIP) joints: relaxed even when open, the little finger curled
        // most; pressing flexes the middle and end joints most.
        let curlier = [0.9, 1.0, 1.08, 1.22]
        for i in 0..<4 {
            let k = curlier[i]
            let flex = [mix(8, 16) * k, mix(15, 40) * k, mix(9, 26) * k]
            tubes.append(Tube(finger: fingers[i], base: point(xs[i], fingers[i].knuckle), angle: spread[i],
                              bend: bend[i], flex: flex, mirror: m))
        }
        // The thumb comes out from under the palm's edge on its side,
        // leaning out and down and turned so it is seen from its side.
        let t = profile.thumb
        tubes.append(Tube(thumb: t, base: point(t.out, t.along), curl: c, mirror: m))

        palm = Self.palmOutline(tubes: tubes, profile: profile, mirror: m, top: top, webs: true)
        body = Self.palmOutline(tubes: tubes, profile: profile, mirror: m, top: top, webs: false)

        // Extensor tendons: from each knuckle towards the middle of the wrist.
        for i in 0..<4 {
            let k = tubes[i].joints[0]
            tendons.append([CGPoint(x: k.x, y: k.y - 0.04),
                            CGPoint(x: k.x * 0.55 + 0.02 * m, y: 0.5),
                            CGPoint(x: k.x * 0.2, y: 0.02)])
        }
        // Two faint veins meandering up the back of the hand.
        veins = [
            Self.curve(point(0.10, 0.80), point(0.20, 0.50), point(0.16, 0.05)),
            Self.curve(point(-0.30, 0.78), point(-0.14, 0.45), point(-0.08, 0.02)),
        ]
    }

    /// A quadratic bezier as a polyline.
    static func curve(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, steps: Int = 16) -> [CGPoint] {
        (0...steps).map { i in
            let t = Double(i) / Double(steps), u = 1 - t
            return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x,
                           y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
        }
    }

    /// The lowest point of the hand (largest y): a fingertip.
    var bottom: Double {
        tubes.map { $0.outline(step: 0.02).map(\.y).max() ?? 0 }.max() ?? 1
    }

    /// The back of the hand and the wrist, as a closed loop of points to be
    /// smoothed: up the little-finger side, along the webs between the
    /// fingers (hidden under them except for the dips between), the web of
    /// the thumb, down round the ball of the thumb and up the wrist.
    static func palmOutline(tubes: [Tube], profile: HandProfile, mirror m: Double, top: Double,
                            webs: Bool) -> [CGPoint] {
        let index = tubes[0], little = tubes[3], thumb = tubes[4]
        let wristHalf = 0.37 * profile.palmWidth
        var points: [CGPoint] = []
        points.append(CGPoint(x: -wristHalf * 0.96 * m, y: top))
        points.append(CGPoint(x: -wristHalf * m, y: -0.02))
        // The little-finger side bows out a touch below the wrist.
        let outer = little.edge(at: 0.02 * little.length, side: -m)
        points.append(CGPoint(x: (-wristHalf * 0.35 + outer.x * m * 0.65 - 0.03) * m, y: 0.40))
        points.append(CGPoint(x: outer.x - 0.012 * m, y: outer.y - 0.16))
        points.append(outer)
        // Along the finger bases, little to index, dipping into the webs.
        let order = [3, 2, 1, 0]
        for (k, i) in order.enumerated() {
            let tube = tubes[i]
            points.append(tube.centre(at: (webs ? 0.12 : 0.5) * tube.phalanges[0]))
            if webs, k + 1 < order.count {
                // A soft U from one finger's side to the next.
                let next = tubes[order[k + 1]]
                let a = tube.edge(at: 0.42 * tube.phalanges[0], side: m * 0.9)
                let b = next.edge(at: 0.42 * next.phalanges[0], side: -m * 0.9)
                let a2 = tube.edge(at: 0.30 * tube.phalanges[0], side: m)
                let b2 = next.edge(at: 0.30 * next.phalanges[0], side: -m)
                points.append(a)
                points.append(CGPoint(x: (a2.x + b2.x) / 2, y: (a2.y + b2.y) / 2 + 0.02))
                points.append(b)
            }
        }
        let indexEdge = index.edge(at: 0.10 * index.phalanges[0], side: m)
        points.append(indexEdge)
        // The web of the thumb: the skin from the index knuckle out to the
        // thumb's first joint, a little full (the muscle under it).
        let webEnd = thumb.edge(at: thumb.phalanges[0] + 0.05 * thumb.phalanges[1], side: -m)
        let mid = CGPoint(x: (indexEdge.x + webEnd.x) / 2, y: (indexEdge.y + webEnd.y) / 2)
        points.append(CGPoint(x: mid.x - 0.015 * m, y: mid.y + 0.005))
        points.append(webEnd)
        // Over the thumb's base, the palm's edge running back up to the
        // wrist: the thumb comes out from under it.
        points.append(thumb.edge(at: 0.62 * thumb.phalanges[0], side: m * 0.35))
        points.append(thumb.edge(at: 0.30 * thumb.phalanges[0], side: m * 0.85))
        points.append(CGPoint(x: wristHalf * 1.02 * m, y: 0.10))
        points.append(CGPoint(x: wristHalf * m, y: -0.04))
        points.append(CGPoint(x: wristHalf * 0.96 * m, y: top))
        return points
    }
}

/// A finger or the thumb as drawn: a tapered tube round a bent centre
/// line, with a rounded tip. Bones that bend away from the viewer are
/// foreshortened, and `pitch` keeps how steeply, for the shading.
struct Tube {
    /// Base, first joint, second joint, and the tip cap's centre, as drawn.
    var joints: [CGPoint]
    /// Arc length (as drawn) at each of `joints`.
    var arc: [Double]
    /// The bones' lengths as drawn.
    var phalanges: [Double]
    /// How steeply each bone leans away from the viewer, 0...1 (the sine).
    var pitch: [Double]
    /// Radius knots along the arc length.
    var knots: [(s: Double, r: Double)]
    /// How far the rounded tip reaches past its centre.
    var cap: Double
    var isThumb: Bool
    var mirror: Double
    /// Where the nail starts (its cuticle), its half-width as a share of the
    /// radius, and how far it is turned off the middle (the thumb's is seen
    /// from the side).
    var nailStart: Double
    var nailWidth: Double
    var nailShift: Double

    /// Base to the very tip.
    var length: Double { arc[arc.count - 1] + cap }
    /// Arc lengths of the two knuckles along it (PIP, DIP; MP, IP).
    var creases: [Double] { [arc[1], arc[2]] }

    /// `flex` is each joint's bend away from the viewer in degrees: the
    /// knuckle's (which tilts the whole finger), the middle joint's and the
    /// end joint's.
    init(finger f: HandProfile.Finger, base: CGPoint, angle: Double, bend: Double, flex: [Double], mirror m: Double) {
        let w = f.width
        cap = 0.44 * w
        isThumb = false
        mirror = m
        (joints, arc, phalanges, pitch) = Self.chain(
            base: base, lengths: [f.phalanges[0], f.phalanges[1], f.phalanges[2] - cap],
            angles: [angle, angle + bend, angle + 2 * bend], flex: flex, mirror: m)
        phalanges[2] += cap
        let p = phalanges, s1 = p[0], s2 = p[0] + p[1], end = arc[3]
        // The bone between the joints slims; the end of a finger bending
        // away shows its rounded pad, so the tip stays full.
        let tipRadius = (0.425 + 0.03 * pitch[2]) * w
        knots = [(-0.1, 0.54 * w), (0, 0.52 * w), (0.5 * s1, 0.47 * w), (s1, 0.495 * w),
                 (s1 + 0.5 * p[1], 0.445 * w), (s2, 0.455 * w), (s2 + 0.45 * (end - s2), 0.45 * w),
                 (end, tipRadius)]
        nailStart = s2 + 0.30 * (end + cap - s2)
        nailWidth = 0.66
        nailShift = 0
    }

    init(thumb t: HandProfile.Thumb, base: CGPoint, curl: Double, mirror m: Double) {
        let w = t.width
        cap = 0.42 * w
        isThumb = true
        mirror = m
        // Its long bone runs down and out under the palm's edge; the two
        // bones past it curve back towards the fingers. The whole thumb
        // sits lower than the back of the hand and leans away, so it is
        // foreshortened: shorter than the fingers, though it is no shorter.
        (joints, arc, phalanges, pitch) = Self.chain(
            base: base, lengths: [t.phalanges[0], t.phalanges[1], t.phalanges[2] - cap],
            angles: [t.angle, t.angle - 18 - 4 * curl, t.angle - 30 - 8 * curl],
            flex: [12, 4 + 5 * curl, 10 + 14 * curl], mirror: m)
        phalanges[2] += cap
        let p = phalanges, s1 = p[0], s2 = p[0] + p[1], end = arc[3]
        // Much broader than a finger: the ball of the thumb, a knobbly MP
        // joint, the waist of the first bone, the IP joint and the pad.
        knots = [(-0.1, 0.64 * w), (0, 0.62 * w), (0.55 * s1, 0.56 * w), (s1, 0.55 * w),
                 (s1 + 0.5 * p[1], 0.48 * w), (s2, 0.50 * w), (s2 + 0.45 * (end - s2), 0.51 * w),
                 (end, 0.47 * w)]
        nailStart = s2 + 0.22 * (end + cap - s2)
        nailWidth = 0.40
        nailShift = 0.50
    }

    /// The bones as drawn: each `lengths` bone at its angle in the picture,
    /// shortened by how far it leans away (`flex`, accumulated joint by joint).
    static func chain(base: CGPoint, lengths: [Double], angles: [Double], flex: [Double], mirror m: Double)
        -> (joints: [CGPoint], arc: [Double], bones: [Double], pitch: [Double]) {
        var points = [base], arc = [0.0], bones: [Double] = [], pitch: [Double] = []
        var lean = 0.0
        for (k, (len, angle)) in zip(lengths, angles).enumerated() {
            lean += flex[k]
            let tilt = min(80, lean) * .pi / 180
            let drawn = len * cos(tilt)
            let a = angle * .pi / 180, last = points[points.count - 1]
            points.append(CGPoint(x: last.x + sin(a) * drawn * m, y: last.y + cos(a) * drawn))
            arc.append(arc[arc.count - 1] + drawn)
            bones.append(drawn)
            pitch.append(sin(tilt))
        }
        return (points, arc, bones, pitch)
    }

    /// The radius at arc length `s`, eased between the knots so joints
    /// swell and the bones between them slim.
    func radius(_ s: Double) -> Double {
        if s <= knots[0].s { return knots[0].r }
        for i in 1..<knots.count where s <= knots[i].s {
            let a = knots[i - 1], b = knots[i]
            let t = (s - a.s) / max(1e-9, b.s - a.s)
            return a.r + (b.r - a.r) * t * t * (3 - 2 * t)
        }
        return knots[knots.count - 1].r
    }

    /// How steeply the top of the tube falls away along its length at arc
    /// length `s` (rise over run, as drawn; negative going down), eased
    /// across the joints.
    func slope(_ s: Double) -> Double {
        func bone(_ i: Int) -> Double {
            let p = min(0.985, pitch[min(pitch.count - 1, max(0, i))])
            return -p / sqrt(1 - p * p)
        }
        guard s > 0 else { return bone(0) * smoothstep(-0.06, 0, s) }
        var i = 0
        while i < arc.count - 2 && s > arc[i + 1] { i += 1 }
        var v = bone(i)
        let ease = 0.035
        if i > 0 { v = mix1(bone(i - 1), v, smoothstep(arc[i] - ease, arc[i] + ease, s)) }
        if i < pitch.count - 1 { v = mix1(v, bone(i + 1), smoothstep(arc[i + 1] - ease, arc[i + 1] + ease, s)) }
        return v
    }

    /// The direction of the segment holding arc length `s`.
    func direction(at s: Double) -> CGPoint {
        var i = 0
        while i < arc.count - 2 && s > arc[i + 1] { i += 1 }
        let a = joints[i], b = joints[i + 1]
        let len = hypot(b.x - a.x, b.y - a.y)
        return CGPoint(x: (b.x - a.x) / len, y: (b.y - a.y) / len)
    }

    /// The point on the centre line at arc length `s` (extended straight
    /// past either end).
    func centre(at s: Double) -> CGPoint {
        var i = 0
        while i < arc.count - 2 && s > arc[i + 1] { i += 1 }
        let d = direction(at: s), t = s - arc[i]
        return CGPoint(x: joints[i].x + d.x * t, y: joints[i].y + d.y * t)
    }

    /// The side of the tube at arc length `s`: `side` +1 is to the right of
    /// its direction as drawn (towards +x when it points down), -1 the left.
    func edge(at s: Double, side: Double) -> CGPoint {
        let c = centre(at: s), d = direction(at: s), r = radius(s)
        return CGPoint(x: c.x + d.y * r * side, y: c.y - d.x * r * side)
    }

    /// The outline as points to be smoothed: down one side, round the tip,
    /// back up the other. The base is left square; the palm covers it.
    func outline(step: Double) -> [CGPoint] {
        let end = arc[arc.count - 1]
        var left: [CGPoint] = [], right: [CGPoint] = []
        var s = -0.04
        while s < end {
            left.append(edge(at: s, side: -1))
            right.append(edge(at: s, side: 1))
            s += step
        }
        let c = joints[joints.count - 1], d = direction(at: end), r = radius(end)
        var tip: [CGPoint] = []
        for k in 0...10 {
            let phi = -Double.pi / 2 + Double.pi * Double(k) / 10
            let across = sin(phi) * r, ahead = cos(phi) * cap
            tip.append(CGPoint(x: c.x + d.x * ahead + d.y * across, y: c.y + d.y * ahead - d.x * across))
        }
        // Round the base off too: the ball of the thumb shows.
        let b = joints[0], d0 = direction(at: 0), r0 = radius(-0.04)
        var base: [CGPoint] = []
        for k in 1..<8 {
            let phi = Double.pi / 2 + Double.pi * Double(k) / 8
            let across = sin(phi) * r0, ahead = cos(phi) * r0 * 0.8 - 0.04
            base.append(CGPoint(x: b.x + d0.x * ahead + d0.y * across, y: b.y + d0.y * ahead - d0.x * across))
        }
        return left + tip + right.reversed() + base
    }

    struct Hit {
        /// Arc length of the nearest centre point (past the end in the cap).
        var s: Double
        /// Signed distance across, as a share of the radius (+ to the right).
        var q: Double
        /// 0 on the centre line, 1 on the outline.
        var e: Double
        var radius: Double
    }

    /// Where `p` is relative to the tube.
    func locate(_ p: CGPoint) -> Hit {
        var best = Double.infinity
        var hit = Hit(s: 0, q: 0, e: 2, radius: 1)
        let last = joints.count - 2
        for i in 0...last {
            let a = joints[i], b = joints[i + 1]
            let len = arc[i + 1] - arc[i]
            let dx = (b.x - a.x) / len, dy = (b.y - a.y) / len
            var t = (p.x - a.x) * dx + (p.y - a.y) * dy
            if i > 0 { t = max(0, t) }
            if i < last { t = min(len, t) }
            let cx = a.x + dx * t, cy = a.y + dy * t
            let across = (p.x - cx) * dy - (p.y - cy) * dx
            let dist = hypot(p.x - cx, p.y - cy)
            guard dist < best else { continue }
            best = dist
            let s = arc[i] + t
            let r = radius(min(s, arc[last + 1]))
            let q = (across >= 0 ? 1 : -1) * dist / r
            let past = max(0, s - arc[last + 1])
            var e = past > 0 ? hypot(q, past / cap) : abs(q)
            if s < 0, isThumb { e = hypot(q, -s / (0.8 * r + 0.04)) }
            hit = Hit(s: s, q: q, e: e, radius: r)
        }
        return hit
    }
}

/// Where a hand's pictures are painted: pixels per palm length and the
/// picture's size, the same for every curl of one hand (from the uncurled
/// hand, which reaches furthest), and the left edge.
struct Frame {
    let width: Int
    let height: Int
    let scale: Double
    let left: Double
    static let pad = 2.0

    init(_ profile: HandProfile, height: Int) {
        var minX = Double.infinity, maxX = -Double.infinity
        var reach = 0.0
        for curl in [0.0, 1.0] {
            let a = Anatomy(profile, curl: curl)
            for p in a.palm + a.tubes.flatMap({ $0.outline(step: 0.02) }) where p.y > Anatomy.frameTop {
                minX = min(minX, p.x)
                maxX = max(maxX, p.x)
            }
            reach = max(reach, a.bottom)
        }
        scale = (Double(height) - Self.pad) / (reach - Anatomy.frameTop)
        self.height = height
        width = Int(((maxX - minX) * scale + 2 * Self.pad).rounded(.up))
        // Centred in the rounded-up width, so a left hand is exactly a
        // right hand's mirror image.
        left = minX - (Double(width) / scale - (maxX - minX)) / 2
    }
}

// MARK: - Painting

/// The pixels: the anatomy scaled into a bitmap, the silhouette filled with
/// CoreGraphics, then shaded pixel by pixel.
struct Canvas {
    let anatomy: Anatomy
    let width: Int
    let height: Int
    /// Pixels per palm length.
    let scale: Double
    /// The top left corner, palm lengths: the lowest fingertip sits on the
    /// bottom edge.
    let origin: CGPoint

    init(_ anatomy: Anatomy, frame: Frame) {
        self.anatomy = anatomy
        width = frame.width
        height = frame.height
        scale = frame.scale
        origin = CGPoint(x: frame.left, y: anatomy.bottom + (Frame.pad - Double(frame.height)) / scale)
    }

    /// Pixel centre → palm lengths.
    func unit(_ x: Int, _ y: Int) -> CGPoint {
        CGPoint(x: origin.x + (Double(x) + 0.5) / scale, y: origin.y + (Double(y) + 0.5) / scale)
    }

    func paint() -> CGImage {
        let n = width * height
        let a = anatomy, profile = a.profile
        let alpha = fill([a.palm] + a.tubes.map { $0.outline(step: 0.015) })
        let palmMask = blur(fill([a.body]), sigma: 0.07 * scale)
        let tubes = a.tubes

        // Height field (pixels) and what each pixel belongs to.
        var relief = [Float](repeating: 0, count: n)
        var owner = [Int8](repeating: -1, count: n)
        var hits = [Tube.Hit](repeating: Tube.Hit(s: 0, q: 0, e: 2, radius: 1), count: n)
        // How the surface tilts away where a bone bends from the viewer, on
        // top of the relief's own slopes.
        var tiltX = [Float](repeating: 0, count: n)
        var tiltY = [Float](repeating: 0, count: n)
        var crease = [Float](repeating: 0, count: n)
        var nail = [Float](repeating: 0, count: n)
        var flush = [Float](repeating: 0, count: n)
        var vein = [Float](repeating: 0, count: n)
        let px = 1 / scale   // one pixel in palm lengths
        let blend = 0.03

        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                // Only near the hand; normals need a pixel or two outside.
                guard alpha[i] > 0 || nearHand(alpha, x, y) else { continue }
                let p = unit(x, y)

                // The back of the hand: a plateau with rounded edges from the
                // blurred palm shape, softly domed.
                let b = Double(palmMask[i])
                let t = min(1, max(0, (b - 0.5) / 0.45))
                var palm = a.palmHeight * sqrt(max(0, 1 - (1 - t) * (1 - t)))
                let dx: Double = p.x / 0.6, dy: Double = (p.y - 0.55) / 0.75
                let dome: Double = exp(-(dx * dx + dy * dy))
                palm += 0.04 * dome * t
                // The skin between the knuckles slopes down into the webs.
                palm *= 1 - 0.35 * smoothstep(0.62, 1.08, p.y)
                var h = palm
                var best = palm, who = -1
                var bestHit = Tube.Hit(s: 0, q: 0, e: 2, radius: 1)

                for (k, tube) in tubes.enumerated() {
                    let hit = tube.locate(p)
                    guard hit.e < 1.05 else { continue }
                    let e = min(1, hit.e)
                    // Fingers flow on from the knuckles, the highest point, and
                    // settle down along the first bone. The thumb is turned
                    // and sits lower than the back of the hand, coming out
                    // from under its edge.
                    let th: Double
                    if tube.isThumb {
                        let rise = 0.42 + 0.48 * smoothstep(0.2 * tube.phalanges[0], tube.phalanges[0] + 0.6 * tube.phalanges[1], hit.s)
                        th = sqrt(1 - e * e) * 0.85 * hit.radius * rise
                    } else {
                        let lift = (0.022 + 0.008 * a.curl) * (1 - smoothstep(0, 0.85 * tube.phalanges[0], hit.s))
                        // Behind the knuckle it carries on as the bone under
                        // the back of the hand, fading out towards the wrist.
                        let fade = 0.25 + 0.75 * smoothstep(-0.55, 0.0, hit.s) - 0.25 * (1 - smoothstep(-0.8, -0.5, hit.s))
                        th = sqrt(1 - e * e) * (0.85 * hit.radius + lift) * fade
                    }
                    guard th > 0 else { continue }
                    h = smax(h, th, blend)
                    if th > best {
                        best = th
                        who = k
                        bestHit = hit
                    }
                }

                // Knuckles: rounded bumps where the fingers meet the hand,
                // warmer skin over them; they stand out more as the hand cups.
                for k in 0..<4 {
                    let tube = tubes[k]
                    let c = tube.centre(at: 0.02), d = tube.direction(at: 0)
                    let ox = p.x - c.x, oy = p.y - c.y
                    let along = ox * d.x + oy * d.y, across = ox * d.y - oy * d.x
                    let r = tube.radius(0)
                    let g = exp(-(along * along) / (2 * 0.075 * 0.075) - (across * across) / (2 * 0.75 * r * 0.75 * r))
                    h += ((k == 3 ? 0.012 : 0.016) + 0.006 * a.curl) * g
                    flush[i] += Float(0.45 * g)
                }

                // Tendons fanning from the knuckles, and veins: faint ridges.
                if who < 0 || bestHit.s < 0.1 {
                    for tendon in a.tendons {
                        let (dist, t) = polylineDistance(p, tendon)
                        let strength = smoothstep(0.05, 0.25, t) * (1 - smoothstep(0.55, 1, t))
                        let ridge: Double = exp(-dist * dist / (2 * 0.028 * 0.028))
                        h += 0.006 * strength * ridge
                    }
                    for line in a.veins {
                        let (dist, t) = polylineDistance(p, line)
                        let g = exp(-dist * dist / (2 * 0.024 * 0.024)) * smoothstep(0, 0.3, t) * (1 - smoothstep(0.7, 1, t))
                        h += 0.0022 * g
                        vein[i] += Float(g)
                    }
                }

                if who >= 0 {
                    let tube = tubes[who]
                    let hit = bestHit
                    // Bones bending away tilt the surface with them; less
                    // towards the sides, which face sideways anyway.
                    let d = tube.direction(at: hit.s)
                    let fall = max(-1.1, 0.32 * tube.slope(hit.s)) * sqrt(max(0, 1 - min(1, hit.e) * min(1, hit.e)))
                    // Cupped: the hand domes over the fur, so the outer
                    // fingers face a little outwards.
                    let cup = (0.10 + 0.22 * a.curl) * tube.joints[0].x / 0.4 * smoothstep(0, 0.2, hit.s)
                    tiltX[i] = Float(fall * d.x - (tube.isThumb ? 0 : cup))
                    tiltY[i] = Float(fall * d.y)
                    // The middle joint rides up as it bends: a rounded knuckle.
                    if !tube.isThumb {
                        let bump = exp(-pow((hit.s - tube.arc[1]) / 0.05, 2)) * sqrt(max(0, 1 - hit.q * hit.q))
                        h += (0.003 + 0.010 * tube.pitch[1]) * bump
                    } else {
                        // The thumb's first joint, a knob on its outer side.
                        let knob = exp(-pow((hit.s - tube.arc[1]) / 0.06, 2)) * smoothstep(-0.6, 0.6, hit.q * tube.mirror)
                        h += 0.008 * knob
                    }

                    // Creases across the two finger joints, concentric arcs
                    // bowing round the joint; stronger at the middle one.
                    var c = 0.0
                    for (j, s0) in tube.creases.enumerated() {
                        let lines: [(Double, Double)] = j == 0
                            ? [(-0.030, 0.55), (-0.012, 0.9), (0.006, 1.0), (0.024, 0.6)]
                            : [(-0.010, 0.6), (0.008, 0.75)]
                        // A bent joint stretches the skin over it: its
                        // creases draw closer together and smooth out.
                        let bent = tube.pitch[min(j + 1, tube.pitch.count - 1)]
                        let squeeze = 1 - 0.35 * bent, smooth = tube.isThumb ? 1 : 1 - 0.55 * bent
                        for (n, (offset, strength)) in lines.enumerated() {
                            let wobble = 0.004 * sin(Double(who * 7 + n * 3 + j) + hit.q * 2.3)
                            let line = s0 + offset * squeeze * (1 + 0.9 * hit.q * hit.q) + wobble
                            let width = max(0.0045, 0.55 * px)
                            let reach = 0.62 + 0.18 * sin(Double(who * 5 + n * 11 + j * 3))
                            c += strength * smooth * exp(-pow((hit.s - line) / width, 2))
                                * (1 - smoothstep(reach - 0.3, reach, abs(hit.q)))
                        }
                        // Warmer skin over the joint.
                        flush[i] += Float((j == 0 ? 0.35 : 0.25) * exp(-pow((hit.s - s0) / 0.05, 2)))
                    }
                    crease[i] = Float(min(1, c) * (tube.isThumb ? 0.7 : 1))
                    h -= 0.004 * min(1, c)

                    // Fingertips flush red.
                    let tipFrom = tube.length - 0.9 * tube.phalanges[2]
                    flush[i] += Float(0.65 * smoothstep(tipFrom, tube.length, hit.s))

                    // The nail: a U-shaped cuticle at the knuckle end, sides
                    // along the finger, the free edge just inside the tip.
                    let q = (hit.q * tube.mirror - tube.nailShift) / tube.nailWidth
                    let u = (hit.s - tube.nailStart) / max(0.01, tube.length - tube.nailStart)
                    let cuticle = 0.10 * q * q   // the U
                    let edgeSoft = 0.9 * px
                    let side = smoothstep(1, 1 - 1.8 * edgeSoft / (tube.nailWidth * hit.radius), abs(q))
                    let back = smoothstep(cuticle, cuticle + 2 * edgeSoft / (tube.length - tube.nailStart), u)
                    let tipEdge = smoothstep(0.96, 0.96 - edgeSoft / tube.cap, hit.e)
                    let m = side * back * tipEdge
                    nail[i] = Float(m)
                    // Raised and more curved across than the skin round it.
                    let dome: Double = sqrt(max(0, 1 - q * q))
                    h += (0.010 * dome + 0.004) * m
                    // The skin fold over the cuticle.
                    let fold: Double = exp(-pow((u - cuticle + 0.06) / 0.05, 2))
                    h += 0.004 * fold * (1 - smoothstep(0.6, 1.1, abs(q)))
                }

                relief[i] = Float(h * scale)
                owner[i] = Int8(who)
                hits[i] = bestHit
            }
        }

        // Where surfaces meet (between the fingers, the thumb's web) the
        // blurred height stands above the height: that's the occlusion.
        let wide = blur(relief, sigma: 0.045 * scale)
        let edge = blur(alpha, sigma: max(0.6, 0.0035 * scale))
        // How far inside the outline, softly: thin, light-catching edges.
        let inside = blur(alpha, sigma: max(1, 0.022 * scale))
        let cast = castShadows(relief, owner: owner, alpha: alpha)

        // Colours, linear.
        func lin(_ c: HandProfile.Colour) -> SIMD3<Double> {
            SIMD3(Lab.linear(c.red), Lab.linear(c.green), Lab.linear(c.blue))
        }
        let skin = lin(profile.skin), shadow = lin(profile.shadow), light = lin(profile.highlight)
        let lab = Lab(profile.skin)
        let chroma = hypot(lab.a, lab.b), hue = atan2(lab.b, lab.a) * 180 / .pi
        let flushTone = lin(Lab(l: lab.l - 7, chroma: chroma * 1.35 + 4, hue: hue - 14).colour) / skin
        let creaseTone = lin(Lab(l: lab.l - 22, chroma: chroma * 1.25, hue: hue - 8).colour) / skin
        let veinTone = lin(Lab(l: lab.l - 5, chroma: chroma * 0.6, hue: hue - 70).colour) / skin
        let nails = Self.nailTones(lab)
        let nailBed = lin(nails.bed) / skin, lunula = lin(nails.moon) / skin, nailTip = lin(nails.tip) / skin
        // Light through thin skin comes back warm and red.
        let glow = lin(Lab(l: min(70, lab.l * 0.85 + 6), chroma: chroma * 1.5 + 10, hue: max(28, hue - 16)).colour)

        let lightDir = normalize(SIMD3(-0.45, -0.55, 0.70))
        let half = normalize(lightDir + SIMD3(0, 0, 1))

        var out = [UInt8](repeating: 0, count: n * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                var cover = Double(alpha[i])
                guard cover > 0.002 else { continue }
                let p = unit(x, y)
                // The forearm fades out from the top edge.
                cover *= smootherstep(origin.y, origin.y + 0.60, p.y)
                guard cover > 0.002 else { continue }

                let hx = Double(sample(relief, x + 1, y) - sample(relief, x - 1, y)) / 2 + Double(tiltX[i])
                let hy = Double(sample(relief, x, y + 1) - sample(relief, x, y - 1)) / 2 + Double(tiltY[i])
                let normal = normalize(SIMD3(-hx, -hy, 1))
                let ndl = dot(normal, lightDir)
                var wrap = min(1, max(0, (ndl + 0.3) / 1.3))
                wrap = mix1(wrap, max(wrap, 0.72), Double(nail[i]) * 0.45)

                // Toned ramp: shadow, skin, highlight.
                var colour: SIMD3<Double>
                if wrap < 0.45 {
                    colour = mix(shadow * 0.72, shadow, smoothstep(0.0, 0.45, wrap))
                } else if wrap < 0.68 {
                    colour = mix(shadow, skin, smoothstep(0.45, 0.68, wrap))
                } else {
                    colour = mix(skin, light, smoothstep(0.68, 1.0, wrap) * 0.9)
                }

                // Albedo, as a tint on the lit skin.
                var tint = SIMD3<Double>(1, 1, 1)
                tint = mix(tint, flushTone, min(0.8, Double(flush[i])) * 0.55)
                tint = mix(tint, veinTone, min(1, Double(vein[i])) * 0.10)
                tint = mix(tint, creaseTone, Double(crease[i]) * 0.55)
                let grain = noise(p.x * 23, p.y * 23) * 0.5 + noise(p.x * 140, p.y * 140) * 0.5
                tint *= 1 + 0.035 * (grain - 0.5)
                var gloss = 0.07 * (0.7 + 0.6 * noise(p.x * 40 + 3, p.y * 40))
                var shine = 22.0

                let m = Double(nail[i])
                var streak = 0.0
                if m > 0, owner[i] >= 0 {
                    let tube = tubes[Int(owner[i])], hit = hits[i]
                    let u = (hit.s - tube.nailStart) / max(0.01, tube.length - tube.nailStart)
                    var bed = nailBed
                    bed = mix(bed, lunula, (1 - smoothstep(0.05, 0.28, u)) * 0.5)
                    bed = mix(bed, nailTip, smoothstep(0.84, 0.95, hit.e) * 0.75)
                    tint = mix(tint, bed, m)
                    gloss = mix1(gloss, 0.26, m)
                    shine = mix1(shine, 70, m)
                    // The cuticle's thin, darker rim.
                    let q = (hit.q * tube.mirror - tube.nailShift) / tube.nailWidth
                    let cuticle = 0.10 * q * q
                    let rim = exp(-pow((u - cuticle) / 0.06, 2)) * (1 - smoothstep(0.7, 1.05, abs(q)))
                    tint = mix(tint, creaseTone, rim * 0.35)
                    // A soft window reflection on the lit side of the nail.
                    let qi = hit.q / tube.nailWidth
                    streak = exp(-pow((qi + 0.35) / 0.22, 2)) * smoothstep(0.1, 0.35, u) * (1 - smoothstep(0.65, 0.9, u)) * m
                }
                colour *= tint
                // The reflection takes the light's warm white, not grey.
                colour += SIMD3(1.0, 0.95, 0.90) * (0.16 * streak) * (0.6 + 0.4 * light.x)

                // Occlusion where surfaces meet.
                let cavity = max(0, Double(wide[i] - relief[i])) / (0.02 * scale)
                colour = mix(colour, shadow * 0.55, min(0.6, cavity * 0.35))
                // Fingers shading their neighbours.
                colour = mix(colour, shadow * 0.62, 0.38 * Double(cast[i]))

                // A broad light from the top left across the whole hand.
                let across = (p.x - origin.x) / (Double(width) / scale), down = (p.y - origin.y) / (Double(height) / scale)
                colour *= 1.05 - 0.10 * (0.4 * across + 0.6 * down)

                // Light through the skin at thin edges, warmest in shadow.
                let thin = 1 - smoothstep(0.45, 0.92, Double(inside[i]))
                colour += glow * (thin * (0.05 + 0.10 * (1 - wrap)) * (1 - 0.6 * m))

                // Sheen.
                let spec = pow(max(0, dot(normal, half)), shine) * gloss
                colour += SIMD3(1.0, 0.96, 0.92) * spec

                // A thin, soft, darker edge so the hand reads on any background.
                let rim = 1 - smoothstep(0.55, 0.97, Double(edge[i]))
                colour = mix(colour, shadow * 0.5, rim * 0.55)

                let o = i * 4
                out[o] = UInt8(min(255, max(0, Lab.gamma(colour.x) * 255 * cover + 0.5)))
                out[o + 1] = UInt8(min(255, max(0, Lab.gamma(colour.y) * 255 * cover + 0.5)))
                out[o + 2] = UInt8(min(255, max(0, Lab.gamma(colour.z) * 255 * cover + 0.5)))
                out[o + 3] = UInt8(min(255, max(0, 255 * cover + 0.5)))
            }
        }
        return HandCutout.image(out, width: width, height: height)!
    }

    /// Nail colours for skin `lab`: blood under a clear plate, so the bed
    /// is the skin lighter and a touch pinker, never violet; the moon paler
    /// still and the free edge ivory. Every tone keeps the skin's own warm
    /// hue (only nudged towards red), so they stay natural from the
    /// lightest skin to the deepest.
    static func nailTones(_ lab: Lab) -> (bed: HandProfile.Colour, moon: HandProfile.Colour, tip: HandProfile.Colour) {
        let chroma = hypot(lab.a, lab.b), hue = atan2(lab.b, lab.a) * 180 / .pi
        let lift = 5 + 0.16 * max(0, 80 - lab.l)
        let bedHue = max(36, hue - 8)
        let bed = Lab(l: min(88, lab.l + lift), chroma: chroma * 0.82 + 3, hue: bedHue)
        let moon = Lab(l: min(92, lab.l + lift + 8), chroma: chroma * 0.5 + 2, hue: hue + 4)
        let tip = Lab(l: min(93, lab.l + lift + 16), chroma: max(6, chroma * 0.4), hue: max(hue, 66))
        return (bed.colour, moon.colour, tip.colour)
    }

    /// 0...1: how much each pixel of a finger or the thumb is shaded by
    /// another one standing between it and the light (up and to the left),
    /// marched across the height field and softened.
    func castShadows(_ relief: [Float], owner: [Int8], alpha: [Float]) -> [Float] {
        var shade = [Float](repeating: 0, count: width * height)
        let reach = 0.10 * scale, steps = 12
        // Lower than the key light, so the shadows show.
        let toLight = (x: -0.63, y: -0.77), rise: Float = 0.42
        let soft = Float(max(1, 0.006 * scale))
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                guard alpha[i] > 0.05, owner[i] >= 0 || relief[i] > 0 else { continue }
                var dark: Float = 0
                for k in 1...steps {
                    let t = reach * Double(k) / Double(steps)
                    let sx = Int((Double(x) + toLight.x * t).rounded()), sy = Int((Double(y) + toLight.y * t).rounded())
                    guard sx >= 0, sy >= 0, sx < width, sy < height else { break }
                    let j = sy * width + sx
                    guard owner[j] >= 0, owner[j] != owner[i] else { continue }
                    let above = relief[j] - (relief[i] + rise * Float(t))
                    dark = max(dark, min(1, above / soft))
                }
                shade[i] = dark
            }
        }
        return blur(shade, sigma: max(1, 0.01 * scale))
    }

    // MARK: Helpers

    /// Coverage (0...1, top row first) of the closed, smoothed loops `loops`.
    func fill(_ loops: [[CGPoint]]) -> [Float] {
        var bytes = [UInt8](repeating: 0, count: width * height)
        bytes.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.setShouldAntialias(true)
            ctx.setAllowsAntialiasing(true)
            // Top-left origin, palm lengths.
            ctx.translateBy(x: 0, y: Double(height))
            ctx.scaleBy(x: scale, y: -scale)
            ctx.translateBy(x: -origin.x, y: -origin.y)
            ctx.setFillColor(gray: 1, alpha: 1)
            for loop in loops {
                ctx.addPath(Self.smooth(loop))
                ctx.fillPath()
            }
        }
        return bytes.map { Float($0) / 255 }
    }

    /// A closed Catmull-Rom spline through `points`, as cubic beziers.
    static func smooth(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        let n = points.count
        guard n > 2 else { return path }
        path.move(to: points[0])
        for i in 0..<n {
            let p0 = points[(i - 1 + n) % n], p1 = points[i], p2 = points[(i + 1) % n], p3 = points[(i + 2) % n]
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        path.closeSubpath()
        return path
    }

    func nearHand(_ alpha: [Float], _ x: Int, _ y: Int) -> Bool {
        for (dx, dy) in [(-2, 0), (2, 0), (0, -2), (0, 2)] where sample(alpha, x + dx, y + dy) > 0 { return true }
        return false
    }

    func sample(_ buffer: [Float], _ x: Int, _ y: Int) -> Float {
        buffer[min(height - 1, max(0, y)) * width + min(width - 1, max(0, x))]
    }

    /// About a gaussian: three box blurs each way.
    func blur(_ src: [Float], sigma: Double) -> [Float] {
        let r = max(1, Int(sigma.rounded()))
        var a = src, b = src
        for _ in 0..<3 {
            boxPass(a, into: &b, radius: r, horizontal: true)
            boxPass(b, into: &a, radius: r, horizontal: false)
        }
        return a
    }

    func boxPass(_ src: [Float], into dst: inout [Float], radius r: Int, horizontal: Bool) {
        let (lines, count) = horizontal ? (height, width) : (width, height)
        let norm = 1 / Float(2 * r + 1)
        src.withUnsafeBufferPointer { s in
            dst.withUnsafeMutableBufferPointer { d in
                for line in 0..<lines {
                    func at(_ k: Int) -> Int {
                        let k = min(count - 1, max(0, k))
                        return horizontal ? line * width + k : k * width + line
                    }
                    var sum: Float = 0
                    for k in -r...r { sum += s[at(k)] }
                    for k in 0..<count {
                        d[at(k)] = sum * norm
                        sum += s[at(k + r + 1)] - s[at(k - r)]
                    }
                }
            }
        }
    }
}

// MARK: - Maths

private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)
}

private func smootherstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = min(1, max(0, (x - a) / (b - a)))
    return t * t * t * (t * (t * 6 - 15) + 10)
}

/// A smooth maximum: like `max`, but rounding the join over about `k`.
private func smax(_ a: Double, _ b: Double, _ k: Double) -> Double {
    let h = max(0, k - abs(a - b)) / k
    return max(a, b) + h * h * k / 4
}

private func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * t }
private func mix1(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
private func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
private func normalize(_ v: SIMD3<Double>) -> SIMD3<Double> { v / sqrt(dot(v, v)) }

/// Distance from `p` to a polyline, and how far along it (0...1) the
/// nearest point is.
private func polylineDistance(_ p: CGPoint, _ line: [CGPoint]) -> (Double, Double) {
    var best = Double.infinity, at = 0.0
    for i in 0..<(line.count - 1) {
        let a = line[i], b = line[i + 1]
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        let t = len2 == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        let d = hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
        if d < best {
            best = d
            at = (Double(i) + t) / Double(line.count - 1)
        }
    }
    return (best, at)
}

/// Smooth value noise, 0...1.
private func noise(_ x: Double, _ y: Double) -> Double {
    func hash(_ i: Int, _ j: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: i &* 374_761_393 &+ j &* 668_265_263)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Double(h ^ (h >> 16)) / Double(UInt32.max)
    }
    let i = Int(floor(x)), j = Int(floor(y))
    let fx = x - floor(x), fy = y - floor(y)
    let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
    let a = hash(i, j), b = hash(i + 1, j), c = hash(i, j + 1), d = hash(i + 1, j + 1)
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}
