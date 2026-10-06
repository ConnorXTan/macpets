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
        // Claim 5000 × 64 in the header.
        png.replaceSubrange(16..<20, with: [0x00, 0x00, 0x13, 0x88])
        XCTAssertEqual(FriendPicture.pngSize(png)?.width, 5000)
        XCTAssertNil(FriendPicture.image(from: png), "wider than anything honest")

        let heavy = encoded(image(width: 64, height: 64), as: .png)
            + Data(repeating: 0, count: FriendPicture.maxBytes)
        XCTAssertNil(FriendPicture.pngSize(heavy), "over the bucket's 2 MB")
        XCTAssertNil(FriendPicture.image(from: heavy))
    }
}
