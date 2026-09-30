import XCTest
@testable import PetKit

final class HandCutoutTests: XCTestCase {
    typealias Joint = HandGuide.Joint

    /// A 400x320 transparent picture of a flat "hand" leaning 30° to the
    /// right: a blue sleeve over the forearm, a light skin-toned palm,
    /// darker skin-toned fingers (the same skin, told apart by brightness),
    /// and with `shirt` a white shirt touching the side of the palm. Drawn in a frame
    /// whose y runs up the hand from the wrist at (200, 100); returns the
    /// image and the pose Vision would report for it.
    static func drawnHand(shirt: Bool = false) throws -> (CGImage, HandGuide.Pose) {
        let w = 400.0, h = 320.0
        let wrist = CGPoint(x: 200, y: 100)
        let lean = -30.0 * .pi / 180
        let ctx = try XCTUnwrap(CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.translateBy(x: wrist.x, y: wrist.y)
        ctx.rotate(by: lean)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: -30, y: -150, width: 60, height: 150))    // forearm
        if shirt {
            ctx.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.96, alpha: 1))
            ctx.fill(CGRect(x: 35, y: -10, width: 45, height: 70))   // shirt
        }
        ctx.setFillColor(Self.palmColour)
        ctx.fill(CGRect(x: -35, y: 0, width: 70, height: 70))        // palm
        ctx.setFillColor(Self.fingerColour)
        ctx.fill(CGRect(x: -35, y: 70, width: 70, height: 70))       // fingers
        let image = try XCTUnwrap(ctx.makeImage())

        func at(_ x: Double, _ y: Double) -> CGPoint {
            let gx = wrist.x + x * cos(lean) - y * sin(lean)
            let gy = wrist.y + x * sin(lean) + y * cos(lean)
            return CGPoint(x: gx / w, y: gy / h)
        }
        var joints: [Joint: CGPoint] = [.wrist: at(0, 0)]
        for (i, (mcp, pip, tip)) in [(Joint.indexMCP, Joint.indexPIP, Joint.indexTip),
                                     (.middleMCP, .middlePIP, .middleTip),
                                     (.ringMCP, .ringPIP, .ringTip),
                                     (.littleMCP, .littlePIP, .littleTip)].enumerated() {
            let x = -26 + Double(i) * 17
            joints[mcp] = at(x, 70)
            joints[pip] = at(x, 100)
            joints[tip] = at(x, 135)
        }
        // Middle knuckle straight up the hand from the wrist.
        joints[.middleMCP] = at(0, 70)
        return (image, HandGuide.Pose(joints: joints, aspect: w / h))
    }

    static let palmColour = CGColor(red: 0.94, green: 0.75, blue: 0.63, alpha: 1)
    static let fingerColour = CGColor(red: 0.78, green: 0.59, blue: 0.47, alpha: 1)

    func testCutKeepsTheHandFingertipsDown() throws {
        let (image, pose) = try Self.drawnHand()
        let out = try XCTUnwrap(HandCutout.cut(image, pose: pose))
        // Upright now: 70 wide, the hand's 140 plus a sliver of wrist tall.
        XCTAssertEqual(Double(out.width), 70, accuracy: 4)
        // The hand's 140, plus at most the sliver kept past the wrist (the
        // skin check usually takes that too, since it's sleeve).
        XCTAssert((135...(140 + 0.12 * 70 + 5)).contains(Double(out.height)), "height \(out.height)")

        let pixels = try XCTUnwrap(HandCutout.rgba(out))
        var red = [Double](), green = [Double](), blue = [Double]()
        for y in 0..<out.height {
            for x in 0..<out.width {
                let i = (y * out.width + x) * 4
                guard pixels[i + 3] > 200 else { continue }
                let (r, g, b) = (pixels[i], pixels[i + 1], pixels[i + 2])
                let row = Double(y) / Double(out.height)   // 0 top, 1 bottom
                if r > 225, g > 175, b > 145 { red.append(row) }                      // palm
                if (185...212).contains(r), (135...165).contains(g) { green.append(row) } // fingers
                if b > 200, r < 60, g < 60 { blue.append(row) }                       // sleeve
            }
        }
        let mean = { (xs: [Double]) in xs.reduce(0, +) / Double(max(1, xs.count)) }
        XCTAssertGreaterThan(mean(green), 0.6, "fingers at the bottom")
        XCTAssertLessThan(mean(red), mean(green), "palm above them")
        // The forearm is gone but for the sliver kept past the wrist, at the top.
        XCTAssertLessThan(Double(blue.count), 0.12 * Double(red.count + green.count))
        XCTAssertLessThan(blue.max() ?? 0, 0.12)
    }

    func testCutDropsWhatIsNotJoinedToTheHand() throws {
        // Add a blob just beside the fingers, inside the clip lines but not
        // touching the hand (a stray bit of the room the mask kept).
        let (hand, pose) = try Self.drawnHand()
        let ctx = try XCTUnwrap(CGContext(data: nil, width: hand.width, height: hand.height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(hand, in: CGRect(x: 0, y: 0, width: hand.width, height: hand.height))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 0, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 284, y: 159, width: 10, height: 10))
        let out = try XCTUnwrap(HandCutout.cut(try XCTUnwrap(ctx.makeImage()), pose: pose))
        XCTAssertEqual(Double(out.width), 70, accuracy: 4, "the blob was dropped")
    }

    func testCutDropsClothingTouchingTheHand() throws {
        // Vision lifts the whole person, so a shirt touching the palm comes
        // along joined to the hand; it's not hand-shaped or skin-coloured.
        let (hand, pose) = try Self.drawnHand(shirt: true)
        let out = try XCTUnwrap(HandCutout.cut(hand, pose: pose))
        XCTAssertEqual(Double(out.width), 70, accuracy: 6, "the shirt was dropped")
        let pixels = try XCTUnwrap(HandCutout.rgba(out))
        var white = 0
        for i in stride(from: 0, to: pixels.count, by: 4)
        where pixels[i + 3] > 128 && pixels[i] > 235 && pixels[i + 1] > 235 && pixels[i + 2] > 235 {
            white += 1
        }
        XCTAssertLessThan(white, 20)
    }

    func testCutRefusesASubjectThatRunsPastTheHand() throws {
        // The whole frame opaque: the hand couldn't be told from the room.
        let (_, pose) = try Self.drawnHand()
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 400, height: 320, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.8, green: 0.6, blue: 0.5, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 320))
        XCTAssertNil(HandCutout.cut(try XCTUnwrap(ctx.makeImage()), pose: pose))
        // Nor is an empty mask a hand.
        let empty = try XCTUnwrap(CGContext(data: nil, width: 400, height: 320, bitsPerComponent: 8,
                                            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        XCTAssertNil(HandCutout.cut(empty, pose: pose))
    }

    func testMakeFailsCleanlyWithoutAHand() throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 640, height: 360, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
        XCTAssertThrowsError(try HandCutout.make(from: try XCTUnwrap(ctx.makeImage()))) { error in
            XCTAssertEqual(error as? HandCutout.Failure, .noHand)
        }
    }

    func testFlippedAndMirroredAgree() throws {
        let (image, pose) = try Self.drawnHand()
        let flipped = HandCutout.flipped(image)
        XCTAssertEqual(flipped.width, image.width)
        let a = try XCTUnwrap(HandCutout.cut(image, pose: pose))
        let b = try XCTUnwrap(HandCutout.cut(flipped, pose: pose.mirrored()))
        XCTAssertEqual(Double(a.width), Double(b.width), accuracy: 2)
        XCTAssertEqual(Double(a.height), Double(b.height), accuracy: 2)
    }
}
