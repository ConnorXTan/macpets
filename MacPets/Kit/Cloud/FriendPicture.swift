import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A friend's pet picture, made safe to show. The bucket only checks the
/// type an upload claims, not what's in it, and the picture was made on
/// someone else's Mac, so it is checked here before ImageIO sees it: a PNG
/// by its signature, every chunk whole with a matching CRC, IHDR first and
/// IEND last, 2 MB at most, one image of a sensible size. The file is then
/// rebuilt from the chunks that carry the image (`keptChunks`), dropping ICC
/// profiles, EXIF, text and animation, so ImageIO's PNG decoder is the only
/// parser that runs on it. Anything else is refused and the app shows a
/// placeholder. Slow for a big file: call it off the main thread.
public enum FriendPicture {
    /// The `pets` bucket's own limit.
    static let maxBytes = 2 * 1024 * 1024
    /// The app makes pictures 640 points on the long side; older imports
    /// can be bigger, but nothing honest is anywhere near this.
    public static let maxSide = 4096
    /// More chunks than this is no picture the app made.
    static let maxChunks = 4096
    /// How big the decoded picture is kept, on the long side, in pixels.
    public static let thumbnailSide = 320

    static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    /// The image itself and simple colour facts. The app's own pictures
    /// also carry eXIf, which is dropped.
    static let keptChunks: Set<String> = ["IHDR", "PLTE", "tRNS", "sRGB", "gAMA", "IDAT", "IEND"]
    /// The chunks a PNG decoder must understand. Any other chunk named with
    /// a capital first letter is one no decoder should guess at.
    static let criticalChunks: Set<String> = ["IHDR", "PLTE", "IDAT", "IEND"]

    /// The picture as an image no bigger than `maxPixelSize`, or nil if
    /// `data` isn't a plain PNG.
    public static func image(from data: Data, maxPixelSize: Int = thumbnailSide) -> CGImage? {
        guard let clean = sanitized(data), let size = pngSize(clean),
              size.width <= maxSide, size.height <= maxSide else { return nil }
        let options = [kCGImageSourceTypeIdentifierHint: UTType.png.identifier,
                       kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(clean as CFData, options),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1 else { return nil }
        let thumbnail = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                         kCGImageSourceCreateThumbnailWithTransform: false,
                         kCGImageSourceShouldCacheImmediately: true,
                         kCGImageSourceThumbnailMaxPixelSize: maxPixelSize] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail)
    }

    /// `data` rebuilt from its `keptChunks`, or nil unless it is a
    /// well-formed PNG: the signature, then whole chunks with matching CRCs,
    /// IHDR (13 bytes) first, at least one IDAT, no unknown critical chunk,
    /// and IEND last with nothing after it.
    static func sanitized(_ data: Data) -> Data? {
        guard data.count <= maxBytes else { return nil }
        let bytes = [UInt8](data)
        guard bytes.count >= 8, Array(bytes[0..<8]) == signature else { return nil }
        var kept = Data(signature)
        var offset = 8, chunks = 0, sawData = false
        while chunks < maxChunks, bytes.count - offset >= 12 {
            let length = Int(uint32(bytes, at: offset))
            guard length <= bytes.count - offset - 12 else { return nil }
            let typeBytes = bytes[offset + 4 ..< offset + 8]
            guard typeBytes.allSatisfy({ (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) }),
                  let type = String(bytes: typeBytes, encoding: .ascii) else { return nil }
            let end = offset + 8 + length
            guard uint32(bytes, at: end) == crc32(bytes[offset + 4 ..< end]) else { return nil }
            if chunks == 0 {
                guard type == "IHDR", length == 13 else { return nil }
            } else if type == "IHDR" {
                return nil
            }
            if type.first!.isUppercase, !criticalChunks.contains(type) { return nil }
            if keptChunks.contains(type) { kept.append(contentsOf: bytes[offset ..< end + 4]) }
            sawData = sawData || type == "IDAT"
            offset = end + 4
            chunks += 1
            if type == "IEND" {
                return offset == bytes.count && sawData ? kept : nil
            }
        }
        return nil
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

    /// PNG's CRC-32 (the zlib one) over a chunk's type and data.
    static func crc32(_ bytes: ArraySlice<UInt8>) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }

    private static let crcTable: [UInt32] = (0..<256).map { n in
        (0..<8).reduce(UInt32(n)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }
}
