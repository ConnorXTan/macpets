import CoreGraphics
import XCTest
@testable import PetKit

final class PetPlacementTests: XCTestCase {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let cat = CGSize(width: 90, height: 100)

    /// Every frame the animator can draw stays inside the border.
    func testBorderHoldsEveryPose() {
        let size = CGSize(width: 220, height: 160)
        let feet = CGPoint(x: 500, y: 300)
        let border = PetPlacement.border(feet: feet, size: size)
        for activity in [Mood.Activity.awake, .petted, .glowing, .sleepy] {
            for gloom in [0.0, 0.5, 1.0] {
                for step in 0..<4000 {
                    let t = 1000 + Double(step) * 0.013
                    let pose = PetAnimator.pose(activity, time: t, since: 1000, gloom: gloom)
                    for corner in Self.corners(of: size, pose: pose, feet: feet) {
                        XCTAssertTrue(border.insetBy(dx: -0.001, dy: -0.001).contains(corner),
                                      "\(activity) gloom \(gloom) t \(t) reaches \(corner) outside \(border)")
                    }
                }
            }
        }
    }

    func testClampKeepsTheBorderOnScreen() {
        for feet in [CGPoint(x: -500, y: -500), CGPoint(x: 5000, y: 5000),
                     CGPoint(x: 0, y: 500), CGPoint(x: 1512, y: 982), CGPoint(x: 700, y: 0)] {
            let clamped = PetPlacement.clamp(feet: feet, size: cat, within: screen)
            XCTAssertTrue(screen.insetBy(dx: -0.001, dy: -0.001).contains(PetPlacement.border(feet: clamped, size: cat)), "\(feet) → \(clamped)")
        }
    }

    func testClampLeavesAPetAlreadyOnScreen() {
        let feet = CGPoint(x: 700, y: 400)
        XCTAssertEqual(PetPlacement.clamp(feet: feet, size: cat, within: screen), feet)
    }

    /// A pet in the corner that grows is pushed back in, not cut off.
    func testGrowingInTheCornerStaysOnScreen() {
        let small = CGSize(width: 54, height: 60)
        let big = CGSize(width: 144, height: 160)
        let corner = PetPlacement.clamp(feet: CGPoint(x: 5000, y: 5000), size: small, within: screen)
        XCTAssertFalse(screen.contains(PetPlacement.border(feet: corner, size: big)))
        let moved = PetPlacement.clamp(feet: corner, size: big, within: screen)
        XCTAssertTrue(screen.insetBy(dx: -0.001, dy: -0.001).contains(PetPlacement.border(feet: moved, size: big)))
    }

    func testScreenIsTheOneHoldingThePet() {
        let right = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        XCTAssertEqual(PetPlacement.screen(for: CGPoint(x: 2000, y: 200), size: cat, among: [screen, right]), right)
        XCTAssertEqual(PetPlacement.screen(for: CGPoint(x: 300, y: 200), size: cat, among: [screen, right]), screen)
        XCTAssertNil(PetPlacement.screen(for: CGPoint(x: -3000, y: 200), size: cat, among: [screen, right]))
    }

    /// The picture's corners as the view draws them: scaled and tilted about
    /// the feet (clockwise, y up), then lifted.
    static func corners(of size: CGSize, pose: PetPose, feet: CGPoint) -> [CGPoint] {
        let a = -pose.rotation * .pi / 180
        return [(-0.5, 0.0), (0.5, 0.0), (-0.5, 1.0), (0.5, 1.0)].map { u, v in
            let x = u * size.width * pose.scaleX, y = v * size.height * pose.scaleY
            return CGPoint(x: feet.x + x * cos(a) - y * sin(a),
                           y: feet.y + pose.lift + x * sin(a) + y * cos(a))
        }
    }
}
