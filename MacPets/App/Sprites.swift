import AppKit

/// The little pictures the pet's effects are made of (hearts, z's,
/// sparkles, the "+1"s and the emoji hand), each drawn once into a bitmap,
/// then moved, scaled and turned as a picture.
///
/// Drawn as text or symbols instead, at a scale or angle that changes every
/// frame, each frame was rasterised afresh and Core Graphics kept every
/// glyph it ever rasterised: memory grew by tens of megabytes a minute while
/// the pet was petted, and everything slowed down with it.
@MainActor
enum Sprites {
    /// Pixels per point: Retina, with headroom for the "+1"s' 1.25× pop.
    static let scale: CGFloat = 3
    private static var cache: [String: CGImage] = [:]

    static func heart() -> CGImage? {
        symbol("heart.fill", size: 14, weight: .regular, color: .systemPink)
    }

    static func zee() -> CGImage? {
        text("z", size: 15, weight: .bold, color: .white, outline: nil)
    }

    static func sparkle(size: CGFloat, color: NSColor) -> CGImage? {
        symbol("sparkle", size: size, weight: .bold, color: color)
    }

    /// "+1", chubby and rounded in `color`, outlined in white with a soft
    /// shadow so it reads on any wallpaper.
    static func points(_ points: Int, size: CGFloat, color: NSColor) -> CGImage? {
        text("+\(points)", size: size, weight: .heavy, color: color, outline: .white)
    }

    static func emoji(_ emoji: String, size: CGFloat) -> CGImage? {
        text(emoji, size: size, weight: .regular, color: .labelColor, outline: nil)
    }

    // MARK: Drawing once

    private static func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) -> CGImage? {
        let key = "symbol \(name) \(size) \(weight.rawValue) \(color)"
        if let hit = cache[key] { return hit }
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
            .applying(.init(paletteColors: [color]))
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return nil }
        let image = rasterize(size: symbol.size, padding: 1) {
            symbol.draw(in: CGRect(origin: .zero, size: symbol.size))
        }
        cache[key] = image
        return image
    }

    private static func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor,
                             outline: NSColor?) -> CGImage? {
        let key = "text \(string) \(size) \(weight.rawValue) \(color) \(outline.map { "\($0)" } ?? "-")"
        if let hit = cache[key] { return hit }
        var font = NSFont.systemFont(ofSize: size, weight: weight)
        if let rounded = font.fontDescriptor.withDesign(.rounded) {
            font = NSFont(descriptor: rounded, size: size) ?? font
        }
        let fill = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let image = rasterize(size: fill.size(), padding: outline == nil ? 1 : 3) {
            if let outline {
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
                shadow.shadowBlurRadius = 1.5
                shadow.shadowOffset = NSSize(width: 0, height: -1)
                // A negative stroke width fills and strokes: the stroke's
                // outer half is the outline.
                NSAttributedString(string: string, attributes: [
                    .font: font, .foregroundColor: outline, .strokeColor: outline,
                    .strokeWidth: -20, .shadow: shadow,
                ]).draw(at: .zero)
            }
            fill.draw(at: .zero)
        }
        cache[key] = image
        return image
    }

    /// `draw` (in points, y up) into a transparent bitmap `size` points big
    /// plus `padding` all round, at `scale` pixels per point.
    private static func rasterize(size: CGSize, padding: CGFloat, draw: () -> Void) -> CGImage? {
        let width = Int(((size.width + 2 * padding) * scale).rounded(.up))
        let height = Int(((size.height + 2 * padding) * scale).rounded(.up))
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: padding, y: padding)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
}
