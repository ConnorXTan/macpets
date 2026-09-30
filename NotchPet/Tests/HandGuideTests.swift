import XCTest
@testable import PetKit

final class HandGuideTests: XCTestCase {
    typealias Joint = HandGuide.Joint
    static let aspect = 16.0 / 9.0

    /// A right hand held up with its back to the camera, fingers up and
    /// together, in the camera's unmirrored frame: the thumb is on the
    /// image's left. Built in frame heights with the wrist at (`x`, `y`)
    /// and the hand `length` long, then normalised.
    static func goodPose(x: Double = 1.25, y: Double = 0.3, length: Double = 0.42,
                         chirality: HandGuide.Chirality? = .right) -> HandGuide.Pose {
        let palm = length / 2
        let fingers: [(Joint, Joint, Joint, Joint, Double, Double)] = [
            (.indexMCP, .indexPIP, .indexDIP, .indexTip, -0.03, 0.95),
            (.middleMCP, .middlePIP, .middleDIP, .middleTip, 0, 1.0),
            (.ringMCP, .ringPIP, .ringDIP, .ringTip, 0.025, 0.95),
            (.littleMCP, .littlePIP, .littleDIP, .littleTip, 0.05, 0.8),
        ]
        var joints: [Joint: CGPoint] = [.wrist: CGPoint(x: x, y: y)]
        for (mcp, pip, dip, tip, dx, reach) in fingers {
            let top = y + palm + (length - palm) * reach
            let fx = x + dx * length / 0.42
            joints[mcp] = CGPoint(x: fx, y: y + palm)
            joints[pip] = CGPoint(x: fx, y: y + palm + (top - y - palm) * 0.45)
            joints[dip] = CGPoint(x: fx, y: y + palm + (top - y - palm) * 0.75)
            joints[tip] = CGPoint(x: fx, y: top)
        }
        let k = length / 0.42
        joints[.thumbCMC] = CGPoint(x: x - 0.05 * k, y: y + 0.06 * k)
        joints[.thumbMP] = CGPoint(x: x - 0.08 * k, y: y + 0.12 * k)
        joints[.thumbIP] = CGPoint(x: x - 0.095 * k, y: y + 0.17 * k)
        joints[.thumbTip] = CGPoint(x: x - 0.10 * k, y: y + 0.21 * k)
        return HandGuide.Pose(joints: joints.mapValues { CGPoint(x: $0.x / aspect, y: $0.y) },
                              chirality: chirality, aspect: aspect)
    }

    /// `pose` with every joint moved by `f`, working in frame heights.
    static func map(_ pose: HandGuide.Pose, _ f: (Joint, CGPoint) -> CGPoint) -> HandGuide.Pose {
        var copy = pose
        for (joint, p) in pose.joints {
            let q = f(joint, CGPoint(x: p.x * aspect, y: p.y))
            copy.joints[joint] = CGPoint(x: q.x / aspect, y: q.y)
        }
        return copy
    }

    func testAGoodPoseIsReady() {
        let pose = Self.goodPose()
        XCTAssertEqual(HandGuide.advise(pose), .ready)
        XCTAssertEqual(HandGuide.advise(pose, previous: pose), .ready)
        XCTAssertEqual(pose.length ?? 0, 0.42, accuracy: 1e-9)
    }

    func testNoHand() {
        XCTAssertEqual(HandGuide.advise(nil), .noHand)
        // A handful of joints isn't a hand.
        var few = Self.goodPose()
        few.joints = few.joints.filter { [.wrist, .middleMCP, .middleTip].contains($0.key) }
        XCTAssertEqual(HandGuide.advise(few), .noHand)
        // Nor are joints Vision doesn't believe in.
        var doubtful = Self.goodPose()
        for joint in Joint.allCases { doubtful.confidences[joint] = 0.1 }
        XCTAssertEqual(HandGuide.advise(doubtful), .noHand)
    }

    func testSize() {
        XCTAssertEqual(HandGuide.advise(Self.goodPose(length: 0.2)), .moveCloser)
        XCTAssertEqual(HandGuide.advise(Self.goodPose(y: 0.1, length: 0.7)), .moveBack)
        XCTAssertEqual(HandGuide.advise(Self.goodPose(length: 0.33)), .ready)
        XCTAssertEqual(HandGuide.advise(Self.goodPose(y: 0.2, length: 0.5)), .ready)
    }

    func testOffCentre() {
        // Fingertips off the top of the frame.
        XCTAssertEqual(HandGuide.advise(Self.goodPose(y: 0.6)), .centre)
        // Off the right-hand edge.
        XCTAssertEqual(HandGuide.advise(Self.goodPose(x: 1.76)), .centre)
        // Wrist too near the bottom to cut below it.
        XCTAssertEqual(HandGuide.advise(Self.goodPose(y: 0.04)), .centre)
        // A missing fingertip is an incomplete hand, not no hand.
        var cut = Self.goodPose()
        cut.joints[.middleTip] = nil
        XCTAssertEqual(HandGuide.advise(cut), .centre)
        // But off to one side (beside the face) is fine.
        XCTAssertEqual(HandGuide.advise(Self.goodPose(x: 0.35)), .ready)
    }

    func testFingersSpread() {
        let wrist = Self.goodPose().joints[.wrist]!.x * Self.aspect
        let spread = Self.map(Self.goodPose()) { joint, p in
            // Fan the fingers out from the wrist's line.
            guard [Joint.indexTip, .littleTip, .indexDIP, .littleDIP, .ringTip, .ringDIP].contains(joint) else { return p }
            return CGPoint(x: wrist + (p.x - wrist) * 3.5, y: p.y)
        }
        XCTAssertEqual(HandGuide.advise(spread), .fingersTogether)
    }

    func testFingersDownOrSideways() {
        let pose = Self.goodPose(y: 0.25)
        let c = pose.joints[.middleMCP]!
        let centre = CGPoint(x: c.x * Self.aspect, y: c.y)
        func turned(_ degrees: Double) -> HandGuide.Pose {
            let a = degrees * .pi / 180
            return Self.map(pose) { _, p in
                let dx = p.x - centre.x, dy = p.y - centre.y
                return CGPoint(x: centre.x + dx * cos(a) - dy * sin(a), y: centre.y + dx * sin(a) + dy * cos(a))
            }
        }
        XCTAssertEqual(HandGuide.tilt(turned(180)) ?? 0, 180, accuracy: 1e-6)
        XCTAssertEqual(HandGuide.advise(turned(180)), .fingersUp)
        XCTAssertEqual(HandGuide.advise(turned(90)), .fingersUp)
        XCTAssertEqual(HandGuide.advise(turned(-50)), .fingersUp)
        XCTAssertEqual(HandGuide.advise(turned(20)), .ready, "a slight lean is fine")
    }

    func testCurledFingers() {
        // Fingertips folded back to just past the knuckles (0.25 up the
        // hand), so the hand is still long enough not to ask for "closer".
        let curled = Self.map(Self.goodPose(length: 0.5)) { joint, p in
            guard Joint.tips.contains(joint) || [Joint.indexDIP, .middleDIP, .ringDIP, .littleDIP].contains(joint)
            else { return p }
            return CGPoint(x: p.x, y: 0.3 + 0.25 + 0.08)
        }
        XCTAssertEqual(HandGuide.advise(curled), .openHand)
    }

    func testHandInFrontOfTheFace() {
        let pose = Self.goodPose(x: 0.9)
        let box = pose.bounds!
        XCTAssertEqual(HandGuide.advise(pose, face: box.insetBy(dx: -0.05, dy: 0.05)), .moveAside)
        // A face well to the side doesn't matter.
        let aside = CGRect(x: box.maxX + 0.05, y: box.minY, width: 0.2, height: 0.3)
        XCTAssertEqual(HandGuide.advise(pose, face: aside), .ready)
    }

    func testMovingHandIsAskedToHold() {
        let now = Self.goodPose()
        let before = Self.map(now) { _, p in CGPoint(x: p.x - 0.08, y: p.y) }
        XCTAssertEqual(HandGuide.advise(now, previous: before), .hold)
        let jitter = Self.map(now) { _, p in CGPoint(x: p.x - 0.005, y: p.y + 0.004) }
        XCTAssertEqual(HandGuide.advise(now, previous: jitter), .ready)
    }

    func testPalmOrBack() {
        // Right hand, thumb on the image's left: the back faces the camera.
        let back = Self.goodPose(chirality: .right)
        XCTAssertEqual(HandGuide.thumbOnLeft(back), true)
        XCTAssertEqual(HandGuide.facesCamera(back), true)
        // The same outline called a left hand is a left palm.
        let palm = Self.goodPose(chirality: .left)
        XCTAssertEqual(HandGuide.facesCamera(palm), false)
        XCTAssertEqual(HandGuide.advise(palm), .ready, "the check is off unless asked for")
        XCTAssertEqual(HandGuide.advise(palm, checksFacing: true), .showBack)
        XCTAssertEqual(HandGuide.advise(back, checksFacing: true), .ready)
        // Mirroring the frame (as the preview does) doesn't change the
        // answer when the chirality flips with it, as it should.
        var mirrored = back.mirrored()
        mirrored.chirality = .left
        XCTAssertEqual(HandGuide.thumbOnLeft(mirrored), false)
        XCTAssertEqual(HandGuide.facesCamera(mirrored), true)
        // No chirality, no verdict.
        XCTAssertNil(HandGuide.facesCamera(Self.goodPose(chirality: nil)))
    }

    func testEveryAdviceHasWords() {
        for advice in HandGuide.Advice.allCases {
            XCTAssertFalse(advice.message.isEmpty)
        }
    }

    // MARK: Shutter

    func testShutterSettlesCountsDownAndFires() {
        var shutter = HandShutter()
        XCTAssertEqual(shutter.update(ready: false, at: 0), .waiting)
        XCTAssertEqual(shutter.update(ready: true, at: 1), .settling)
        XCTAssertEqual(shutter.update(ready: true, at: 1.9), .settling)
        XCTAssertEqual(shutter.update(ready: true, at: 2.0), .countdown(3))
        XCTAssertEqual(shutter.update(ready: true, at: 3.1), .countdown(2))
        XCTAssertEqual(shutter.update(ready: true, at: 4.5), .countdown(1))
        XCTAssertEqual(shutter.update(ready: true, at: 5.0), .fire)
        XCTAssertEqual(shutter.update(ready: true, at: 5.1), .waiting, "fires once")
        shutter.reset()
        XCTAssertEqual(shutter.update(ready: true, at: 10), .settling)
    }

    func testShutterForgivesABlipButNotABreak() {
        var shutter = HandShutter()
        _ = shutter.update(ready: true, at: 0)
        XCTAssertEqual(shutter.update(ready: true, at: 1.5), .countdown(3))
        XCTAssertEqual(shutter.update(ready: false, at: 1.6), .countdown(3), "one bad frame")
        XCTAssertEqual(shutter.update(ready: true, at: 1.7), .countdown(3))
        XCTAssertEqual(shutter.update(ready: false, at: 1.8), .countdown(3))
        XCTAssertEqual(shutter.update(ready: false, at: 2.2), .waiting, "the pose broke")
        XCTAssertEqual(shutter.update(ready: true, at: 2.3), .settling, "and starts over")
    }
}
