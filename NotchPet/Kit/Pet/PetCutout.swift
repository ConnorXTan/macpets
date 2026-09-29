import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

/// Turns a photo into the pet's sprite: loads it the right way up, lifts the
/// subject off the background with Vision, crops to it and shrinks it to a
/// sensible size. Everything here is synchronous and slow (Vision takes a
/// second or so); call it off the main thread.
public enum PetCutout {
    /// Longest side of a stored sprite, in pixels. The pet is drawn about
    /// 100 pt tall, so this is plenty for Retina with room to spare.
    public static let maxSide = 640

    /// Loads an image file with its EXIF orientation applied (phone photos
    /// are stored sideways) and downsampled so Vision isn't fed 48 MP.
    public static func load(_ url: URL, maxPixels: Int = 2048) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The sprite for `photo`, and whether the background came off. When
    /// Vision finds no subject the whole photo is kept (the app draws it in
    /// a rounded frame).
    public static func make(from photo: CGImage) -> (image: CGImage, isCutout: Bool) {
        if let lifted = liftSubject(photo), let cropped = cropToOpaque(lifted) {
            return (scaled(cropped, maxSide: maxSide), true)
        }
        return (scaled(photo, maxSide: maxSide), false)
    }

    /// The foreground instances Vision finds, masked and cropped to their
    /// extent. Nil when there is no subject or the request fails.
    public static func liftSubject(_ photo: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: photo, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first,
                  !observation.allInstances.isEmpty else { return nil }
            let buffer = try observation.generateMaskedImage(ofInstances: observation.allInstances,
                                                             from: handler,
                                                             croppedToInstancesExtent: true)
            let ci = CIImage(cvPixelBuffer: buffer)
            return CIContext().createCGImage(ci, from: ci.extent)
        } catch {
            return nil
        }
    }

    /// Crops away fully transparent borders. Nil if nothing is opaque.
    public static func cropToOpaque(_ image: CGImage, threshold: UInt8 = 8) -> CGImage? {
        guard let bounds = opaqueBounds(image, threshold: threshold) else { return nil }
        return image.cropping(to: bounds)
    }

    /// The smallest rectangle (top-left origin, pixels) holding every pixel
    /// whose alpha exceeds `threshold`.
    public static func opaqueBounds(_ image: CGImage, threshold: UInt8 = 8) -> CGRect? {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            let row = y * w * 4
            for x in 0..<w where pixels[row + x * 4 + 3] > threshold {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= 0 else { return nil }
        // The bitmap context's memory is top row first, matching CGImage cropping.
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// `image` shrunk so its longest side is at most `maxSide`.
    public static func scaled(_ image: CGImage, maxSide: Int) -> CGImage {
        let longest = max(image.width, image.height)
        guard longest > maxSide else { return image }
        let k = Double(maxSide) / Double(longest)
        let w = max(1, Int(Double(image.width) * k)), h = max(1, Int(Double(image.height) * k))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? image
    }
}
