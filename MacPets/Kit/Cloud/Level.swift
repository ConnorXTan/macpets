import Foundation

/// A pet's level from its XP, the same sum as the server's `level_for_xp`:
/// `floor(sqrt(xp / 100)) + 1`, so level L starts at 100 × (L − 1)² XP.
/// 0 XP is level 1, 100 is level 2, 400 is level 3, 8100 is level 10.
public struct Level: Equatable {
    public let xp: Int64
    public let number: Int

    public init(xp: Int64) {
        self.xp = max(0, xp)
        number = Self.number(forXP: xp)
    }

    /// The level `xp` reaches. Worked in whole numbers (the largest n with
    /// 100n² ≤ xp), so a pet sitting exactly on a boundary never lands a
    /// level short to floating point.
    public static func number(forXP xp: Int64) -> Int {
        guard xp > 0 else { return 1 }
        var n = Int64((Double(xp) / 100).squareRoot())
        while n > 0, 100 * n * n > xp { n -= 1 }
        while 100 * (n + 1) * (n + 1) <= xp { n += 1 }
        return Int(n) + 1
    }

    /// The XP at which `level` begins.
    public static func start(of level: Int) -> Int64 {
        let n = Int64(max(1, level) - 1)
        return 100 * n * n
    }

    /// Where this level began, and where the next one begins.
    public var start: Int64 { Self.start(of: number) }
    public var next: Int64 { Self.start(of: number + 1) }

    /// XP earned since this level began, out of `xpForLevel`.
    public var xpIntoLevel: Int64 { xp - start }
    public var xpForLevel: Int64 { next - start }

    /// How far through this level, from 0 up to (never reaching) 1.
    public var progress: Double { Double(xpIntoLevel) / Double(xpForLevel) }
}
