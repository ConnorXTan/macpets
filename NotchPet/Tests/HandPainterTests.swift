import XCTest
@testable import PetKit

final class HandPainterTests: XCTestCase {
    /// Alpha of every pixel, top row first.
    func alpha(_ image: CGImage) throws -> [UInt8] {
        let pixels = try XCTUnwrap(HandCutout.rgba(image))
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }

    func testPaintsACuppedHandAroundThePalm() throws {
        let image = HandPainter.render(.standard, height: 256)
        XCTAssertEqual(image.width, 256)
        XCTAssertEqual(image.height, 256)
        let a = try alpha(image)
        let w = image.width
        func at(_ x: Double, _ y: Double) -> UInt8 { a[Int(y * 255) * w + Int(x * 255)] }

        // Solid hand just above the palm's contact point, and over the
        // knuckles to its right.
        let c = HandPainter.contact
        XCTAssertGreaterThan(at(c.x, c.y - 0.06), 200, "the palm")
        XCTAssertGreaterThan(at(c.x + 0.12, c.y - 0.1), 200, "the back of the hand")
        // The fingers curl down the far side of the head, below the palm.
        XCTAssertGreaterThan(at(0.80, 0.62), 200, "the curled fingers")
        // Clear where the pet's head is (under the palm, to the left of the
        // fingers), and the forearm fades out before the top-left corner.
        XCTAssertLessThan(at(c.x - 0.05, c.y + 0.12), 20, "room for the head")
        XCTAssertEqual(at(0.02, 0.02), 0, "the forearm has faded out")
        XCTAssertEqual(at(0.02, 0.98), 0)
        XCTAssertEqual(at(0.98, 0.02), 0)
    }

    func testPressStagesShareAFrameAndWrapFurther() throws {
        let stages = HandPainter.stages(.standard, height: 160)
        XCTAssertEqual(stages.count, HandPainter.stageCount)
        for stage in stages {
            XCTAssertEqual(stage.width, 160)
            XCTAssertEqual(stage.height, 160)
        }
        // Pressing wraps the fingers further round, so the hand reaches lower.
        func lowest(_ image: CGImage) throws -> Int {
            let a = try alpha(image)
            return (0..<image.height).last { y in (0..<image.width).contains { a[y * image.width + $0] > 128 } } ?? 0
        }
        XCTAssertGreaterThan(try lowest(stages.last!), try lowest(stages.first!))
        XCTAssertEqual(HandCutout.rgba(stages.last!), HandCutout.rgba(HandPainter.render(.standard, height: 160, curl: 1)))
    }

    func testIsDeterministicAndSurvivesAbsurdProfiles() {
        let a = HandPainter.render(.standard, height: 96), b = HandPainter.render(.standard, height: 96)
        XCTAssertEqual(HandCutout.rgba(a), HandCutout.rgba(b))
        var odd = HandProfile.standard
        odd.palmWidth = .nan
        odd.middle.phalanges = [9, 9, 9]
        odd.thumb.angle = -80
        odd.skin = .init(red: 2, green: -1, blue: .nan)
        let image = HandPainter.render(odd, height: 96)
        XCTAssertEqual(image.height, 96)
        XCTAssertEqual(image.width, 96)
    }

    func testTakesTheSkinToneFromTheProfile() throws {
        func palm(_ skin: HandProfile.Colour) throws -> (r: UInt8, g: UInt8, b: UInt8) {
            var profile = HandProfile.standard
            profile.skin = skin
            let image = HandPainter.render(profile.clamped(), height: 256)
            let p = try XCTUnwrap(HandCutout.rgba(image))
            let c = HandPainter.contact
            let i = (Int((c.y - 0.06) * 255) * 256 + Int(c.x * 255)) * 4
            return (p[i], p[i + 1], p[i + 2])
        }
        let fair = try palm(.init(red: 0.95, green: 0.80, blue: 0.72))
        let deep = try palm(.init(red: 0.40, green: 0.27, blue: 0.20))
        XCTAssertGreaterThan(Int(fair.r) + Int(fair.g) + Int(fair.b), Int(deep.r) + Int(deep.g) + Int(deep.b) + 120)
        XCTAssertGreaterThan(deep.r, deep.b, "still warm")
    }

    func testNailsStayWarmFromLightToDeepSkin() {
        let skins: [HandProfile.Colour] = [
            .init(red: 0.96, green: 0.82, blue: 0.74), .init(red: 0.87, green: 0.68, blue: 0.56),
            .init(red: 0.62, green: 0.43, blue: 0.31), .init(red: 0.45, green: 0.30, blue: 0.22),
            .init(red: 0.30, green: 0.19, blue: 0.14),
        ]
        for skin in skins {
            let lab = Lab(HandProfile.plausibleSkin(skin))
            let tones = HandPainter.nailTones(lab)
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
