import CoreGraphics
import Foundation

/// Paints the petting hand from a `HandProfile`: the back of a relaxed hand,
/// fingers pointing down, the wrist fading out at the top. Semi-realistic
/// illustration rather than a photo: a bezier silhouette, then per-pixel
/// shading of a height field built from the hand's anatomy (each finger a
/// tapered cylinder, a softly domed back of the hand, knuckles, tendons,
/// veins, nails, creases), lit from the top left with toned shadows.
/// CoreGraphics and arithmetic only; deterministic.
public enum HandPainter {
    /// A transparent picture `height` pixels tall (as wide as the hand
    /// needs), fingertips on the bottom edge.
    public static func render(_ profile: HandProfile, height: Int = 512) -> CGImage {
        let anatomy = Anatomy(profile.clamped())
        let canvas = Canvas(anatomy, height: max(48, height))
        return canvas.paint()
    }

    /// The hand in `photo`, measured and painted: what importing a photo
    /// or the camera produces. Slow (Vision); call it off the main thread.
    /// Throws `HandCutout.Failure.noHand` when there's no hand to measure.
    public static func paint(from photo: CGImage, hint: HandGuide.Pose? = nil) throws -> PaintedHand {
        let profile = try HandProfile.measure(photo, hint: hint)
        return PaintedHand(image: render(profile), profile: profile)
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
/// the middle knuckle (1), x across (the thumb on +x for a right hand).
struct Anatomy {
    let profile: HandProfile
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
    /// Where the forearm is cut and fully faded.
    let top = -0.36
    let fadeTo = 0.24
    /// The back of the hand's height over the table, in palm lengths.
    let palmHeight = 0.10
    var tendons: [[CGPoint]] = []
    var veins: [[CGPoint]] = []

    init(_ profile: HandProfile) {
        self.profile = profile
        mirror = profile.side == .left ? -1 : 1
        let m = mirror
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * m, y: y) }

        let fingers = profile.fingers
        let w = fingers.map(\.width)
        // Knuckles side by side, spaced so the palm comes out its measured width.
        let unit = (w[1] + w[0]) / 2 + (w[1] + w[2]) / 2 + (w[2] + w[3]) / 2
        let spacing = min(1.2, max(0.92, (profile.palmWidth - (w[0] + w[3]) / 2 - 0.03) / unit))
        let xs = [spacing * (w[1] + w[0]) / 2, 0, -spacing * (w[1] + w[2]) / 2,
                  -spacing * ((w[1] + w[2]) / 2 + (w[2] + w[3]) / 2)]
        // Relaxed and gently spread: a little fan, the little finger curling in.
        let spread = [3.5, 0.5, -2.5, -6.5], bend = [-1.5, -0.5, 1.0, 2.5]
        for i in 0..<4 {
            let f = fingers[i]
            let mcp = point(xs[i], f.knuckle)
            tubes.append(Tube(finger: f, base: mcp, angle: spread[i], bend: bend[i], mirror: m))
        }
        let t = profile.thumb
        tubes.append(Tube(thumb: t, base: point(t.out, t.along), mirror: m))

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

    /// The back of the hand and the wrist, as a closed loop of points to be
    /// smoothed: up the little-finger side, along the webs between the
    /// fingers (hidden under them except for the dips between), the web of
    /// the thumb, round the ball of the thumb and up the wrist.
    static func palmOutline(tubes: [Tube], profile: HandProfile, mirror m: Double, top: Double,
                            webs: Bool) -> [CGPoint] {
        let index = tubes[0], little = tubes[3], thumb = tubes[4]
        let wristHalf = 0.37 * profile.palmWidth
        var points: [CGPoint] = []
        points.append(CGPoint(x: -wristHalf * 0.94 * m, y: top))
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
        // The thumb's web: a soft, slightly hollow curve out to the thumb.
        let webEnd = thumb.edge(at: thumb.phalanges[0] + 0.35 * thumb.phalanges[1], side: -m)
        let mid = CGPoint(x: (indexEdge.x + webEnd.x) / 2, y: (indexEdge.y + webEnd.y) / 2)
        let pull = CGPoint(x: -0.03 * m, y: -0.02)
        points.append(CGPoint(x: mid.x + pull.x, y: mid.y + pull.y))
        points.append(webEnd)
        // Inside the thumb, then round the ball of it back to the wrist.
        points.append(thumb.centre(at: 0.55 * thumb.phalanges[0]))
        let ball = thumb.edge(at: 0.25 * thumb.phalanges[0], side: m)
        points.append(ball)
        points.append(CGPoint(x: wristHalf * m, y: -0.02))
        points.append(CGPoint(x: wristHalf * 0.94 * m, y: top))
        return points
    }
}

/// A finger or the thumb: a tapered tube round a bent centre line, with a
/// rounded tip.
struct Tube {
    /// Base, first joint, second joint, and the tip cap's centre.
    var joints: [CGPoint]
    /// Arc length at each of `joints`.
    var arc: [Double]
    var phalanges: [Double]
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

    init(finger f: HandProfile.Finger, base: CGPoint, angle: Double, bend: Double, mirror m: Double) {
        let p = f.phalanges, w = f.width
        let tipRadius = 0.425 * w
        cap = 0.44 * w
        phalanges = p
        isThumb = false
        mirror = m
        (joints, arc) = Self.chain(base: base, lengths: [p[0], p[1], p[2] - cap],
                                   angles: [angle, angle + bend, angle + 2 * bend], mirror: m)
        let s1 = p[0], s2 = p[0] + p[1], end = p[0] + p[1] + p[2] - cap
        knots = [(-0.1, 0.54 * w), (0, 0.52 * w), (0.5 * s1, 0.47 * w), (s1, 0.49 * w),
                 (s1 + 0.5 * p[1], 0.44 * w), (s2, 0.45 * w), (s2 + 0.45 * p[2], 0.445 * w), (end, tipRadius)]
        nailStart = s2 + 0.30 * p[2]
        nailWidth = 0.66
        nailShift = 0
    }

    init(thumb t: HandProfile.Thumb, base: CGPoint, mirror m: Double) {
        let p = t.phalanges, w = t.width
        cap = 0.44 * w
        phalanges = p
        isThumb = true
        mirror = m
        (joints, arc) = Self.chain(base: base, lengths: [p[0], p[1], p[2] - cap],
                                   angles: [t.angle, t.angle - 5, t.angle - 10], mirror: m)
        let s1 = p[0], s2 = p[0] + p[1], end = p[0] + p[1] + p[2] - cap
        knots = [(-0.1, 0.75 * w), (0, 0.72 * w), (0.55 * s1, 0.60 * w), (s1, 0.53 * w),
                 (s1 + 0.5 * p[1], 0.47 * w), (s2, 0.49 * w), (s2 + 0.45 * p[2], 0.47 * w), (end, 0.44 * w)]
        nailStart = s2 + 0.28 * p[2]
        nailWidth = 0.52
        nailShift = 0.28
    }

    static func chain(base: CGPoint, lengths: [Double], angles: [Double], mirror m: Double) -> ([CGPoint], [Double]) {
        var points = [base], arc = [0.0]
        for (len, angle) in zip(lengths, angles) {
            let a = angle * .pi / 180, last = points[points.count - 1]
            points.append(CGPoint(x: last.x + sin(a) * len * m, y: last.y + cos(a) * len))
            arc.append(arc[arc.count - 1] + len)
        }
        return (points, arc)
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

// MARK: - Painting

/// The pixels: the anatomy scaled into a bitmap, the silhouette filled with
/// CoreGraphics, then shaded pixel by pixel.
struct Canvas {
    let anatomy: Anatomy
    let width: Int
    let height: Int
    /// Pixels per palm length.
    let scale: Double
    let origin: CGPoint

    init(_ anatomy: Anatomy, height: Int) {
        self.anatomy = anatomy
        var minX = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        for p in anatomy.palm + anatomy.tubes.flatMap({ $0.outline(step: 0.02) }) {
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
            maxY = max(maxY, p.y)
        }
        let pad = 2.0
        scale = (Double(height) - pad) / (maxY - anatomy.top)
        self.height = height
        width = Int(((maxX - minX) * scale + 2 * pad).rounded(.up))
        // Centred in the rounded-up width, so a left hand is exactly a
        // right hand's mirror image.
        origin = CGPoint(x: minX - (Double(width) / scale - (maxX - minX)) / 2, y: anatomy.top)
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
                        let rise = 0.5 + 0.4 * smoothstep(0, tube.phalanges[0] + tube.phalanges[1], hit.s)
                        th = sqrt(1 - e * e) * 0.85 * hit.radius * rise
                    } else {
                        let lift = 0.03 * (1 - smoothstep(0, 0.85 * tube.phalanges[0], hit.s))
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
                // warmer skin over them.
                for k in 0..<4 {
                    let tube = tubes[k]
                    let c = tube.centre(at: 0.02), d = tube.direction(at: 0)
                    let ox = p.x - c.x, oy = p.y - c.y
                    let along = ox * d.x + oy * d.y, across = ox * d.y - oy * d.x
                    let r = tube.radius(0)
                    let g = exp(-(along * along) / (2 * 0.07 * 0.07) - (across * across) / (2 * 0.6 * r * 0.6 * r))
                    h += (k == 3 ? 0.018 : 0.025) * g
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
                    // Creases across the two finger joints, concentric arcs
                    // bowing round the joint; stronger at the middle one.
                    var c = 0.0
                    for (j, s0) in tube.creases.enumerated() {
                        let lines: [(Double, Double)] = j == 0
                            ? [(-0.030, 0.55), (-0.012, 0.9), (0.006, 1.0), (0.024, 0.6)]
                            : [(-0.010, 0.6), (0.008, 0.75)]
                        for (n, (offset, strength)) in lines.enumerated() {
                            let wobble = 0.004 * sin(Double(who * 7 + n * 3 + j) + hit.q * 2.3)
                            let line = s0 + offset * (1 + 0.9 * hit.q * hit.q) + wobble
                            let width = max(0.0045, 0.55 * px)
                            let reach = 0.62 + 0.18 * sin(Double(who * 5 + n * 11 + j * 3))
                            c += strength * exp(-pow((hit.s - line) / width, 2))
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
                    let side = smoothstep(1, 1 - edgeSoft / (tube.nailWidth * hit.radius), abs(q))
                    let back = smoothstep(cuticle, cuticle + edgeSoft / (tube.length - tube.nailStart), u)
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
        // Nail beds are pink whatever the skin: blood under a clear plate.
        let nailHue = hue + (30 - hue) * 0.7
        let nailPink = lin(Lab(l: min(90, lab.l + 4), chroma: max(14, chroma * 0.9), hue: nailHue).colour) / skin
        let nailTip = lin(Lab(l: min(92, lab.l + 12), chroma: max(8, chroma * 0.45), hue: hue + 10).colour) / skin
        let lunula = lin(Lab(l: min(92, lab.l + 8), chroma: max(8, chroma * 0.6), hue: hue - 5).colour) / skin

        let lightDir = normalize(SIMD3(-0.45, -0.55, 0.70))
        let half = normalize(lightDir + SIMD3(0, 0, 1))

        var out = [UInt8](repeating: 0, count: n * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                var cover = Double(alpha[i])
                guard cover > 0.002 else { continue }
                let p = unit(x, y)
                // The forearm fades out towards the top.
                cover *= smootherstep(a.top, a.fadeTo, p.y)
                guard cover > 0.002 else { continue }

                let hx = Double(sample(relief, x + 1, y) - sample(relief, x - 1, y)) / 2
                let hy = Double(sample(relief, x, y + 1) - sample(relief, x, y - 1)) / 2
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
                if m > 0, owner[i] >= 0 {
                    let tube = tubes[Int(owner[i])], hit = hits[i]
                    let u = (hit.s - tube.nailStart) / max(0.01, tube.length - tube.nailStart)
                    var bed = nailPink
                    bed = mix(bed, lunula, (1 - smoothstep(0.05, 0.28, u)) * 0.45)
                    bed = mix(bed, nailTip, smoothstep(0.84, 0.95, hit.e) * 0.7)
                    tint = mix(tint, bed, m)
                    gloss = mix1(gloss, 0.30, m)
                    shine = mix1(shine, 70, m)
                    // The cuticle's thin, darker rim.
                    let q = (hit.q * tube.mirror - tube.nailShift) / tube.nailWidth
                    let cuticle = 0.10 * q * q
                    let rim = exp(-pow((u - cuticle) / 0.06, 2)) * (1 - smoothstep(0.7, 1.05, abs(q)))
                    tint = mix(tint, creaseTone, rim * 0.35)
                    // A soft window reflection on the lit side of the nail.
                    let qi = hit.q / tube.nailWidth
                    let streak = exp(-pow((qi + 0.35) / 0.22, 2)) * smoothstep(0.1, 0.35, u) * (1 - smoothstep(0.65, 0.9, u))
                    colour += SIMD3(repeating: 0.20 * streak * m)
                }
                colour *= tint

                // Occlusion where surfaces meet.
                let cavity = max(0, Double(wide[i] - relief[i])) / (0.02 * scale)
                colour = mix(colour, shadow * 0.55, min(0.6, cavity * 0.35))

                // A broad light from the top left across the whole hand.
                let across = (p.x - origin.x) / (Double(width) / scale), down = (p.y - a.top) / (Double(height) / scale)
                colour *= 1.05 - 0.10 * (0.4 * across + 0.6 * down)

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
