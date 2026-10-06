import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PetKit

final class FriendPictureTests: XCTestCase {
    func image(width: Int, height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 0.9, green: 0.5, blue: 0.2, alpha: 1)
        context.fillEllipse(in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    func encoded(_ image: CGImage, as type: UTType) -> Data {
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }

    /// A chunk as it sits in a PNG: length, type, data, CRC.
    func chunk(_ type: String, _ data: [UInt8]) -> Data {
        let typed = Array(type.utf8) + data
        var out = Data(withUnsafeBytes(of: UInt32(data.count).bigEndian, Array.init))
        out.append(contentsOf: typed)
        let crc = FriendPicture.crc32(typed[...])
        out.append(contentsOf: withUnsafeBytes(of: crc.bigEndian, Array.init))
        return out
    }

    /// `png` with `extra` put in right after IHDR (8 + 25 bytes in).
    func inserting(_ extra: Data, into png: Data) -> Data {
        png.prefix(33) + extra + png.dropFirst(33)
    }

    /// The chunk types in a PNG, in order.
    func chunkTypes(_ png: Data) -> [String] {
        let bytes = [UInt8](png)
        var types: [String] = [], offset = 8
        while offset + 8 <= bytes.count {
            let length = bytes[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) }
            types.append(String(decoding: bytes[offset + 4..<offset + 8], as: UTF8.self))
            offset += 12 + length
        }
        return types
    }

    func testARealPNGIsShownSmall() throws {
        let png = encoded(image(width: 640, height: 480), as: .png)
        let shown = try XCTUnwrap(FriendPicture.image(from: png))
        XCTAssertEqual(max(shown.width, shown.height), FriendPicture.thumbnailSide)
        XCTAssertEqual(FriendPicture.pngSize(png)?.width, 640)
        XCTAssertEqual(FriendPicture.pngSize(png)?.height, 480)
    }

    func testASmallPNGStaysItsSize() throws {
        let png = encoded(image(width: 100, height: 60), as: .png)
        let shown = try XCTUnwrap(FriendPicture.image(from: png))
        XCTAssertEqual(shown.width, 100)
    }

    func testOtherFormatsAreRefused() {
        let picture = image(width: 64, height: 64)
        XCTAssertNil(FriendPicture.image(from: encoded(picture, as: .jpeg)), "JPEG, even under a .png name")
        XCTAssertNil(FriendPicture.image(from: encoded(picture, as: .gif)))
        XCTAssertNil(FriendPicture.image(from: encoded(picture, as: .tiff)))
        XCTAssertNil(FriendPicture.image(from: Data()))
        XCTAssertNil(FriendPicture.image(from: Data("<svg/>".utf8)))
    }

    func testABrokenPNGIsRefused() {
        var png = encoded(image(width: 64, height: 64), as: .png)
        XCTAssertNil(FriendPicture.image(from: png.prefix(40)), "cut short")
        png[12] = UInt8(ascii: "X")
        XCTAssertNil(FriendPicture.image(from: png), "first chunk isn't IHDR")
        XCTAssertNil(FriendPicture.image(from: Data(FriendPicture.signature) + Data(repeating: 0, count: 100)),
                     "a signature and nothing real")
    }

    func testHugeOrOversizedPicturesAreRefused() {
        var png = encoded(image(width: 64, height: 64), as: .png)
        // Claim 5000 × 64 in the header, with a CRC to match.
        png.replaceSubrange(16..<20, with: [0x00, 0x00, 0x13, 0x88])
        let crc = FriendPicture.crc32([UInt8](png[12..<29])[...])
        png.replaceSubrange(29..<33, with: withUnsafeBytes(of: crc.bigEndian, Array.init))
        XCTAssertNotNil(FriendPicture.sanitized(png), "well formed...")
        XCTAssertEqual(FriendPicture.pngSize(png)?.width, 5000)
        XCTAssertNil(FriendPicture.image(from: png), "...but wider than anything honest")

        let heavy = encoded(image(width: 64, height: 64), as: .png)
            + Data(repeating: 0, count: FriendPicture.maxBytes)
        XCTAssertNil(FriendPicture.pngSize(heavy), "over the bucket's 2 MB")
        XCTAssertNil(FriendPicture.image(from: heavy))
    }

    func testOnlyTheImageChunksReachImageIO() throws {
        // An ICC profile, EXIF and a text chunk, each a parser of its own.
        let png = encoded(image(width: 32, height: 32), as: .png)
        let busy = inserting(chunk("iCCP", Array("P3\0\0".utf8) + [0x78, 0x9C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01])
                             + chunk("eXIf", Array("MM\0*".utf8) + [0, 0, 0, 8, 0, 0])
                             + chunk("tEXt", Array("Comment\0hello".utf8)), into: png)
        let clean = try XCTUnwrap(FriendPicture.sanitized(busy))
        XCTAssertEqual(chunkTypes(clean), chunkTypes(png).filter { FriendPicture.keptChunks.contains($0) },
                       "the image chunks, in order, and nothing else")
        XCTAssertTrue(Set(chunkTypes(clean)).isDisjoint(with: ["iCCP", "eXIf", "tEXt"]))
        XCTAssertNotNil(FriendPicture.image(from: busy), "still shown, without them")
    }

    func testMalformedChunksAreRefused() {
        let png = encoded(image(width: 32, height: 32), as: .png)
        XCTAssertNotNil(FriendPicture.sanitized(png), "the app's own pictures pass")

        var badCRC = png
        badCRC[40] ^= 0xFF
        XCTAssertNil(FriendPicture.image(from: badCRC), "a chunk whose CRC doesn't match")
        XCTAssertNil(FriendPicture.image(from: png + chunk("tEXt", Array("after\0end".utf8))),
                     "anything after IEND")
        XCTAssertNil(FriendPicture.image(from: inserting(chunk("ABCD", [1, 2, 3]), into: png)),
                     "an unknown critical chunk")
        XCTAssertNil(FriendPicture.image(from: inserting(chunk("IHDR", Array(png[16..<29])), into: png)),
                     "a second IHDR")
        XCTAssertNil(FriendPicture.image(from: png.dropLast(12)), "no IEND")
        let lying = png.prefix(33) + Data([0x7F, 0xFF, 0xFF, 0xFF]) + png.dropFirst(37)
        XCTAssertNil(FriendPicture.image(from: lying), "a chunk longer than the file")
    }
}
