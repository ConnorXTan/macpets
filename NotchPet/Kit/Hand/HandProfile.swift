import CoreGraphics
import Foundation

/// What `HandPainter` needs to draw someone's hand, measured from a photo
/// of it: the skin's colour, the hand's proportions and which hand it is.
/// The photo is only a reference; none of its pixels end up in the drawing.
///
/// Lengths and widths are in palm lengths (wrist to the middle knuckle, as
/// Vision places those joints), so a profile doesn't care how big the hand
/// was in the photo. Every value is clamped to the range Vision reports for
/// real hands (`clamped`), and the pose is not kept at all: the painter
/// always draws its own petting pose, and carries only each measurement's
/// difference from `standard` over to a hand of natural proportions (see
/// `HandPainter.proportions`), so a crooked or badly detected photo still
/// gives a nice hand.
public struct HandProfile: Codable, Equatable, Sendable {
    public enum Side: String, Codable, Sendable {
        case left, right
    }

    /// An sRGB colour, each channel 0...1.
    public struct Colour: Codable, Equatable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    public struct Finger: Codable, Equatable, Sendable {
        /// How far down the palm its knuckle (MCP) sits, along the wrist →
        /// middle knuckle line: 1 for the middle finger, a little less for
        /// the others, since the knuckles make an arc.
        public var knuckle: Double
        /// MCP → PIP, PIP → DIP and DIP → tip.
        public var phalanges: [Double]
        /// Across the finger near its base.
        public var width: Double

        public init(knuckle: Double, phalanges: [Double], width: Double) {
            self.knuckle = knuckle
            self.phalanges = phalanges
            self.width = width
        }

        public var length: Double { phalanges.reduce(0, +) }
    }

    public struct Thumb: Codable, Equatable, Sendable {
        /// Its base (CMC): how far down the palm from the wrist, and how far
        /// out from the palm's middle line towards the thumb side.
        public var along: Double
        public var out: Double
        /// Degrees it points away from the palm's middle line.
        public var angle: Double
        /// CMC → MP, MP → IP and IP → tip.
        public var phalanges: [Double]
        /// Across the thumb at its first joint.
        public var width: Double

        public init(along: Double, out: Double, angle: Double, phalanges: [Double], width: Double) {
            self.along = along
            self.out = out
            self.angle = angle
            self.phalanges = phalanges
            self.width = width
        }
    }

    /// The hand's own side, if known. Nil draws a right hand.
    public var side: Side?
    /// The skin's colour in even light, and the tones it takes in shadow and
    /// where the light catches it (derived from `skin`).
    public var skin: Colour
    public var shadow: Colour
    public var highlight: Colour
    /// Wrist to middle knuckle in the photo, in pixels. For reference only.
    public var palmLength: Double
    /// Across the knuckles, edge to edge.
    public var palmWidth: Double
    public var index: Finger
    public var middle: Finger
    public var ring: Finger
    public var little: Finger
    public var thumb: Thumb

    public init(side: Side?, skin: Colour, palmLength: Double, palmWidth: Double,
                index: Finger, middle: Finger, ring: Finger, little: Finger, thumb: Thumb) {
        self.side = side
        self.skin = skin
        (shadow, highlight) = Self.tones(for: skin)
        self.palmLength = palmLength
        self.palmWidth = palmWidth
        self.index = index
        self.middle = middle
        self.ring = ring
        self.little = little
        self.thumb = thumb
    }

    /// Index, middle, ring, little.
    public var fingers: [Finger] { [index, middle, ring, little] }

    /// An average adult hand as Vision measures one, with a warm
    /// light-medium skin tone. Vision's joints aren't anatomy's: its finger
    /// bones come out longer against the palm, the index knuckle sits about
    /// level with the middle one, and the thumb's base (CMC) lands on the
    /// palm's edge, well out from its middle. Calibrated on photos of real
    /// hands, back and palm, so a typical hand measures about this.
    public static let standard = HandProfile(
        side: nil,
        skin: Colour(red: 0.87, green: 0.68, blue: 0.56),
        palmLength: 0,
        palmWidth: 1.08,
        index: Finger(knuckle: 1.01, phalanges: [0.45, 0.28, 0.28], width: 0.230),
        middle: Finger(knuckle: 1.00, phalanges: [0.48, 0.31, 0.27], width: 0.225),
        ring: Finger(knuckle: 0.92, phalanges: [0.43, 0.28, 0.28], width: 0.205),
        little: Finger(knuckle: 0.78, phalanges: [0.33, 0.20, 0.23], width: 0.180),
        thumb: Thumb(along: 0.25, out: 0.44, angle: 27, phalanges: [0.48, 0.44, 0.37], width: 0.250))

    // MARK: Clamping

    /// Each measurement pulled into the range Vision gives for real hands:
    /// lengths and widths within about half again of the standard hand's
    /// (wide, since a cropped wrist stretches every length and the painter
    /// damps them anyway), the skin into the range skin comes in. Anything
    /// not a number becomes the standard.
    public func clamped() -> HandProfile {
        let std = Self.standard
        func fit(_ v: Double, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            v.isFinite ? min(max(v, range.lowerBound), range.upperBound) : fallback
        }
        func scaled(_ v: Double, _ standard: Double, _ low: Double, _ high: Double) -> Double {
            fit(v, (standard * low)...(standard * high), standard)
        }
        func finger(_ f: Finger, _ s: Finger) -> Finger {
            Finger(knuckle: fit(f.knuckle, (s.knuckle - 0.14)...min(1.1, s.knuckle + 0.12), s.knuckle),
                   phalanges: (0..<3).map { i in
                       scaled(i < f.phalanges.count ? f.phalanges[i] : .nan, s.phalanges[i], 0.6, 1.6)
                   },
                   width: scaled(f.width, s.width, 0.6, 1.6))
        }
        var out = HandProfile(
            side: side,
            skin: Self.plausibleSkin(skin),
            palmLength: palmLength.isFinite ? max(0, palmLength) : 0,
            palmWidth: fit(palmWidth, 0.80...1.45, std.palmWidth),
            index: finger(index, std.index), middle: finger(middle, std.middle),
            ring: finger(ring, std.ring), little: finger(little, std.little),
            thumb: Thumb(along: fit(thumb.along, 0.10...0.40, std.thumb.along),
                         out: fit(thumb.out, 0.20...0.60, std.thumb.out),
                         angle: fit(thumb.angle, 10...50, std.thumb.angle),
                         phalanges: (0..<3).map { i in
                             scaled(i < thumb.phalanges.count ? thumb.phalanges[i] : .nan,
                                    std.thumb.phalanges[i], 0.6, 1.6)
                         },
                         width: scaled(thumb.width, std.thumb.width, 0.55, 1.6)))
        // The palm is measured to the middle knuckle.
        out.middle.knuckle = 1
        return out
    }

    // MARK: Skin

    /// `colour` moved into the range human skin comes in: in CIELAB, light
    /// enough to not be black and dark enough to not be paper, a warm hue
    /// between red-orange and yellow, and neither grey nor garish.
    static func plausibleSkin(_ colour: Colour) -> Colour {
        let c = Lab(colour)
        guard c.l.isFinite, c.a.isFinite, c.b.isFinite else { return standard.skin }
        let l = min(max(c.l, 28), 86)
        var chroma = hypot(c.a, c.b)
        var hue = atan2(c.b, c.a) * 180 / .pi
        if chroma < 1 { hue = 55 }
        hue = min(max(hue, 30), 72)
        chroma = min(max(chroma, 12), 36)
        return Lab(l: l, chroma: chroma, hue: hue).colour
    }

    /// Shadow and highlight tones for `skin`: darker, redder and richer in
    /// shadow (light scattered under the skin comes back red); paler and a
    /// little more golden where the light catches it.
    static func tones(for skin: Colour) -> (shadow: Colour, highlight: Colour) {
        let c = Lab(skin)
        let chroma = hypot(c.a, c.b), hue = atan2(c.b, c.a) * 180 / .pi
        let shadow = Lab(l: c.l * 0.68, chroma: chroma * 1.18, hue: hue - 9).colour
        let highlight = Lab(l: c.l + (100 - c.l) * 0.32, chroma: chroma * 0.82, hue: hue + 3).colour
        return (shadow, highlight)
    }

    // MARK: Measuring

    /// The profile of the hand in `photo`. The hand is found with Vision in
    /// the photo's own frame; `hint` (a pose from the camera preview, same
    /// coordinates) stands in when that fails. Slow (Vision); call it off
    /// the main thread. Throws `HandCutout.Failure.noHand` without a hand.
    public static func measure(_ photo: CGImage, hint: HandGuide.Pose? = nil) throws -> HandProfile {
        guard let pose = HandCutout.detect(in: photo) ?? hint, HandCutout.complete(pose) else {
            throw HandCutout.Failure.noHand
        }
        return measure(pose, in: photo, lifted: HandCutout.lift(photo, around: pose))
    }

    /// The measuring itself. `lifted` is the photo with everything but the
    /// subject transparent (see `HandCutout.lift`); without it colour is
    /// only sampled right on the bones and widths fall back to the standard
    /// hand's ratios.
    static func measure(_ pose: HandGuide.Pose, in photo: CGImage, lifted: CGImage?) -> HandProfile {
        typealias Joint = HandGuide.Joint
        let w = photo.width, h = photo.height
        let colours = HandCutout.rgba(photo)
        let mask = lifted.flatMap { $0.width == w && $0.height == h ? HandCutout.rgba($0) : nil }
        let std = standard
        let side = Self.side(of: pose)

        // Pixel coordinates, y up like Vision's.
        func px(_ joint: Joint) -> CGPoint? {
            pose.point(joint).map { CGPoint(x: $0.x * Double(w), y: $0.y * Double(h)) }
        }
        guard let wrist = px(.wrist), let knuckle = px(.middleMCP) else { return std.with(side: side) }
        let palm = HandGuide.distance(wrist, knuckle)
        guard palm > 4 else { return std.with(side: side) }

        // `d` runs wrist → middle knuckle, `n` square to it towards the thumb.
        let d = CGPoint(x: (knuckle.x - wrist.x) / palm, y: (knuckle.y - wrist.y) / palm)
        var n = CGPoint(x: -d.y, y: d.x)
        let thumbwards: CGPoint? = {
            if let i = px(.indexMCP), let l = px(.littleMCP) { return CGPoint(x: i.x - l.x, y: i.y - l.y) }
            if let t = px(.thumbCMC) { return CGPoint(x: t.x - wrist.x, y: t.y - wrist.y) }
            return nil
        }()
        if let t = thumbwards, t.x * n.x + t.y * n.y < 0 { n = CGPoint(x: -n.x, y: -n.y) }
        func along(_ p: CGPoint) -> Double { Double((p.x - wrist.x) * d.x + (p.y - wrist.y) * d.y) / palm }
        func out(_ p: CGPoint) -> Double { Double((p.x - wrist.x) * n.x + (p.y - wrist.y) * n.y) / palm }

        func opaque(_ p: CGPoint) -> Bool? {
            guard let mask else { return nil }
            let x = Int(p.x), row = h - 1 - Int(p.y)
            guard x >= 0, x < w, row >= 0, row < h else { return false }
            return mask[(row * w + x) * 4 + 3] > 128
        }

        /// Across the limb at `p`, square to `dir`: marches out each way
        /// until it leaves the subject. A side that runs into `limit`
        /// (usually the next finger) without leaving it is not trusted.
        func width(at p: CGPoint, along dir: CGPoint, limit: Double) -> Double? {
            guard mask != nil, opaque(p) == true else { return nil }
            let side = CGPoint(x: -dir.y, y: dir.x)
            var reach: [Double?] = []
            for sign in [-1.0, 1.0] {
                var t = 0.0
                var found: Double?
                while t < limit {
                    t += 0.5
                    let q = CGPoint(x: p.x + side.x * t * sign, y: p.y + side.y * t * sign)
                    if opaque(q) != true { found = t; break }
                }
                reach.append(found)
            }
            switch (reach[0], reach[1]) {
            case let (a?, b?): return a + b
            case let (a?, nil), let (nil, a?): return 2 * a
            default: return nil
            }
        }

        // Proportions.
        let chains: [(Joint, Joint, Joint, Joint)] = [
            (.indexMCP, .indexPIP, .indexDIP, .indexTip), (.middleMCP, .middlePIP, .middleDIP, .middleTip),
            (.ringMCP, .ringPIP, .ringDIP, .ringTip), (.littleMCP, .littlePIP, .littleDIP, .littleTip),
        ]
        let standards = std.fingers
        let mcps = chains.map { px($0.0) }
        var fingers: [Finger] = []
        for (k, chain) in chains.enumerated() {
            let s = standards[k]
            let joints = [px(chain.0), px(chain.1), px(chain.2), px(chain.3)]
            var phalanges = s.phalanges
            for i in 0..<3 {
                if let a = joints[i], let b = joints[i + 1] { phalanges[i] = HandGuide.distance(a, b) / palm }
            }
            var fingerWidth = s.width
            if let a = joints[0], let b = joints[1] {
                let len = HandGuide.distance(a, b)
                if len > 1 {
                    let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                    let dir = CGPoint(x: (b.x - a.x) / len, y: (b.y - a.y) / len)
                    // Half-way to the neighbouring knuckles, or a quarter palm.
                    let neighbours = [k > 0 ? mcps[k - 1] : nil, k < 3 ? mcps[k + 1] : nil].compactMap { $0 }
                    let gap = neighbours.map { HandGuide.distance($0, a) }.min() ?? 0.4 * palm
                    let limit = min(0.25 * palm, 0.6 * gap)
                    if let measured = width(at: mid, along: dir, limit: limit) { fingerWidth = measured / palm }
                }
            }
            let knuckleAt = joints[0].map(along) ?? s.knuckle
            fingers.append(Finger(knuckle: knuckleAt, phalanges: phalanges, width: fingerWidth))
        }

        // Palm width: the knuckles' span plus the flesh past the outer two.
        var palmWidth = std.palmWidth
        if let i = mcps[0], let l = mcps[3] {
            let span = HandGuide.distance(i, l)
            if span > 1 {
                let u = CGPoint(x: (i.x - l.x) / span, y: (i.y - l.y) / span)
                func edge(from p: CGPoint, _ dir: CGPoint, fallback: Double) -> Double {
                    guard mask != nil, opaque(p) == true else { return fallback }
                    var t = 0.0
                    while t < 0.25 * palm {
                        t += 0.5
                        if opaque(CGPoint(x: p.x + dir.x * t, y: p.y + dir.y * t)) != true { return t }
                    }
                    return fallback
                }
                let outIndex = edge(from: i, u, fallback: fingers[0].width * palm / 2)
                let outLittle = edge(from: l, CGPoint(x: -u.x, y: -u.y), fallback: fingers[3].width * palm / 2)
                palmWidth = (span + outIndex + outLittle) / palm
            }
        }

        // The thumb, placed on the palm and pointing away from its middle line.
        var thumb = std.thumb
        if let cmc = px(.thumbCMC) {
            thumb.along = along(cmc)
            thumb.out = out(cmc)
        }
        let thumbJoints = [px(.thumbCMC), px(.thumbMP), px(.thumbIP), px(.thumbTip)]
        for i in 0..<3 {
            if let a = thumbJoints[i], let b = thumbJoints[i + 1] { thumb.phalanges[i] = HandGuide.distance(a, b) / palm }
        }
        if let a = thumbJoints[0], let b = thumbJoints[2] {
            let v = CGPoint(x: b.x - a.x, y: b.y - a.y)
            let x = Double(v.x * d.x + v.y * d.y), y = Double(v.x * n.x + v.y * n.y)
            if hypot(x, y) > 1 { thumb.angle = atan2(y, x) * 180 / .pi }
        }
        if let a = thumbJoints[1], let b = thumbJoints[2] {
            let len = HandGuide.distance(a, b)
            if len > 1, let measured = width(at: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2),
                                             along: CGPoint(x: (b.x - a.x) / len, y: (b.y - a.y) / len),
                                             limit: 0.25 * palm) {
                thumb.width = measured / palm
            }
        }

        // Skin: the middle of every bone, and across the back of the hand,
        // where it is surely skin; the median in CIELAB, so highlights,
        // shadows, creases and the odd stray pixel don't pull it about.
        var samples: [Lab] = []
        if let colours {
            var points: [CGPoint] = []
            for chain in HandCutout.bones {
                let joints = chain.compactMap(px)
                for (a, b) in zip(joints.dropFirst(), joints.dropFirst(2)) {
                    for t in [0.35, 0.5, 0.65] {
                        points.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                    }
                }
            }
            for m in mcps.compactMap({ $0 }) {
                for t in [0.35, 0.55, 0.75] {
                    points.append(CGPoint(x: wrist.x + (m.x - wrist.x) * t, y: wrist.y + (m.y - wrist.y) * t))
                }
            }
            for p in points {
                let x = Int(p.x), row = h - 1 - Int(p.y)
                guard x >= 0, x < w, row >= 0, row < h else { continue }
                if let mask, mask[(row * w + x) * 4 + 3] <= 200 { continue }
                let i = (row * w + x) * 4
                let a = Double(colours[i + 3]) / 255
                guard a > 0.8 else { continue }
                samples.append(Lab(Colour(red: Double(colours[i]) / 255 / a, green: Double(colours[i + 1]) / 255 / a,
                                          blue: Double(colours[i + 2]) / 255 / a)))
            }
        }
        let skin = samples.count >= 5
            ? Lab(l: percentile(samples.map(\.l), 0.65), a: HandCutout.median(samples.map(\.a)),
                  b: HandCutout.median(samples.map(\.b))).colour
            : std.skin

        return HandProfile(side: side, skin: skin, palmLength: palm, palmWidth: palmWidth,
                           index: fingers[0], middle: fingers[1], ring: fingers[2], little: fingers[3],
                           thumb: thumb).clamped()
    }

    /// Skin in shadow darkens more than skin in the light brightens, so the
    /// even-light tone sits a little above the median lightness.
    static func percentile(_ xs: [Double], _ p: Double) -> Double {
        let sorted = xs.sorted()
        return sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))]
    }

    /// Which hand: from the side its thumb is on, taking it that the photo
    /// shows the back of the hand (what the capture window asks for), since
    /// Vision's own guess is often wrong; Vision's when the thumb's side
    /// can't be told.
    static func side(of pose: HandGuide.Pose) -> Side? {
        if let thumbLeft = HandGuide.thumbOnLeft(pose) { return thumbLeft ? .right : .left }
        switch pose.chirality {
        case .left: return .left
        case .right: return .right
        case nil: return nil
        }
    }

    func with(side: Side?) -> HandProfile {
        var copy = self
        copy.side = side
        return copy
    }

    // MARK: Files

    public func write(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    public static func read(from url: URL) -> HandProfile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(HandProfile.self, from: data)
    }
}

// MARK: Colour

/// CIELAB (D65), where lightness and colour are apart and distances are
/// roughly what the eye sees, so medians and clamps behave.
struct Lab: Equatable {
    var l: Double
    var a: Double
    var b: Double

    init(l: Double, a: Double, b: Double) {
        self.l = l
        self.a = a
        self.b = b
    }

    init(l: Double, chroma: Double, hue degrees: Double) {
        let h = degrees * .pi / 180
        self.init(l: l, a: chroma * cos(h), b: chroma * sin(h))
    }

    init(_ c: HandProfile.Colour) {
        let r = Self.linear(c.red), g = Self.linear(c.green), b = Self.linear(c.blue)
        let x = (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
        let y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
        let z = (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883
        func f(_ t: Double) -> Double { t > 216.0 / 24389 ? cbrt(t) : (24389.0 / 27 * t + 16) / 116 }
        let fx = f(x), fy = f(y), fz = f(z)
        self.init(l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }

    var colour: HandProfile.Colour {
        let fy = (l + 16) / 116, fx = fy + a / 500, fz = fy - b / 200
        func inv(_ t: Double) -> Double { t * t * t > 216.0 / 24389 ? t * t * t : (116 * t - 16) * 27 / 24389 }
        let x = inv(fx) * 0.95047, y = inv(fy), z = inv(fz) * 1.08883
        let r = 3.2404542 * x - 1.5371385 * y - 0.4985314 * z
        let g = -0.9692660 * x + 1.8760108 * y + 0.0415560 * z
        let bl = 0.0556434 * x - 0.2040259 * y + 1.0572252 * z
        return HandProfile.Colour(red: Self.gamma(r), green: Self.gamma(g), blue: Self.gamma(bl))
    }

    /// sRGB's transfer curve, both ways, clamped to 0...1.
    static func linear(_ v: Double) -> Double {
        let v = min(max(v, 0), 1)
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    static func gamma(_ v: Double) -> Double {
        let v = min(max(v, 0), 1)
        return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
    }
}
