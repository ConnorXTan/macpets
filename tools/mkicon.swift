// Draws the app icon into an .iconset folder for iconutil:
//
//   swift tools/mkicon.swift build/NotchPet.iconset
//   iconutil -c icns build/NotchPet.iconset -o build/NotchPet.icns
//
// A dark screen with the notch at the top and an orange cat peeking out from
// under it, drawn in code like DefaultPet so there is no binary asset to keep.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: swift tools/mkicon.swift <out.iconset>\n".data(using: .utf8)!)
    exit(2)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

/// The icon at `px` pixels square, drawn on a 1024 grid, y up.
func draw(px: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    ctx.setLineCap(.round)

    // The macOS icon grid: an 824 pt rounded square centred on 1024.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0, 0, 0, 0.35))
    ctx.addPath(tilePath)
    ctx.setFillColor(color(0.12, 0.12, 0.15))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let wallpaper = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [color(0.33, 0.27, 0.52), color(0.13, 0.13, 0.20)] as CFArray,
                               locations: [0, 1])!
    ctx.drawLinearGradient(wallpaper, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

    // The notch: a black tab hanging from the top edge.
    let notch = CGPath(roundedRect: CGRect(x: 312, y: 760, width: 400, height: 220),
                       cornerWidth: 60, cornerHeight: 60, transform: nil)
    ctx.addPath(notch)
    ctx.setFillColor(color(0, 0, 0))
    ctx.fillPath()

    // The cat's head, peeking out under the notch.
    let fur = color(0.95, 0.62, 0.30)
    let pink = color(0.96, 0.55, 0.60)
    let cream = color(1.00, 0.90, 0.78)
    let ink = color(0.18, 0.12, 0.10)
    for (base, tip) in [(CGFloat(370), CGPoint(x: 345, y: 700)), (CGFloat(654), CGPoint(x: 679, y: 700))] {
        let s: CGFloat = base < 512 ? 1 : -1
        let ear = CGMutablePath()
        ear.move(to: CGPoint(x: base - 70 * s, y: 520))
        ear.addLine(to: tip)
        ear.addLine(to: CGPoint(x: base + 90 * s, y: 570))
        ear.closeSubpath()
        ctx.addPath(ear)
        ctx.setFillColor(fur)
        ctx.fillPath()
        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: base - 35 * s, y: 545))
        inner.addLine(to: CGPoint(x: tip.x + 15 * s, y: tip.y - 60))
        inner.addLine(to: CGPoint(x: base + 50 * s, y: 575))
        inner.closeSubpath()
        ctx.addPath(inner)
        ctx.setFillColor(pink)
        ctx.fillPath()
    }
    ctx.setFillColor(fur)
    ctx.fillEllipse(in: CGRect(x: 262, y: 160, width: 500, height: 440))
    ctx.setFillColor(cream)
    ctx.fillEllipse(in: CGRect(x: 402, y: 225, width: 220, height: 150))

    // Happy closed eyes, nose, mouth.
    ctx.setStrokeColor(ink)
    ctx.setLineWidth(22)
    for cx in [CGFloat(400), 624] {
        ctx.addArc(center: CGPoint(x: cx, y: 420), radius: 40, startAngle: .pi * 0.1, endAngle: .pi * 0.9, clockwise: false)
        ctx.strokePath()
    }
    let nose = CGMutablePath()
    nose.move(to: CGPoint(x: 487, y: 355))
    nose.addLine(to: CGPoint(x: 537, y: 355))
    nose.addLine(to: CGPoint(x: 512, y: 325))
    nose.closeSubpath()
    ctx.addPath(nose)
    ctx.setFillColor(pink)
    ctx.fillPath()
    ctx.setLineWidth(12)
    ctx.addArc(center: CGPoint(x: 490, y: 310), radius: 22, startAngle: .pi, endAngle: 0, clockwise: false)
    ctx.strokePath()
    ctx.addArc(center: CGPoint(x: 534, y: 310), radius: 22, startAngle: .pi, endAngle: 0, clockwise: false)
    ctx.strokePath()
    ctx.setFillColor(color(0.98, 0.50, 0.50, 0.4))
    ctx.fillEllipse(in: CGRect(x: 300, y: 320, width: 70, height: 42))
    ctx.fillEllipse(in: CGRect(x: 654, y: 320, width: 70, height: 42))

    // A heart rising beside the notch.
    let heart = CGMutablePath()
    let hx: CGFloat = 790, hy: CGFloat = 690, r: CGFloat = 34
    heart.move(to: CGPoint(x: hx, y: hy - 2.2 * r))
    heart.addCurve(to: CGPoint(x: hx, y: hy), control1: CGPoint(x: hx - 2.6 * r, y: hy - 0.6 * r),
                   control2: CGPoint(x: hx - 1.2 * r, y: hy + 1.3 * r))
    heart.addCurve(to: CGPoint(x: hx, y: hy - 2.2 * r), control1: CGPoint(x: hx + 1.2 * r, y: hy + 1.3 * r),
                   control2: CGPoint(x: hx + 2.6 * r, y: hy - 0.6 * r))
    ctx.addPath(heart)
    ctx.setFillColor(color(1.0, 0.42, 0.55))
    ctx.fillPath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        FileHandle.standardError.write("could not write \(url.path)\n".data(using: .utf8)!)
        exit(1)
    }
}

for points in [16, 32, 128, 256, 512] {
    write(draw(px: points), to: out.appendingPathComponent("icon_\(points)x\(points).png"))
    write(draw(px: points * 2), to: out.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
print("wrote \(out.path)")
