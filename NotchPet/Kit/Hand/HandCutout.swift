import CoreGraphics
import CoreImage
import Foundation
import Vision

/// Turns a photo of a raised hand into the petting hand's sprite: lifts
/// the hand off the background with Vision, cuts the forearm off at the
/// wrist, turns it so the fingertips point down (wrist at the top, the way
/// it reaches down onto the pet), crops and shrinks it. Synchronous and
/// slow (a second or so of Vision); call it off the main thread.
///
/// Mirroring: work from the camera's own, unmirrored frame. That shows the
/// back of the user's right hand as it really looks, and turning it (a
/// rotation, never a flip) so the fingers point down gives exactly what the
/// user would see with that hand laid on the screen reaching down. Pass
/// `mirrored: true` for a frame that was mirrored like the preview and it
/// is flipped back first.
public enum HandCutout {
    /// Longest side of the finished sprite, in pixels.
    public static let maxSide = 512
    /// Most of the clip lines around the hand the subject may cross before
    /// the cut-out is judged not to be just a hand.
    public static let maxBandShare = 0.2

    public enum Failure: Error, Equatable {
        /// Vision found no hand in the photo.
        case noHand
        /// The hand couldn't be lifted cleanly off the background.
        case noCutout

        public var message: String {
            switch self {
            case .noHand: return "Couldn't find your hand in the photo. Try again?"
            case .noCutout: return "Couldn't cut out your hand. Try a plainer background."
            }
        }
    }

    /// The sprite for `photo`. The hand is found again in the full-size
    /// photo; `hint` (a pose from the live preview, same coordinates) is
    /// used only when that fails.
    public static func make(from photo: CGImage, hint: HandGuide.Pose? = nil,
                            mirrored: Bool = false) throws -> CGImage {
        let photo = mirrored ? flipped(photo) : photo
        let hint = mirrored ? hint?.mirrored() : hint
        guard let pose = detect(in: photo) ?? hint, complete(pose) else { throw Failure.noHand }
        guard let lifted = lift(photo, around: pose), let cut = cut(lifted, pose: pose) else {
            throw Failure.noCutout
        }
        return PetCutout.scaled(cut, maxSide: maxSide)
    }

    /// The biggest hand Vision finds in `image`, or nil.
    public static func detect(in image: CGImage) -> HandGuide.Pose? {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        return HandGuide.Pose.largest(request.results ?? [], aspect: Double(image.width) / Double(image.height))
    }

    /// Enough of the hand to cut along: the wrist, the middle knuckle, and
    /// most of the fingers.
    static func complete(_ pose: HandGuide.Pose) -> Bool {
        guard pose.point(.wrist) != nil, pose.point(.middleMCP) != nil else { return false }
        let fingers = (HandGuide.Joint.knuckles + HandGuide.Joint.tips).filter { pose.point($0) != nil }
        return fingers.count >= 6
    }

    /// The photo with everything but the foreground instances around the
    /// hand made transparent, at the photo's size (not cropped, so the
    /// pose's coordinates still line up). Usually that's the whole person;
    /// `cut` trims them back to the hand.
    static func lift(_ photo: CGImage, around pose: HandGuide.Pose) -> CGImage? {
        guard let box = pose.bounds, let length = pose.length else { return nil }
        // Pad the joints' box by a finger's width or so each way.
        let pad = length * 0.12
        let padded = box.insetBy(dx: -pad / pose.aspect, dy: -pad)
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: photo, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty,
                  let kept = PetCutout.instances(in: observation.instanceMask, inside: padded),
                  !kept.isEmpty else { return nil }
            let buffer = try observation.generateMaskedImage(ofInstances: kept, from: handler,
                                                             croppedToInstancesExtent: false)
            let ci = CIImage(cvPixelBuffer: buffer)
            return CIContext().createCGImage(ci, from: ci.extent)
        } catch {
            return nil
        }
    }

    // MARK: Geometry

    /// The hand out of `lifted` (transparent everywhere but the subject,
    /// the same framing as the photo `pose` was found in): the forearm cut
    /// off with a soft line across the wrist, perpendicular to the wrist →
    /// middle-knuckle direction and a little past the wrist; anything far
    /// from the hand (the face, the shoulder) dropped; turned fingertips
    /// down; cropped to what's left. Nil when what's left doesn't look like
    /// the hand. Not scaled.
    public static func cut(_ lifted: CGImage, pose: HandGuide.Pose) -> CGImage? {
        let w = lifted.width, h = lifted.height
        // Pixel coordinates with y up, like Vision's (and CGContext's).
        func px(_ joint: HandGuide.Joint) -> CGPoint? {
            pose.point(joint).map { CGPoint(x: $0.x * Double(w), y: $0.y * Double(h)) }
        }
        guard let wrist = px(.wrist), let knuckle = px(.middleMCP) else { return nil }
        let palm = HandGuide.distance(wrist, knuckle)
        guard palm > 4 else { return nil }
        // `along` runs wrist → knuckle; `across` is square to it.
        let d = CGPoint(x: (knuckle.x - wrist.x) / palm, y: (knuckle.y - wrist.y) / palm)
        let n = CGPoint(x: -d.y, y: d.x)
        func along(_ p: CGPoint) -> Double { Double((p.x - wrist.x) * d.x + (p.y - wrist.y) * d.y) }
        func across(_ p: CGPoint) -> Double { Double((p.x - wrist.x) * n.x + (p.y - wrist.y) * n.y) }

        let joints = HandGuide.Joint.allCases.compactMap(px)
        let alongs = joints.map(along), acrosses = joints.map(across)
        let wristCut = -0.12 * palm            // keep a sliver past the wrist
        let soft = 2.5                          // px of feathering on that cut
        let farEnd = (alongs.max() ?? palm) + 0.35 * palm
        let sideMin = (acrosses.min() ?? 0) - 0.35 * palm
        let sideMax = (acrosses.max() ?? 0) + 0.35 * palm

        guard var pixels = rgba(lifted) else { return nil }
        // The subject crossing the side and far clip lines: a lifted hand
        // stops well short of them, a hand Vision couldn't tell from what's
        // behind it (the face, a hood) runs straight across.
        var band = 0, bandOpaque = 0
        for row in 0..<h {
            let y = Double(h - 1 - row) + 0.5   // memory is top row first
            for x in 0..<w {
                let i = (row * w + x) * 4
                let p = CGPoint(x: Double(x) + 0.5, y: y)
                let a = along(p), c = across(p)
                if a > wristCut, a <= farEnd, c >= sideMin, c <= sideMax,
                   a > farEnd - 2 || c < sideMin + 2 || c > sideMax - 2 {
                    band += 1
                    if pixels[i + 3] > 128 { bandOpaque += 1 }
                }
                guard pixels[i + 3] != 0 else { continue }
                var keep = min(1, max(0, (a - wristCut) / soft + 0.5))
                if a > farEnd || c < sideMin || c > sideMax { keep = 0 }
                if keep < 1 {
                    for k in 0..<4 { pixels[i + k] = UInt8(Double(pixels[i + k]) * keep) }
                }
            }
        }

        guard band == 0 || Double(bandOpaque) <= maxBandShare * Double(band) else { return nil }

        // Vision's mask is the whole person, so clothing touching the hand
        // (a sleeve, the shirt behind it) and gaps between the fingers come
        // along. Keep only what is hand-shaped and skin-coloured.
        refine(&pixels, width: w, height: h, joints: px, palm: palm)

        // Keep only what's joined to the hand: seeds on the knuckles and the
        // middle of the palm (fingertips sit right on the edge).
        let seeds = (HandGuide.Joint.knuckles + [.middlePIP, .ringPIP, .indexPIP]).compactMap(px)
            + [CGPoint(x: (wrist.x + knuckle.x) / 2, y: (wrist.y + knuckle.y) / 2)]
        let seedIndices = seeds.compactMap { p -> Int? in
            let x = Int(p.x), row = h - 1 - Int(p.y)
            guard x >= 0, x < w, row >= 0, row < h, pixels[(row * w + x) * 4 + 3] > 40 else { return nil }
            return row * w + x
        }
        // Too few seeds on the subject: Vision's mask missed the hand.
        guard seedIndices.count * 3 >= seeds.count * 2 else { return nil }
        keepComponents(&pixels, width: w, height: h, from: seedIndices)

        guard let masked = image(pixels, width: w, height: h),
              let cropped = PetCutout.cropToOpaque(masked, threshold: 8) else { return nil }
        // A sane hand is a good part of its own box: a sliver means the mask
        // caught an edge, not the hand.
        let hand = joints.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let opaque = opaqueCount(pixels)
        guard hand.width * hand.height > 0, Double(opaque) > 0.3 * Double(hand.width * hand.height) else {
            return nil
        }
        // Fingers point along d; turn d to straight down.
        let angle = -Double.pi / 2 - atan2(Double(d.y), Double(d.x))
        guard let turned = rotated(cropped, by: angle) else { return nil }
        return PetCutout.cropToOpaque(turned, threshold: 8)
    }

    // MARK: Refining

    /// The bones Vision's joints outline: each finger and the thumb as a
    /// chain from its base, the palm fanning out from the wrist.
    static let bones: [[HandGuide.Joint]] = [
        [.wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip],
        [.wrist, .indexMCP, .indexPIP, .indexDIP, .indexTip],
        [.wrist, .middleMCP, .middlePIP, .middleDIP, .middleTip],
        [.wrist, .ringMCP, .ringPIP, .ringDIP, .ringTip],
        [.wrist, .littleMCP, .littlePIP, .littleDIP, .littleTip],
    ]

    /// Fades out everything in `pixels` (premultiplied RGBA, top row first,
    /// the photo's framing) that isn't the hand: pixels far from every bone
    /// and outside the palm, and pixels near the rim whose colour is far
    /// from the skin sampled along the bones. `joints` gives a joint's pixel position (y
    /// up); `palm` is the wrist → middle knuckle length in pixels.
    static func refine(_ pixels: inout [UInt8], width w: Int, height h: Int,
                       joints px: (HandGuide.Joint) -> CGPoint?, palm: Double) {
        // Segments along each chain, skipping joints Vision wasn't sure of.
        var segments: [(CGPoint, CGPoint)] = []
        for chain in bones {
            let points = chain.compactMap(px)
            for (a, b) in zip(points, points.dropFirst()) { segments.append((a, b)) }
        }
        guard segments.count >= 6 else { return }
        let palmShape = palmPolygon(px, palm: palm)
        let reach = 0.2 * palm          // half a finger's width, and some
        let soft = max(2, 0.04 * palm)   // px of feathering on that edge
        let core = 0.08 * palm           // this close to a bone is the hand, whatever its colour

        // How far a point is from the hand's shape: 0 inside the palm or on
        // a bone, growing outwards.
        func outside(_ p: CGPoint) -> Double {
            if let palmShape, contains(palmShape, p) { return 0 }
            var best = Double.infinity
            for (a, b) in segments { best = min(best, distance(p, a, b)) }
            if let palmShape { best = min(best, polygonDistance(palmShape, p)) }
            return best
        }

        // Skin colour: chroma sampled along the bones, where the hand is
        // for sure, as the median and the spread about it.
        var cbs: [Double] = [], crs: [Double] = []
        for (a, b) in segments {
            for k in stride(from: 0.25, through: 0.75, by: 0.25) {
                let p = CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
                let x = Int(p.x), row = h - 1 - Int(p.y)
                guard x >= 0, x < w, row >= 0, row < h else { continue }
                let i = (row * w + x) * 4
                guard pixels[i + 3] > 200 else { continue }
                let c = chroma(pixels, i)
                cbs.append(c.cb)
                crs.append(c.cr)
            }
        }
        let skin: (cb: Double, cr: Double, tolerance: Double)? = {
            guard cbs.count >= 8 else { return nil }
            let cb = median(cbs), cr = median(crs)
            let spread = median(zip(cbs, crs).map { hypot($0 - cb, $1 - cr) })
            // A spread this wide means the samples aren't one skin tone
            // (odd lighting, gloves): don't judge by colour at all.
            guard spread < 20 else { return nil }
            return (cb, cr, max(14, 4 * spread))
        }()

        for row in 0..<h {
            let y = Double(h - 1 - row) + 0.5
            for x in 0..<w {
                let i = (row * w + x) * 4
                guard pixels[i + 3] != 0 else { continue }
                let d = outside(CGPoint(x: Double(x) + 0.5, y: y))
                var keep = min(1, max(0, (reach - d) / soft + 0.5))
                // Colour only judges the rim, where clothing meets the hand;
                // the palm and the middle of the fingers are the hand for
                // sure, creases and shadows included.
                if keep > 0, d > core, let skin {
                    let c = chroma(pixels, i)
                    let off = hypot(c.cb - skin.cb, c.cr - skin.cr)
                    keep *= min(1, max(0, (skin.tolerance * 1.5 - off) / (skin.tolerance * 0.5)))
                }
                if keep < 1 {
                    for k in 0..<4 { pixels[i + k] = UInt8(Double(pixels[i + k]) * keep) }
                }
            }
        }
    }

    /// The palm: the wrist, widened to about the hand's width, out to the
    /// knuckles (a little past the outer two) and the base of the thumb.
    static func palmPolygon(_ px: (HandGuide.Joint) -> CGPoint?, palm: Double) -> [CGPoint]? {
        guard let wrist = px(.wrist), let index = px(.indexMCP), let little = px(.littleMCP) else { return nil }
        let span = hypot(index.x - little.x, index.y - little.y)
        guard span > 1 else { return nil }
        let u = CGPoint(x: (index.x - little.x) / span, y: (index.y - little.y) / span)
        let half = 0.45 * span, past = 0.12 * span
        var shape = [CGPoint(x: wrist.x - u.x * half, y: wrist.y - u.y * half),
                     CGPoint(x: little.x - u.x * past, y: little.y - u.y * past)]
        shape += [.ringMCP, .middleMCP].compactMap(px).sorted {
            ($0.x - little.x) * u.x + ($0.y - little.y) * u.y < ($1.x - little.x) * u.x + ($1.y - little.y) * u.y
        }
        shape.append(CGPoint(x: index.x + u.x * past, y: index.y + u.y * past))
        if let thumb = px(.thumbCMC) { shape.append(thumb) }
        shape.append(CGPoint(x: wrist.x + u.x * half, y: wrist.y + u.y * half))
        return shape
    }

    /// Point-in-polygon by ray casting.
    static func contains(_ polygon: [CGPoint], _ p: CGPoint) -> Bool {
        var inside = false
        var j = polygon.count - 1
        for i in 0..<polygon.count {
            let a = polygon[i], b = polygon[j]
            if (a.y > p.y) != (b.y > p.y),
               p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func polygonDistance(_ polygon: [CGPoint], _ p: CGPoint) -> Double {
        var best = Double.infinity
        for (a, b) in zip(polygon, polygon.dropFirst() + [polygon[0]]) { best = min(best, distance(p, a, b)) }
        return best
    }

    /// From `p` to the segment `a`–`b`.
    static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        let t = len2 == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    /// The pixel's colour without its brightness (YCbCr's Cb and Cr), so
    /// shadow and highlight on the skin read the same.
    static func chroma(_ pixels: [UInt8], _ i: Int) -> (cb: Double, cr: Double) {
        let a = Double(max(1, pixels[i + 3])) / 255
        let r = Double(pixels[i]) / a, g = Double(pixels[i + 1]) / a, b = Double(pixels[i + 2]) / a
        return (128 - 0.168736 * r - 0.331264 * g + 0.5 * b,
                128 + 0.5 * r - 0.418688 * g - 0.081312 * b)
    }

    static func median(_ xs: [Double]) -> Double {
        let sorted = xs.sorted()
        return sorted[sorted.count / 2]
    }

    /// Clears every pixel not 8-connected (through alpha > 40) to a seed.
    static func keepComponents(_ pixels: inout [UInt8], width w: Int, height h: Int, from seeds: [Int]) {
        var seen = [Bool](repeating: false, count: w * h)
        var stack = seeds
        for s in seeds { seen[s] = true }
        while let i = stack.popLast() {
            let x = i % w, y = i / w
            for dy in -1...1 {
                for dx in -1...1 where dx != 0 || dy != 0 {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                    let j = ny * w + nx
                    guard !seen[j], pixels[j * 4 + 3] > 40 else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
        }
        // Keep the soft fringe next to kept pixels too, so the edge stays smooth.
        for i in 0..<(w * h) where !seen[i] && pixels[i * 4 + 3] != 0 {
            let x = i % w, y = i / w
            var touches = false
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                if nx >= 0, nx < w, ny >= 0, ny < h, seen[ny * w + nx], pixels[(ny * w + nx) * 4 + 3] > 40 {
                    touches = true
                    break
                }
            }
            if !touches { for k in 0..<4 { pixels[i * 4 + k] = 0 } }
        }
    }

    // MARK: Pixels

    /// Premultiplied RGBA, top row first.
    static func rgba(_ image: CGImage) -> [UInt8]? {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? pixels : nil
    }

    static func image(_ pixels: [UInt8], width w: Int, height h: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func opaqueCount(_ pixels: [UInt8]) -> Int {
        var count = 0
        var i = 3
        while i < pixels.count {
            if pixels[i] > 128 { count += 1 }
            i += 4
        }
        return count
    }

    /// `image` turned `angle` radians anticlockwise (y up), on a canvas
    /// just big enough to hold it.
    static func rotated(_ image: CGImage, by angle: Double) -> CGImage? {
        let w = Double(image.width), h = Double(image.height)
        let c = abs(cos(angle)), s = abs(sin(angle))
        let outW = Int((w * c + h * s).rounded(.up)), outH = Int((w * s + h * c).rounded(.up))
        guard let ctx = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.translateBy(x: Double(outW) / 2, y: Double(outH) / 2)
        ctx.rotate(by: angle)
        ctx.draw(image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        return ctx.makeImage()
    }

    /// `image` flipped left to right.
    public static func flipped(_ image: CGImage) -> CGImage {
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.translateBy(x: Double(w), y: 0)
        ctx.scaleBy(x: -1, y: 1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? image
    }
}
