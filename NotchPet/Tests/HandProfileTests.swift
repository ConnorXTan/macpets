import XCTest
@testable import PetKit

final class HandProfileTests: XCTestCase {
    typealias Joint = HandGuide.Joint

    /// In the canvas's own colour space, so the pixels are exactly this.
    static let skin = CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [0.80, 0.60, 0.50, 1])!

    /// A flat drawn right hand, back to the camera and fingers up (so its
    /// thumb is on the image's left), on a transparent 400x360 canvas: a
    /// 90-wide palm 100 tall from the wrist at (200, 60), four fingers 20
    /// wide with known bones, and a thumb. Returns the picture and the pose
    /// Vision would report for it.
    static func drawnHand() throws -> (CGImage, HandGuide.Pose) {
        let w = 400.0, h = 360.0
        let ctx = try XCTUnwrap(CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(skin)
        ctx.fill(CGRect(x: 166, y: 60, width: 90, height: 100))          // palm
        // The wrist straight below the middle knuckle.
        var joints: [Joint: CGPoint] = [.wrist: CGPoint(x: 200, y: 60)]
        // Index, middle, ring, little: x, knuckle y, bones.
        let fingers: [(Double, Double, [Double], [Joint])] = [
            (178, 156, [40, 24, 20], [.indexMCP, .indexPIP, .indexDIP, .indexTip]),
            (200, 160, [45, 28, 21], [.middleMCP, .middlePIP, .middleDIP, .middleTip]),
            (222, 156, [42, 27, 21], [.ringMCP, .ringPIP, .ringDIP, .ringTip]),
            (244, 148, [33, 20, 18], [.littleMCP, .littlePIP, .littleDIP, .littleTip]),
        ]
        for (x, y0, bones, names) in fingers {
            var y = y0
            joints[names[0]] = CGPoint(x: x, y: y)
            for (bone, name) in zip(bones, names.dropFirst()) {
                y += bone
                joints[name] = CGPoint(x: x, y: y)
            }
            ctx.fill(CGRect(x: x - 10, y: y0 - 4, width: 20, height: y - y0 + 4))
        }
        let thumb = [CGPoint(x: 178, y: 80), CGPoint(x: 150, y: 118), CGPoint(x: 136, y: 146), CGPoint(x: 126, y: 170)]
        for (a, b) in zip(thumb, thumb.dropFirst()) {
            ctx.setLineWidth(22)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(skin)
            ctx.strokeLineSegments(between: [a, b])
        }
        for (joint, p) in zip([Joint.thumbCMC, .thumbMP, .thumbIP, .thumbTip], thumb) { joints[joint] = p }
        let image = try XCTUnwrap(ctx.makeImage())
        return (image, HandGuide.Pose(joints: joints.mapValues { CGPoint(x: $0.x / w, y: $0.y / h) }, aspect: w / h))
    }

    func testMeasuresADrawnHand() throws {
        let (image, pose) = try Self.drawnHand()
        let p = HandProfile.measure(pose, in: image, lifted: image)
        XCTAssertEqual(p.side, .right, "thumb on the image's left, back to the camera")
        XCTAssertEqual(p.palmLength, 100, accuracy: 0.5)
        for (measured, expected) in zip(p.middle.phalanges, [0.45, 0.28, 0.21]) {
            XCTAssertEqual(measured, expected, accuracy: 0.01)
        }
        for (measured, expected) in zip(p.little.phalanges, [0.33, 0.20, 0.18]) {
            XCTAssertEqual(measured, expected, accuracy: 0.01)
        }
        XCTAssertEqual(p.index.knuckle, 0.96, accuracy: 0.01)
        XCTAssertEqual(p.little.knuckle, 0.88, accuracy: 0.01)
        // Fingers 20 wide, measured across the mask.
        for finger in p.fingers { XCTAssertEqual(finger.width, 0.20, accuracy: 0.02) }
        XCTAssertEqual(p.palmWidth, 0.90, accuracy: 0.03)
        // The thumb: base on the palm, leaning out about 30°.
        XCTAssertEqual(p.thumb.along, 0.20, accuracy: 0.01)
        XCTAssertEqual(p.thumb.out, 0.22, accuracy: 0.01)
        XCTAssertEqual(p.thumb.angle, 31.7, accuracy: 1)
        XCTAssertEqual(p.thumb.width, 0.22, accuracy: 0.03)
        // The skin is the colour it was drawn in.
        XCTAssertEqual(p.skin.red, 0.80, accuracy: 0.02)
        XCTAssertEqual(p.skin.green, 0.60, accuracy: 0.02)
        XCTAssertEqual(p.skin.blue, 0.50, accuracy: 0.02)
        XCTAssertLessThan(p.shadow.red, p.skin.red)
        XCTAssertGreaterThan(p.highlight.green, p.skin.green)
    }

    func testMirroredPhotoIsTheOtherHand() throws {
        let (image, pose) = try Self.drawnHand()
        XCTAssertEqual(HandProfile.measure(pose.mirrored(), in: image, lifted: nil).side, .left)
    }

    func testWithoutAMaskWidthsFallBack() throws {
        let (image, pose) = try Self.drawnHand()
        let p = HandProfile.measure(pose, in: image, lifted: nil)
        XCTAssertEqual(p.index.width, HandProfile.standard.index.width)
        XCTAssertEqual(p.middle.phalanges[0], 0.45, accuracy: 0.01, "bones still come from the joints")
    }

    func testClampsAbsurdMeasurements() {
        var p = HandProfile.standard
        p.side = .left
        p.skin = HandProfile.Colour(red: 0, green: 0.2, blue: 1)   // blue
        p.palmWidth = 0
        p.index = HandProfile.Finger(knuckle: 3, phalanges: [5, -1, .nan], width: 10)
        p.little = HandProfile.Finger(knuckle: -1, phalanges: [], width: .infinity)
        p.thumb = HandProfile.Thumb(along: -2, out: 9, angle: 170, phalanges: [0, 0, 0], width: 0)
        let c = p.clamped()
        let s = HandProfile.standard
        XCTAssertEqual(c.side, .left)
        XCTAssertEqual(c.palmWidth, 0.80)
        XCTAssertEqual(c.index.phalanges, [s.index.phalanges[0] * 1.6, s.index.phalanges[1] * 0.6,
                                           s.index.phalanges[2]])
        XCTAssertEqual(c.index.width, s.index.width * 1.6, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(c.index.knuckle, 1.1, "Vision's index knuckle can sit past the middle one")
        XCTAssertEqual(c.little.phalanges, s.little.phalanges, "missing bones are the standard's")
        XCTAssertEqual(c.little.width, s.little.width, "infinity is not a width")
        XCTAssertEqual(c.thumb.angle, 50)
        XCTAssertEqual(c.thumb.along, 0.10)
        XCTAssertEqual(c.thumb.out, 0.60)
        // Blue is not skin: pulled to a warm hue, and the tones follow it.
        let lab = Lab(c.skin)
        let hue = atan2(lab.b, lab.a) * 180 / .pi
        XCTAssert((29...73).contains(hue), "hue \(hue)")
        XCTAssertGreaterThan(c.skin.red, c.skin.blue)
        XCTAssertEqual(c.shadow, HandProfile.tones(for: c.skin).shadow)
        // Clamping again changes nothing (but for rounding in the colour).
        let again = c.clamped()
        XCTAssertEqual(again.fingers, c.fingers)
        XCTAssertEqual(again.thumb, c.thumb)
        XCTAssertEqual(again.skin.red, c.skin.red, accuracy: 1e-6)
    }

    func testCodableRoundTrip() throws {
        let (image, pose) = try Self.drawnHand()
        let profile = HandProfile.measure(pose, in: image, lifted: image)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("profile-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try profile.write(to: url)
        XCTAssertEqual(HandProfile.read(from: url), profile)
        XCTAssertEqual(try JSONDecoder().decode(HandProfile.self, from: JSONEncoder().encode(HandProfile.standard)),
                       .standard)
    }

    func testMeasureFailsCleanlyWithoutAHand() throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 640, height: 360, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
        XCTAssertThrowsError(try HandProfile.measure(try XCTUnwrap(ctx.makeImage()))) { error in
            XCTAssertEqual(error as? HandCutout.Failure, .noHand)
        }
    }
}
