import CoreGraphics
import Foundation

/// Where the pet stands on screen. A position is the pet's feet (bottom
/// centre) in screen points, y up, like AppKit. The pet's border is not its
/// picture but everything it can reach while animating: stretched tall,
/// tilted and mid-hop. Keeping that border on one screen means no frame of
/// the pet is ever cut off by a screen edge.
public enum PetPlacement {
    /// The most `PetAnimator` ever stretches, tilts (degrees) and lifts
    /// (points) the pet, with a little to spare. Tested against it.
    public static let maxScaleX = 1.08
    public static let maxScaleY = 1.12
    public static let maxTilt = 6.5
    public static let maxLift = 17.0

    /// The pet's border for feet at `feet`, for a picture `size` points big.
    public static func border(feet: CGPoint, size: CGSize) -> CGRect {
        let tilt = maxTilt * .pi / 180
        let halfWidth = size.width / 2 * maxScaleX
        let height = size.height * maxScaleY
        // A box tilted about the feet: its top corners swing out sideways,
        // one top corner rises and one bottom corner dips below the feet.
        let reach = halfWidth * cos(tilt) + height * sin(tilt)
        let dip = halfWidth * sin(tilt)
        let top = maxLift + height + dip
        return CGRect(x: feet.x - reach, y: feet.y - dip, width: reach * 2, height: dip + top)
    }

    /// The nearest feet position to `feet` whose border fits inside
    /// `bounds`. A pet too big for the bounds is centred in them.
    public static func clamp(feet: CGPoint, size: CGSize, within bounds: CGRect) -> CGPoint {
        let b = border(feet: feet, size: size)
        // How far the border reaches left of and below the feet.
        let left = feet.x - b.minX, below = feet.y - b.minY
        let x = b.width >= bounds.width
            ? bounds.midX - b.width / 2
            : min(max(b.minX, bounds.minX), bounds.maxX - b.width)
        let y = b.height >= bounds.height
            ? bounds.midY - b.height / 2
            : min(max(b.minY, bounds.minY), bounds.maxY - b.height)
        return CGPoint(x: x + left, y: y + below)
    }

    /// The screen a pet at `feet` belongs to: the one holding the middle of
    /// its border, else the one holding its feet, else none.
    public static func screen(for feet: CGPoint, size: CGSize, among screens: [CGRect]) -> CGRect? {
        let b = border(feet: feet, size: size)
        let middle = CGPoint(x: b.midX, y: b.midY)
        return screens.first { $0.contains(middle) } ?? screens.first { $0.contains(feet) }
    }
}
