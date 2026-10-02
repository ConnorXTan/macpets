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

    /// The highest row where all four fingers are apart: the bottom of
    /// the webs between them.
    func webRow(_ a: [UInt8], width w: Int, height h: Int) -> Int {
        for y in 0..<h {
            var runs = 0, inside = false
            for x in 0..<w {
                let on = a[y * w + x] > 128
                if on && !inside { runs += 1 }
                inside = on
            }
            if runs >= 4 { return y }
        }
        return h
    }

    func testCurlStagesShareAFrameWithTheTipsDown() throws {
        let stages = HandPainter.stages(.standard, height: 160)
        XCTAssertEqual(stages.count, HandPainter.stageCount)
        let w = stages[0].width, h = stages[0].height
        var fingers: [Int] = [], contact: [Double] = []
        for image in stages {
            XCTAssertEqual(image.width, w, "every stage the same size, so they can be swapped")
            XCTAssertEqual(image.height, h)
            let a = try alpha(image)
            // The lowest fingertip on the bottom edge, at every curl.
            // Types spelled out: older compilers pick a deprecated flatMap here.
            let bottom: [Int] = (h - 5..<h).flatMap { (y: Int) -> [Int] in (0..<w).filter { a[y * w + $0] > 128 } }
            XCTAssertFalse(bottom.isEmpty)
            contact.append(Double(bottom.reduce(0, +)) / Double(bottom.count))
            fingers.append(h - webRow(a, width: w, height: h))
        }
        // Fingers shorten as they curl (foreshortened), and the hand doesn't
        // slide sideways under the contact point.
        XCTAssertLessThan(Double(fingers.last!), 0.92 * Double(fingers.first!), "fingers \(fingers)")
        for (a, b) in zip(fingers, fingers.dropFirst()) { XCTAssertLessThanOrEqual(b, a + 1) }
        XCTAssertLessThan((contact.max()! - contact.min()!) / Double(w), 0.08, "contact \(contact)")
        // A single picture at a curl is that stage.
        XCTAssertEqual(HandCutout.rgba(HandPainter.render(.standard, height: 160, curl: 1)),
                       HandCutout.rgba(stages.last!))
    }

    func testThumbReadsAsAThumbFromTheBack() {
        let shape = HandPainter.proportions(HandProfile.standard.clamped())
        let hand = Anatomy(shape, curl: HandPainter.tileCurl)
        let index = hand.tubes[0], thumb = hand.tubes[4]
        XCTAssertTrue(thumb.isThumb)
        // Clearly thicker than a finger.
        let mid = { (t: Tube) in t.radius(t.arc[1] + 0.5 * (t.arc[2] - t.arc[1])) }
        XCTAssertGreaterThan(mid(thumb), 1.2 * mid(index))
        // Out on its own side, pointing away from the fingers and down.
        let tip = thumb.joints[3], indexTip = index.joints[3]
        XCTAssertGreaterThan(tip.x, index.joints[0].x + 0.15)
        let base = thumb.direction(at: 0)
        XCTAssertGreaterThan(base.x, 0.45, "the long bone leans out")
        XCTAssertGreaterThan(base.y, 0.45, "and down")
        // Shorter than the fingers: it ends past the knuckles, above the tips.
        XCTAssertGreaterThan(tip.y, index.joints[0].y)
        XCTAssertLessThan(tip.y + thumb.cap, indexTip.y)
        // It starts under the back of the hand, near the wrist.
        XCTAssertLessThan(thumb.joints[0].y, 0.35)
        XCTAssertLessThan(abs(thumb.joints[0].x), 0.37 * shape.palmWidth)

        // Wherever Vision put its base, the thumb stays on the palm.
        var low = HandProfile.standard, high = HandProfile.standard
        low.thumb.along = 0.10
        low.thumb.out = 0.20
        high.thumb.along = 0.40
        high.thumb.out = 0.60
        let a = HandPainter.proportions(low.clamped()).thumb, b = HandPainter.proportions(high.clamped()).thumb
        XCTAssertLessThan(abs(a.along - b.along), 0.09)
        XCTAssertLessThan(abs(a.out - b.out), 0.07)
    }

    func testProportionsAreNaturalButPersonal() {
        let natural = HandPainter.natural
        // A photo cropped at the wrist: every length half as long again.
        var cropped = HandProfile.standard
        for k in 0..<4 {
            var f = cropped.fingers[k]
            f.phalanges = f.phalanges.map { $0 * 1.5 }
            switch k {
            case 0: cropped.index = f
            case 1: cropped.middle = f
            case 2: cropped.ring = f
            default: cropped.little = f
            }
        }
        let painted = HandPainter.proportions(cropped.clamped())
        for (p, n) in zip(painted.fingers, natural.fingers) {
            XCTAssertEqual(p.length / n.length, 1, accuracy: 0.08, "a cropped wrist barely stretches the fingers")
        }
        // A long ring finger stays longer than the index.
        var ringy = HandProfile.standard
        ringy.ring.phalanges = ringy.ring.phalanges.map { $0 * 1.15 }
        ringy.index.phalanges = ringy.index.phalanges.map { $0 * 0.9 }
        let p = HandPainter.proportions(ringy.clamped())
        XCTAssertGreaterThan(p.ring.length / p.index.length, natural.ring.length / natural.index.length + 0.05)
        // The standard hand paints as the natural one.
        let s = HandPainter.proportions(HandProfile.standard.clamped())
        for (a, b) in zip(s.fingers, natural.fingers) {
            XCTAssertEqual(a.length, b.length, accuracy: 1e-6)
            XCTAssertEqual(a.width, b.width, accuracy: 1e-6)
        }
    }

    func testNailsStayWarmFromLightToDeepSkin() {
        let skins: [HandProfile.Colour] = [
            .init(red: 0.96, green: 0.82, blue: 0.74), .init(red: 0.87, green: 0.68, blue: 0.56),
            .init(red: 0.62, green: 0.43, blue: 0.31), .init(red: 0.45, green: 0.30, blue: 0.22),
            .init(red: 0.30, green: 0.19, blue: 0.14),
        ]
        for skin in skins {
            let lab = Lab(HandProfile.plausibleSkin(skin))
            let tones = Canvas.nailTones(lab)
            for tone in [tones.bed, tones.moon, tones.tip] {
                let t = Lab(tone)
                let hue = atan2(t.b, t.a) * 180 / .pi
                XCTAssert((30...80).contains(hue), "hue \(hue) for skin L \(lab.l): not pink-violet")
                XCTAssertGreaterThan(t.l, lab.l, "nails are lighter than the skin")
                XCTAssertGreaterThan(tone.red, tone.blue)
            }
        }
    }
}
