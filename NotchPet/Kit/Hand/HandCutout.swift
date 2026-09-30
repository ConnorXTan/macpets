import CoreGraphics
import CoreImage
import Foundation
import Vision

/// Finds a hand in a photo and lifts the subject off the background, for
/// `HandProfile` to measure. The petting hand itself is painted from those
/// measurements (`HandPainter`); none of the photo's pixels are kept.
/// Synchronous and slow (Vision); call it off the main thread.
public enum HandCutout {
    public enum Failure: Error, Equatable {
        /// Vision found no hand in the photo.
        case noHand

        public var message: String {
            switch self {
            case .noHand: return "Couldn't find your hand in the photo. Try again?"
            }
        }
    }

    /// The biggest hand Vision finds in `image`, or nil.
    public static func detect(in image: CGImage) -> HandGuide.Pose? {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        return HandGuide.Pose.largest(request.results ?? [], aspect: Double(image.width) / Double(image.height))
    }

    /// Enough of the hand to measure: the wrist, the middle knuckle, and
    /// most of the fingers.
    static func complete(_ pose: HandGuide.Pose) -> Bool {
        guard pose.point(.wrist) != nil, pose.point(.middleMCP) != nil else { return false }
        let fingers = (HandGuide.Joint.knuckles + HandGuide.Joint.tips).filter { pose.point($0) != nil }
        return fingers.count >= 6
    }

    /// The photo with everything but the foreground instances around the
    /// hand made transparent, at the photo's size (not cropped, so the
    /// pose's coordinates still line up). Usually that's the whole person;
    /// `HandProfile` only looks at it close to the hand's bones.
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

    // MARK: Helpers

    /// The bones Vision's joints outline: each finger and the thumb as a
    /// chain from its base, the palm fanning out from the wrist.
    static let bones: [[HandGuide.Joint]] = [
        [.wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip],
        [.wrist, .indexMCP, .indexPIP, .indexDIP, .indexTip],
        [.wrist, .middleMCP, .middlePIP, .middleDIP, .middleTip],
        [.wrist, .ringMCP, .ringPIP, .ringDIP, .ringTip],
        [.wrist, .littleMCP, .littlePIP, .littleDIP, .littleTip],
    ]

    static func median(_ xs: [Double]) -> Double {
        let sorted = xs.sorted()
        return sorted[sorted.count / 2]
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
}
