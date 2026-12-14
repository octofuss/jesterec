import SwiftUI
import CoreText

/// jesterec design system: white, sage and pastel red only. Every rounded rectangle uses
/// Apple's continuous-corner squircle (`RoundedRectangle(style: .continuous)`).
enum J {
    // white
    static let paper = Color(hex: 0xFFFFFF)
    static let paper2 = Color(hex: 0xFAFAF7)
    static let ink = Color(hex: 0x252923)
    static let ink2 = Color(hex: 0x252923, alpha: 0.64)
    static let ink3 = Color(hex: 0x252923, alpha: 0.42)
    static let hairline = Color(hex: 0x252923, alpha: 0.08)
    // sage
    static let sage = Color(hex: 0xA3B8A0)
    static let sageSoft = Color(hex: 0xDCE7D9)
    static let sagePale = Color(hex: 0xEEF3EC)
    static let sageDark = Color(hex: 0x657D65)
    // pastel red
    static let red = Color(hex: 0xE9A3A0)
    static let redSoft = Color(hex: 0xF5D5D1)
    static let redPale = Color(hex: 0xFBECEA)
    static let redDark = Color(hex: 0xA95F5C)

    // continuous-corner radii
    static let rXS: CGFloat = 8
    static let rSM: CGFloat = 11
    static let rTile: CGFloat = 15
    static let rMD: CGFloat = 18
    static let rLG: CGFloat = 24

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.72)
    static let ease = Animation.easeOut(duration: 0.25)

    static func mark(_ size: CGFloat) -> Font { .custom("InstrumentSerif-Regular", size: size) }
    static func markItalic(_ size: CGFloat) -> Font { .custom("InstrumentSerif-Italic", size: size) }

    /// Registers the bundled Instrument Serif fonts for this process.
    static func registerFonts() {
        for name in ["InstrumentSerif-Regular", "InstrumentSerif-Italic"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// A squircle shape with the app's radii.
func Squircle(_ r: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }

/// Translucent white "glass" card.
struct GlassCard: ViewModifier {
    var radius: CGFloat = J.rLG
    var padding: CGFloat = 14
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                Squircle(radius)
                    .fill(.ultraThinMaterial)
                    .overlay(Squircle(radius).fill(J.paper.opacity(0.66)))
            )
            .overlay(Squircle(radius).strokeBorder(J.paper.opacity(0.95), lineWidth: 1))
            .shadow(color: J.ink.opacity(0.05), radius: 1, y: 1)
            .shadow(color: J.ink.opacity(0.08), radius: 14, y: 8)
    }
}

extension View {
    func glassCard(radius: CGFloat = J.rLG, padding: CGFloat = 14) -> some View { modifier(GlassCard(radius: radius, padding: padding)) }
}

/// Spring-y press feedback used by every button.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(J.spring, value: configuration.isPressed)
    }
}

/// Small uppercase section label.
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(J.ink3)
    }
}
