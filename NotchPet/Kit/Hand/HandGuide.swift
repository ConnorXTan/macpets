import CoreGraphics
import Foundation
import Vision

/// Coaches a hand into the pose the petting hand is photographed in: held
/// up beside the face, back of the hand to the camera, fingers up and
/// together, the whole hand in frame and about a third to a half of the
/// frame tall. Pure geometry on Vision's hand joints, so it is testable
/// without a camera; the capture window feeds it about ten poses a second.
///
/// Coordinates, everywhere in here: Vision's, normalised 0...1 with a
/// bottom-left origin, in the camera's own (unmirrored) image, which is what
/// someone facing you would see. The preview the user watches is mirrored
/// like FaceTime, so the window flips x to draw on it; nothing here does.
public enum HandGuide {
    /// The 21 joints Vision reports for a hand.
    public enum Joint: String, CaseIterable, Sendable {
        case wrist
        case thumbCMC, thumbMP, thumbIP, thumbTip
        case indexMCP, indexPIP, indexDIP, indexTip
        case middleMCP, middlePIP, middleDIP, middleTip
        case ringMCP, ringPIP, ringDIP, ringTip
        case littleMCP, littlePIP, littleDIP, littleTip

        /// The four fingers' knuckles and tips, index to little.
        static let knuckles: [Joint] = [.indexMCP, .middleMCP, .ringMCP, .littleMCP]
        static let tips: [Joint] = [.indexTip, .middleTip, .ringTip, .littleTip]
    }

    /// Which hand it is, as Vision sees it.
    public enum Chirality: Equatable, Sendable {
        case left, right
    }

    /// One hand in one frame.
    public struct Pose: Equatable, Sendable {
        /// Joint positions (normalised, bottom-left origin, unmirrored).
        public var joints: [Joint: CGPoint]
        /// Vision's confidence per joint; a joint missing here counts as 1.
        public var confidences: [Joint: Float]
        public var chirality: Chirality?
        /// The frame's width over its height, so distances can be measured
        /// in one unit (frame heights) whichever way they point.
        public var aspect: Double

        public init(joints: [Joint: CGPoint], confidences: [Joint: Float] = [:],
                    chirality: Chirality? = nil, aspect: Double = 16.0 / 9.0) {
            self.joints = joints
            self.confidences = confidences
            self.chirality = chirality
            self.aspect = aspect
        }

        /// A joint Vision is reasonably sure of, or nil.
        public func point(_ joint: Joint) -> CGPoint? {
            guard let p = joints[joint], (confidences[joint] ?? 1) >= HandGuide.minConfidence else { return nil }
            return p
        }

        /// Every confident joint.
        public var confident: [Joint: CGPoint] {
            var out: [Joint: CGPoint] = [:]
            for joint in Joint.allCases { out[joint] = point(joint) }
            return out
        }

        /// A joint in frame heights (x stretched by the aspect), so a 45°
        /// line is 45° however wide the frame is.
        func square(_ joint: Joint) -> CGPoint? {
            point(joint).map { CGPoint(x: $0.x * aspect, y: $0.y) }
        }

        /// Wrist to middle fingertip, in frame heights: the hand's length.
        /// Estimated from the palm when the fingertip is out of view.
        public var length: Double? {
            guard let wrist = square(.wrist) else { return nil }
            if let tip = square(.middleTip) { return distance(wrist, tip) }
            if let knuckle = square(.middleMCP) { return distance(wrist, knuckle) * 2.1 }
            return nil
        }

        /// The confident joints' bounding box (normalised, bottom-left).
        public var bounds: CGRect? {
            let points = Array(confident.values)
            guard let first = points.first else { return nil }
            var box = CGRect(origin: first, size: .zero)
            for p in points.dropFirst() { box = box.union(CGRect(origin: p, size: .zero)) }
            return box
        }

        /// The same hand in a horizontally flipped image. Chirality is the
        /// hand's own and doesn't change.
        public func mirrored() -> Pose {
            var copy = self
            copy.joints = joints.mapValues { CGPoint(x: 1 - $0.x, y: $0.y) }
            return copy
        }
    }

    /// What to tell the user next. Checked in this order; the first that
    /// applies wins.
    public enum Advice: Equatable, CaseIterable {
        case noHand
        case moveBack
        case centre
        case moveCloser
        case fingersUp
        case openHand
        case fingersTogether
        case moveAside
        case showBack
        case hold
        case ready

        public var message: String {
            switch self {
            case .noHand: return "Hold up your hand, back towards the camera"
            case .moveBack: return "A bit further away"
            case .centre: return "Get your whole hand in the picture"
            case .moveCloser: return "A bit closer"
            case .fingersUp: return "Point your fingers up"
            case .openHand: return "Open your hand out flat"
            case .fingersTogether: return "Fingers together"
            case .moveAside: return "Hold it beside your face, not in front"
            case .showBack: return "Turn it round: back of your hand to the camera"
            case .hold: return "Hold still"
            case .ready: return "Perfect, hold it there"
            }
        }
    }

    // MARK: Thresholds

    /// Joints below this confidence are ignored.
    public static let minConfidence: Float = 0.3
    /// Fewer confident joints than this is not a hand.
    public static let minJoints = 10
    /// Hand length (wrist to middle fingertip) in frame heights. The target
    /// is a third to a half; this is that with a little slack.
    public static let lengthRange: ClosedRange<Double> = 0.30...0.58
    /// Every joint this far inside the frame's edges, and the wrist a
    /// little further from the bottom so the cut past it has room.
    public static let edgeMargin = 0.03
    public static let wristMargin = 0.06
    /// Most the wrist-to-knuckle line may lean from straight up.
    public static let maxTilt = 30.0
    /// Wrist-to-fingertip over wrist-to-knuckle, averaged over the four
    /// fingers: about 1.9 for straight fingers, under 1.4 for curled ones.
    public static let minExtension = 1.55
    /// Index-to-little fingertip spread over the knuckles' spread: about 1
    /// with the fingers together, 2 or more spread.
    public static let maxSpread = 1.45
    /// Share of the hand's box the face may cover before it's "in front".
    public static let maxFaceOverlap = 0.2
    /// How far (frame heights) the wrist and middle knuckle may move
    /// between two analyses (~0.1 s apart) and still count as still.
    public static let maxMovement = 0.03

    // MARK: Advice

    /// What to say about `pose` (nil when Vision found no hand). `previous`
    /// is the pose from the last analysis, for `.hold`; `face` is the face's
    /// box (same coordinates), for `.moveAside`. The palm/back check is off
    /// by default: see `facesCamera`.
    public static func advise(_ pose: Pose?, previous: Pose? = nil, face: CGRect? = nil,
                              checksFacing: Bool = false) -> Advice {
        guard let pose, pose.confident.count >= minJoints, let length = pose.length else { return .noHand }
        if length > lengthRange.upperBound { return .moveBack }
        let needed: [Joint] = [.wrist] + Joint.knuckles + Joint.tips
        guard needed.allSatisfy({ pose.point($0) != nil }) else { return .centre }
        for p in pose.confident.values where !inside(p, margin: edgeMargin) { return .centre }
        if let wrist = pose.point(.wrist), wrist.y < wristMargin { return .centre }
        if length < lengthRange.lowerBound { return .moveCloser }
        if let tilt = tilt(pose), tilt > maxTilt { return .fingersUp }
        if let e = extension_(pose), e < minExtension { return .openHand }
        if let s = spread(pose), s > maxSpread { return .fingersTogether }
        if let face, let box = pose.bounds, overlap(face, box) > maxFaceOverlap { return .moveAside }
        if checksFacing, facesCamera(pose) == false { return .showBack }
        if let previous, let moved = movement(from: previous, to: pose), moved > maxMovement { return .hold }
        return .ready
    }

    /// Degrees the wrist-to-middle-knuckle line leans from straight up
    /// (0 fingers up, 180 fingers down).
    public static func tilt(_ pose: Pose) -> Double? {
        guard let w = pose.square(.wrist), let m = pose.square(.middleMCP) else { return nil }
        let dx = m.x - w.x, dy = m.y - w.y
        guard dx != 0 || dy != 0 else { return nil }
        return abs(atan2(dx, dy)) * 180 / .pi
    }

    /// How straight the fingers are; see `minExtension`.
    static func extension_(_ pose: Pose) -> Double? {
        guard let w = pose.square(.wrist) else { return nil }
        var ratios: [Double] = []
        for (knuckle, tip) in zip(Joint.knuckles, Joint.tips) {
            guard let k = pose.square(knuckle), let t = pose.square(tip) else { continue }
            let base = distance(w, k)
            if base > 0 { ratios.append(distance(w, t) / base) }
        }
        guard !ratios.isEmpty else { return nil }
        return ratios.reduce(0, +) / Double(ratios.count)
    }

    /// How far apart the fingers are; see `maxSpread`.
    static func spread(_ pose: Pose) -> Double? {
        guard let i = pose.square(.indexTip), let l = pose.square(.littleTip),
              let ik = pose.square(.indexMCP), let lk = pose.square(.littleMCP) else { return nil }
        let knuckles = distance(ik, lk)
        return knuckles > 0 ? distance(i, l) / knuckles : nil
    }

    /// Is the thumb on the image's left of the wrist-to-knuckle line?
    /// Measured across the knuckles (index minus little points thumbwards),
    /// so it holds however the hand is tilted. In the camera's unmirrored
    /// image a right hand with its back to the camera, fingers up, has its
    /// thumb on the image's left; the user, watching the mirrored preview,
    /// sees it on the right.
    public static func thumbOnLeft(_ pose: Pose) -> Bool? {
        guard let w = pose.square(.wrist), let m = pose.square(.middleMCP),
              let i = pose.square(.indexMCP), let l = pose.square(.littleMCP) else { return nil }
        let up = CGPoint(x: m.x - w.x, y: m.y - w.y)
        let side = CGPoint(x: i.x - l.x, y: i.y - l.y)
        let cross = up.x * side.y - up.y * side.x
        return cross == 0 ? nil : cross > 0
    }

    /// Whether the back of the hand faces the camera: the hand's chirality
    /// against the side its thumb is on. Mirroring the image flips both, so
    /// the answer doesn't depend on whether the frame was mirrored, only on
    /// Vision's chirality being right. It often isn't: on real photos it was
    /// right about three times in four (it doesn't reliably flip when the
    /// photo does), too often wrong to block the shutter on, so the capture
    /// window leaves the check off and asks for the back of the hand in words.
    /// Nil when unknown.
    public static func facesCamera(_ pose: Pose) -> Bool? {
        guard let chirality = pose.chirality, let thumbLeft = thumbOnLeft(pose) else { return nil }
        return (chirality == .right) == thumbLeft
    }

    /// The average distance (frame heights) the wrist and middle knuckle
    /// moved between two poses.
    static func movement(from a: Pose, to b: Pose) -> Double? {
        var total = 0.0, count = 0.0
        for joint in [Joint.wrist, .middleMCP] {
            guard let p = a.square(joint), let q = b.square(joint) else { continue }
            total += distance(p, q)
            count += 1
        }
        return count > 0 ? total / count : nil
    }

    /// The share of `box` covered by `face`.
    static func overlap(_ face: CGRect, _ box: CGRect) -> Double {
        let shared = face.intersection(box)
        guard !shared.isNull, box.width * box.height > 0 else { return 0 }
        return Double(shared.width * shared.height / (box.width * box.height))
    }

    static func inside(_ p: CGPoint, margin: Double) -> Bool {
        p.x >= margin && p.x <= 1 - margin && p.y >= margin && p.y <= 1 - margin
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        hypot(Double(a.x - b.x), Double(a.y - b.y))
    }
}

// MARK: From Vision

extension HandGuide.Pose {
    /// A pose from Vision's observation of a frame `aspect` wide per unit tall.
    public init(_ observation: VNHumanHandPoseObservation, aspect: Double) {
        var joints: [HandGuide.Joint: CGPoint] = [:], confidences: [HandGuide.Joint: Float] = [:]
        let points = (try? observation.recognizedPoints(.all)) ?? [:]
        for joint in HandGuide.Joint.allCases {
            guard let point = points[joint.visionName] else { continue }
            joints[joint] = point.location
            confidences[joint] = point.confidence
        }
        let chirality: HandGuide.Chirality?
        switch observation.chirality {
        case .left: chirality = .left
        case .right: chirality = .right
        default: chirality = nil
        }
        self.init(joints: joints, confidences: confidences, chirality: chirality, aspect: aspect)
    }

    /// The biggest hand among `observations` (the one nearest the camera).
    public static func largest(_ observations: [VNHumanHandPoseObservation], aspect: Double) -> HandGuide.Pose? {
        observations.map { HandGuide.Pose($0, aspect: aspect) }
            .max { ($0.length ?? 0) < ($1.length ?? 0) }
    }
}

extension HandGuide.Joint {
    var visionName: VNHumanHandPoseObservation.JointName {
        switch self {
        case .wrist: return .wrist
        case .thumbCMC: return .thumbCMC
        case .thumbMP: return .thumbMP
        case .thumbIP: return .thumbIP
        case .thumbTip: return .thumbTip
        case .indexMCP: return .indexMCP
        case .indexPIP: return .indexPIP
        case .indexDIP: return .indexDIP
        case .indexTip: return .indexTip
        case .middleMCP: return .middleMCP
        case .middlePIP: return .middlePIP
        case .middleDIP: return .middleDIP
        case .middleTip: return .middleTip
        case .ringMCP: return .ringMCP
        case .ringPIP: return .ringPIP
        case .ringDIP: return .ringDIP
        case .ringTip: return .ringTip
        case .littleMCP: return .littleMCP
        case .littlePIP: return .littlePIP
        case .littleDIP: return .littleDIP
        case .littleTip: return .littleTip
        }
    }
}

// MARK: Shutter

/// The self-timer: once the pose has been `.ready` for `settle` seconds it
/// counts down 3, 2, 1 and fires. A pose that breaks for longer than
/// `grace` (one missed Vision frame shouldn't cost the user the shot)
/// starts it over.
public struct HandShutter: Equatable {
    public enum Phase: Equatable {
        case waiting
        case settling
        case countdown(Int)
        case fire
    }

    public static let settle: TimeInterval = 1.0
    public static let count = 3
    public static let grace: TimeInterval = 0.3

    private var readySince: TimeInterval?
    private var lastReady: TimeInterval?
    private var fired = false

    public init() {}

    public mutating func reset() {
        self = HandShutter()
    }

    /// Feed the latest verdict at time `t` (seconds, any monotonic clock).
    /// `.fire` is returned once; call `reset` to shoot again.
    public mutating func update(ready: Bool, at t: TimeInterval) -> Phase {
        guard !fired else { return .waiting }
        if ready {
            lastReady = t
            if readySince == nil { readySince = t }
        } else if let last = lastReady, t - last <= Self.grace {
            // A blip: carry on as if still ready.
        } else {
            readySince = nil
            lastReady = nil
            return .waiting
        }
        guard let since = readySince else { return .waiting }
        let elapsed = t - since
        if elapsed < Self.settle { return .settling }
        let left = Self.count - Int((elapsed - Self.settle).rounded(.down))
        if left <= 0 {
            fired = true
            return .fire
        }
        return .countdown(left)
    }
}
