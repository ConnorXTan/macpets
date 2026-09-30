import CoreGraphics
import Foundation

/// The pet that lives under the notch until you import your own: a round
/// orange cat, drawn in code so there is no bundled asset and it can double
/// as a test image. Transparent background, sitting on the bottom edge.
public enum DefaultPet {
    public static let name = "Mochi"
    public static let species = Species.cat

    public static func image(size: Int = 480) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let s = CGFloat(size) / 100 // draw on a 100×100 grid, y up
        ctx.scaleBy(x: s, y: s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let fur = CGColor(red: 0.95, green: 0.62, blue: 0.30, alpha: 1)
        let dark = CGColor(red: 0.78, green: 0.43, blue: 0.18, alpha: 1)
        let cream = CGColor(red: 1.00, green: 0.90, blue: 0.78, alpha: 1)
        let ink = CGColor(red: 0.18, green: 0.12, blue: 0.10, alpha: 1)
        let pink = CGColor(red: 0.96, green: 0.55, blue: 0.60, alpha: 1)

        // Tail curling round the right side.
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: 66, y: 8))
        tail.addCurve(to: CGPoint(x: 88, y: 34), control1: CGPoint(x: 86, y: 6), control2: CGPoint(x: 94, y: 20))
        ctx.setStrokeColor(fur)
        ctx.setLineWidth(8)
        ctx.addPath(tail)
        ctx.strokePath()

        // Body.
        ctx.setFillColor(fur)
        ctx.fillEllipse(in: CGRect(x: 22, y: 2, width: 56, height: 50))
        ctx.setFillColor(cream)
        ctx.fillEllipse(in: CGRect(x: 36, y: 4, width: 28, height: 30))
        // Front paws.
        ctx.fillEllipse(in: CGRect(x: 33, y: 1, width: 13, height: 8))
        ctx.fillEllipse(in: CGRect(x: 54, y: 1, width: 13, height: 8))

        // Ears (behind the head).
        for (base, tip, sign) in [(CGFloat(30), CGPoint(x: 27, y: 94), CGFloat(1)),
                                  (CGFloat(70), CGPoint(x: 73, y: 94), CGFloat(-1))] {
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: base - 9 * sign, y: 72))
            ear.addLine(to: tip)
            ear.addLine(to: CGPoint(x: base + 11 * sign, y: 80))
            ear.closeSubpath()
            ctx.setFillColor(fur)
            ctx.addPath(ear)
            ctx.fillPath()
            let inner = CGMutablePath()
            inner.move(to: CGPoint(x: base - 5 * sign, y: 75))
            inner.addLine(to: CGPoint(x: tip.x + 2 * sign, y: tip.y - 7))
            inner.addLine(to: CGPoint(x: base + 6 * sign, y: 80))
            inner.closeSubpath()
            ctx.setFillColor(pink)
            ctx.addPath(inner)
            ctx.fillPath()
        }

        // Head.
        ctx.setFillColor(fur)
        ctx.fillEllipse(in: CGRect(x: 20, y: 40, width: 60, height: 46))
        // Tabby stripes on the forehead.
        ctx.setStrokeColor(dark)
        ctx.setLineWidth(2.4)
        for x in [44.0, 50.0, 56.0] {
            ctx.move(to: CGPoint(x: x, y: 85))
            ctx.addLine(to: CGPoint(x: x, y: 78))
        }
        ctx.strokePath()
        // Muzzle.
        ctx.setFillColor(cream)
        ctx.fillEllipse(in: CGRect(x: 37, y: 45, width: 26, height: 17))

        // Eyes: closed, happy arcs.
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.6)
        for cx in [38.0, 62.0] {
            ctx.addArc(center: CGPoint(x: cx, y: 66), radius: 4.5, startAngle: .pi * 0.1, endAngle: .pi * 0.9, clockwise: false)
            ctx.strokePath()
        }
        // Nose and mouth.
        ctx.setFillColor(pink)
        let nose = CGMutablePath()
        nose.move(to: CGPoint(x: 47, y: 58))
        nose.addLine(to: CGPoint(x: 53, y: 58))
        nose.addLine(to: CGPoint(x: 50, y: 54.5))
        nose.closeSubpath()
        ctx.addPath(nose)
        ctx.fillPath()
        ctx.setLineWidth(1.6)
        ctx.addArc(center: CGPoint(x: 47.5, y: 53), radius: 2.5, startAngle: .pi, endAngle: 0, clockwise: false)
        ctx.strokePath()
        ctx.addArc(center: CGPoint(x: 52.5, y: 53), radius: 2.5, startAngle: .pi, endAngle: 0, clockwise: false)
        ctx.strokePath()
        // Cheeks.
        ctx.setFillColor(CGColor(red: 0.98, green: 0.50, blue: 0.50, alpha: 0.35))
        ctx.fillEllipse(in: CGRect(x: 27, y: 52, width: 8, height: 5))
        ctx.fillEllipse(in: CGRect(x: 65, y: 52, width: 8, height: 5))
        // Whiskers.
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
        ctx.setLineWidth(1)
        for (y1, y2) in [(55.0, 58.0), (52.0, 51.0)] {
            ctx.move(to: CGPoint(x: 36, y: y1)); ctx.addLine(to: CGPoint(x: 16, y: y2))
            ctx.move(to: CGPoint(x: 64, y: y1)); ctx.addLine(to: CGPoint(x: 84, y: y2))
        }
        ctx.strokePath()

        guard let full = ctx.makeImage() else { return nil }
        return PetCutout.cropToOpaque(full) ?? full
    }
}
