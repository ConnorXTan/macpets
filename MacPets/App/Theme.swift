import AppKit
import PetKit
import SwiftUI

/// The Settings window's look: a warm room for the pet. Cream paper, soft
/// peach, one berry-pink accent, rounded type. Every colour has a dark-mode
/// twin so the room stays cosy at night rather than turning into a lightbox.
enum Theme {
    static let paper = dynamic(light: 0xFBF3EA, dark: 0x221B19)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x2E2523)
    static let wash = dynamic(light: 0xFFE6D6, dark: 0x45302B)
    static let ink = dynamic(light: 0x3E2A22, dark: 0xF5E6DA)
    static let inkSoft = dynamic(light: 0x86665A, dark: 0xC9AC9C)
    static let line = dynamic(light: 0xEBDACB, dark: 0x4A3B37)
    /// Fills behind white text, so it is dark enough to read on.
    static let berry = dynamic(light: 0xC93D5A, dark: 0xE8637D)
    static let mint = dynamic(light: 0x2F8F68, dark: 0x6FD1A6)
    static let honey = dynamic(light: 0xB7791F, dark: 0xF2BE5C)
    static let alarm = dynamic(light: 0xB8412F, dark: 0xF28B77)
    /// Amber for a heads-up that isn't an error; deep enough to read as text
    /// on paper, where `honey` is too light.
    static let caution = dynamic(light: 0x8A5A08, dark: 0xF2BE5C)

    static let nsPaper = nsDynamic(light: 0xFBF3EA, dark: 0x221B19)

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: nsDynamic(light: light, dark: dark))
    }

    private static func nsDynamic(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}

/// A rounded sheet of the room's furniture: one level deep, never nested.
struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.10), radius: 8, y: 3)
    }
}

/// A settings row: a symbol in a peach bubble, a label, a caption, and the
/// control on the trailing edge.
struct RoomRow<Control: View>: View {
    let symbol: String
    let title: String
    var caption: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.berry)
                .frame(width: 30, height: 30)
                .background(Theme.wash, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.rounded(14, .medium)).foregroundStyle(Theme.ink)
                if let caption {
                    Text(caption).font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control
        }
    }
}

/// The pet's level and its way to the next, filling live as it's petted.
struct LevelBar: View {
    let level: Level
    /// The bar on a line of its own under the words, for narrow places.
    var stacked = false

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        levelText
                        Spacer(minLength: 4)
                        xpText
                    }
                    bar
                }
            } else {
                HStack(spacing: 8) {
                    levelText
                    bar
                    xpText
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Level \(level.number), \(level.xpIntoLevel) of \(level.xpForLevel) XP")
    }

    private var levelText: some View {
        Text("Level \(level.number)")
            .font(Theme.rounded(12, .bold))
            .foregroundStyle(Theme.berry)
            .fixedSize()
    }

    private var xpText: some View {
        Text("\(level.xpIntoLevel)/\(level.xpForLevel) XP")
            .font(Theme.rounded(11, .medium).monospacedDigit())
            .foregroundStyle(Theme.inkSoft)
            .fixedSize()
    }

    private var bar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surface)
                Capsule()
                    .fill(Theme.berry)
                    .frame(width: max(8, geo.size.width * level.progress))
                    .animation(.easeOut(duration: 0.3), value: level.progress)
            }
        }
        .frame(height: 8)
    }
}

/// The room's buttons: a soft capsule, berry when it is the thing to press.
struct SoftButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.rounded(13, .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(prominent ? Color.white : Theme.berry)
            .background(prominent ? Theme.berry : Theme.wash, in: Capsule())
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Lets the paper run under the title bar, so the window reads as one room
/// rather than a form with a grey lid.
struct RoomWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            window.backgroundColor = Theme.nsPaper
            window.toolbar = nil
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
