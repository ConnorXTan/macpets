import XCTest
@testable import PetKit

final class HandPainterTests: XCTestCase {
    /// Alpha of every pixel, top row first.
    func alpha(_ image: CGImage) throws -> [UInt8] {
        let pixels = try XCTUnwrap(HandCutout.rgba(image))
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }

    func testPaintsATransparentHandFingersDown() throws {
        let image = HandPainter.render(.standard, height: 200)
        XCTAssertEqual(image.height, 200)
        XCTAssert((80...180).contains(image.width), "width \(image.width)")
        let a = try alpha(image)
        let w = image.width, h = image.height
        // Transparent top corners: the wrist fades out, nothing past it.
        XCTAssertEqual(a[0], 0)
        XCTAssertEqual(a[w - 1], 0)
        XCTAssertEqual(a[(h - 1) * w], 0, "bottom-left corner")
        XCTAssertEqual(a[(h - 1) * w + w - 1], 0, "bottom-right corner")
        // The opaque part's centre is in the lower half: fingers point down.
        var sum = 0.0, count = 0.0
        for y in 0..<h { for x in 0..<w where a[y * w + x] > 128 { sum += Double(y); count += 1 } }
        XCTAssertGreaterThan(count, Double(w * h) / 5)
        XCTAssertGreaterThan(sum / count / Double(h), 0.5)
        // Fingertips reach the bottom rows; the top row is fading forearm.
        XCTAssert((0..<w).contains { a[(h - 4) * w + $0] > 200 })
        XCTAssert((0..<w).allSatisfy { a[$0] < 30 })
        // Four fingers: four separate runs across a row below the thumb.
        let row = Int(Double(h) * 0.75)
        var runs = 0, inside = false
        for x in 0..<w {
            let on = a[row * w + x] > 128
            if on && !inside { runs += 1 }
            inside = on
        }
        XCTAssertEqual(runs, 4)
    }

    func testLeftHandIsTheRightHandMirrored() throws {
        var left = HandProfile.standard
        left.side = .left
        let r = HandPainter.render(.standard, height: 160), l = HandPainter.render(left, height: 160)
        XCTAssertEqual(r.width, l.width)
        let ra = try alpha(r), la = try alpha(l)
        let w = r.width
        // Same silhouette flipped left to right (only the light stays put),
        // and clearly not the same silhouette unflipped.
        var mirrored = 0.0, same = 0.0
        for y in 0..<r.height {
            for x in 0..<w {
                mirrored += abs(Double(ra[y * w + x]) - Double(la[y * w + (w - 1 - x)]))
                same += abs(Double(ra[y * w + x]) - Double(la[y * w + x]))
            }
        }
        XCTAssertLessThan(mirrored, same / 10)
    }

    func testIsDeterministicAndSurvivesAbsurdProfiles() {
        let a = HandPainter.render(.standard, height: 96), b = HandPainter.render(.standard, height: 96)
        XCTAssertEqual(HandCutout.rgba(a), HandCutout.rgba(b))
        var odd = HandProfile.standard
        odd.palmWidth = .nan
        odd.middle.phalanges = [9, 9, 9]
        odd.thumb.angle = -80
        let image = HandPainter.render(odd, height: 96)
        XCTAssertEqual(image.height, 96)
        XCTAssertLessThan(image.width, 96)
    }
}
