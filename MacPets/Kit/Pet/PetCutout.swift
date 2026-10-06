import CoreGraphics
import CoreVideo
import CoreImage
import Foundation
import ImageIO
import Vision

/// Turns a photo into the pet's sprite: loads it the right way up, works out
/// whether it's a cat or a dog, lifts the pet off the background with
/// Vision, crops to it and shrinks it to a sensible size. Everything here is synchronous and slow (Vision takes a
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

    /// What `make` produced: the sprite, whether the background came off,
    /// and which animal Vision recognised.
    public struct Result {
        public var image: CGImage
        public var isCutout: Bool
        public var species: Species
    }

    /// Why a photo can't become a pet.
    public enum Failure: Error, Equatable {
        /// Vision found no cat or dog in it. Pets are cats or dogs.
        case notACatOrDog

        public var message: String {
            switch self {
            case .notACatOrDog:
                return "Mac Pets couldn't find a cat or a dog in that photo. "
                    + "Try one where your pet is clearly in view."
            }
        }
    }

    /// A cat or dog Vision recognised: its species and bounding box
    /// (normalised, bottom-left origin, as Vision reports it).
    public struct Animal: Equatable {
        public var species: Species
        public var box: CGRect
    }

    /// The sprite for `photo`, which must show a cat or a dog
    /// (`Failure.notACatOrDog` otherwise; checked first, before the slow
    /// cut-out). Only the foreground objects inside the animal's box are
    /// kept, so a person holding the pet is left behind. When Vision can't
    /// lift a subject the whole photo is kept (the app draws it in a rounded
    /// frame).
    public static func make(from photo: CGImage) throws -> Result {
        guard let animal = detectAnimal(photo) else { throw Failure.notACatOrDog }
        if let lifted = liftSubject(photo, around: animal.box), let cropped = cropToOpaque(lifted) {
            return Result(image: scaled(cropped, maxSide: maxSide), isCutout: true, species: animal.species)
        }
        return Result(image: scaled(photo, maxSide: maxSide), isCutout: false, species: animal.species)
    }

    /// The most confident cat or dog in `photo`, or nil when there is none.
    public static func detectAnimal(_ photo: CGImage) -> Animal? {
        let request = VNRecognizeAnimalsRequest()
        let handler = VNImageRequestHandler(cgImage: photo, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        var best: (animal: Animal, confidence: Float)?
        for observation in request.results ?? [] {
            for label in observation.labels {
                let species: Species
                switch label.identifier {
                case VNAnimalIdentifier.cat.rawValue: species = .cat
                case VNAnimalIdentifier.dog.rawValue: species = .dog
                default: continue
                }
                if label.confidence > (best?.confidence ?? 0) {
                    best = (Animal(species: species, box: observation.boundingBox), label.confidence)
                }
            }
        }
        return best?.animal
    }

    /// The foreground instances Vision finds, masked and cropped to their
    /// extent. With `box` (an animal's normalised bounding box) only the
    /// instances mostly inside it are kept, falling back to all of them if
    /// none are. Nil when there is no subject or the request fails.
    public static func liftSubject(_ photo: CGImage, around box: CGRect? = nil) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: photo, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first,
                  !observation.allInstances.isEmpty else { return nil }
            var kept = observation.allInstances
            if let box, let chosen = instances(in: observation.instanceMask, inside: box), !chosen.isEmpty {
                kept = chosen
            }
            let buffer = try observation.generateMaskedImage(ofInstances: kept,
                                                             from: handler,
                                                             croppedToInstancesExtent: true)
            let ci = CIImage(cvPixelBuffer: buffer)
            return CIContext().createCGImage(ci, from: ci.extent)
        } catch {
            return nil
        }
    }

    /// Reads Vision's instance mask (one byte per pixel, the instance's
    /// index, 0 for background) and picks the instances inside `box`.
    static func instances(in mask: CVPixelBuffer, inside box: CGRect) -> IndexSet? {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask)
        let rowBytes = CVPixelBufferGetBytesPerRow(mask)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var labels = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w { labels[y * w + x] = bytes[y * rowBytes + x] }
        }
        return instances(labels: labels, width: w, height: h, inside: box)
    }

    /// The instances with at least `share` of their pixels inside `box`,
    /// plus the one with the most pixels inside it (Vision's box sometimes
    /// covers only a dog's head, leaving most of the dog outside). `labels`
    /// is row-major, top row first; `box` is normalised with a
    /// bottom-left origin, as Vision reports it.
    static func instances(labels: [UInt8], width w: Int, height h: Int, inside box: CGRect,
                          share: Double = 0.5) -> IndexSet {
        let x0 = Int((box.minX * Double(w)).rounded(.down)), x1 = Int((box.maxX * Double(w)).rounded(.up))
        let y0 = Int(((1 - box.maxY) * Double(h)).rounded(.down)), y1 = Int(((1 - box.minY) * Double(h)).rounded(.up))
        var total = [Int](repeating: 0, count: 256), inside = [Int](repeating: 0, count: 256)
        for y in 0..<h {
            for x in 0..<w {
                let label = Int(labels[y * w + x])
                guard label != 0 else { continue }
                total[label] += 1
                if x >= x0, x < x1, y >= y0, y < y1 { inside[label] += 1 }
            }
        }
        var result = IndexSet()
        for label in 1..<256 where total[label] > 0 && Double(inside[label]) >= share * Double(total[label]) {
            result.insert(label)
        }
        if let most = (1..<256).max(by: { inside[$0] < inside[$1] }), inside[most] > 0 {
            result.insert(most)
        }
        return result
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

    /// The pet's top edge: for each of `columns` vertical strips, how far
    /// down the image (0 top, 1 bottom) the first opaque pixel is; 1 where
    /// the strip is empty. The petting hand rests on this.
    public static func topEdge(_ image: CGImage, columns: Int = 48, threshold: UInt8 = 40) -> [Double] {
        let w = columns, h = 96
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [Double](repeating: 0, count: w) }
        // Memory is top row first.
        return (0..<w).map { x in
            let row = (0..<h).first { y in pixels[(y * w + x) * 4 + 3] > threshold }
            return row.map { Double($0) / Double(h) } ?? 1
        }
    }

    /// The average of `edge` (from `topEdge`) across the fractions `from`
    /// to `to` of the image's width, clamped to it.
    public static func top(of edge: [Double], from: Double, to: Double) -> Double {
        guard !edge.isEmpty else { return 0 }
        let n = edge.count
        let a = min(n - 1, max(0, Int((from * Double(n)).rounded(.down))))
        let b = min(n - 1, max(a, Int((to * Double(n)).rounded(.down))))
        let span = edge[a...b]
        return span.reduce(0, +) / Double(span.count)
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
