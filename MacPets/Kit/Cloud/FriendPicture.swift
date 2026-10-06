import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A friend's pet picture, made safe to show. The bucket only checks the
/// type an upload claims, not what's in it, and the picture was made on
/// someone else's Mac, so it is checked here before ImageIO decodes it:
/// a PNG by its signature and its header, 2 MB at most, one image of a
/// sensible size, decoded by ImageIO told to expect a PNG and checked to have
/// read one. Anything else is refused and the app shows a placeholder.
public enum FriendPicture {
    /// The `pets` bucket's own limit.
    static let maxBytes = 2 * 1024 * 1024
    /// The app makes pictures 640 points on the long side; older imports
    /// can be bigger, but nothing honest is anywhere near this.
    static let maxSide = 4096
    /// How big the decoded picture is kept, on the long side, in pixels.
    public static let thumbnailSide = 320

    static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// The picture as an image no bigger than `thumbnailSide`, or nil if
    /// `data` isn't a plain PNG.
    public static func image(from data: Data) -> CGImage? {
        guard let size = pngSize(data), size.width <= maxSide, size.height <= maxSide else { return nil }
        let options = [kCGImageSourceTypeIdentifierHint: UTType.png.identifier,
                       kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1 else { return nil }
        let thumbnail = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                         kCGImageSourceCreateThumbnailWithTransform: false,
                         kCGImageSourceShouldCacheImmediately: true,
                         kCGImageSourceThumbnailMaxPixelSize: thumbnailSide] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail)
    }

    /// The width and height in a PNG's header, read by hand before ImageIO
    /// sees the file: nil unless `data` is small enough, starts with the PNG
    /// signature, and its first chunk is a well-formed IHDR.
    static func pngSize(_ data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data.prefix(33))
        // Signature (8), then the IHDR chunk: length (4) = 13, type (4),
        // width (4), height (4), 5 more bytes, CRC (4).
        guard data.count <= maxBytes, bytes.count == 33,
              Array(bytes[0..<8]) == signature,
              uint32(bytes, at: 8) == 13,
              Array(bytes[12..<16]) == Array("IHDR".utf8) else { return nil }
        let width = Int(uint32(bytes, at: 16)), height = Int(uint32(bytes, at: 20))
        guard width > 0, height > 0 else { return nil }
        return (width, height)
    }

    private static func uint32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
    }
}
