import SwiftUI
import UIKit

/// Colours and measures, sampled from the Hevy app's own screenshots: a white page, one blue,
/// near-black navy text and pale grey labels. Where Hevy divides sections with grey bands, this
/// leaves space, so a screen reads as one surface under a glow that starts behind the clock.
///
/// Hevy's blue and grey are light for small text, so both darken when the person has asked the
/// system for more contrast. Green and amber are kept for status, always next to an icon or an
/// arrow and never alone.
enum Theme {
    /// Buttons, selected chips, links, record values and chart marks.
    static let accent = Color(light: 0x008CFF, dark: 0x1A96FF, lightContrast: 0x0062C4, darkContrast: 0x6BBBFF)

    static let page = Color(light: 0xFFFFFF, dark: 0x000000)
    /// The colour the top of a page starts from before it fades into `page`.
    static let glow = Color(light: 0xDAEBFF, dark: 0x0B2645)
    /// Tiles, unselected chips, striped table rows and quiet buttons. Clear enough for the glow to
    /// show through, like every other surface.
    static let fill = Color.ink(light: 0.05, dark: 0.11)
    /// A large card, from the corner it is lit from to the far one. It settles early, so that small
    /// grey text sits on the quiet part.
    static let card = Gradient(stops: [
        .init(color: Color(light: 0xB9D9FF, dark: 0x1B5491), location: 0),
        .init(color: Color(light: 0xE3F0FF, dark: 0x12304F), location: 0.4),
        .init(color: Color(light: 0xF3F8FF, dark: 0x111A26), location: 1),
    ])
    static let cardEdge = Color(light: 0x9CC9FF, dark: 0x3F7FC4)
    /// Row separators and gridlines.
    static let hairline = Color.ink(light: 0.09, dark: 0.17, lightContrast: 0.3, darkContrast: 0.39)

    static let ink = Color(light: 0x0B1526, dark: 0xFFFFFF)
    /// Section labels, captions and descriptions.
    static let label = Color(light: 0x82888F, dark: 0x98989F, lightContrast: 0x555B62, darkContrast: 0xC7C7CC)

    /// Bars that give context to the one that matters.
    static let barMuted = Color(light: 0xDCDFE3, dark: 0x3A3A3C, lightContrast: 0x9BA1A8, darkContrast: 0x7C7C80)
    /// A wash behind the plot: the usual range, or the weeks being judged.
    static let wash = Color.ink(light: 0.06, dark: 0.06)

    static let good = Color(light: 0x4FA82B, dark: 0x6CC640, lightContrast: 0x2F7212)
    static let warning = Color(light: 0xEEA802, dark: 0xF8B827, lightContrast: 0x9A6500)
    static let destructive = Color(light: 0xE5484D, dark: 0xFF6369)
    /// The medal beside personal records.
    static let medal = Color(light: 0xF8C21C, dark: 0xF8C21C)

    /// Space between the edge of the window and content.
    static let margin: CGFloat = 16
    /// Space between two sections, on top of their own padding, and between two columns of them.
    static let gap: CGFloat = 12
    static let corner: CGFloat = 12
    static let cardCorner: CGFloat = 26
}

extension Color {
    /// A colour with its own value for each appearance, from 0xRRGGBB. The contrast values are
    /// used when Increase Contrast is on, and fall back to the ordinary ones.
    init(light: UInt32, dark: UInt32, lightContrast: UInt32? = nil, darkContrast: UInt32? = nil) {
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let ordinary = isDark ? dark : light
            guard traits.accessibilityContrast == .high else { return UIColor(rgb: ordinary) }
            return UIColor(rgb: (isDark ? darkContrast : lightContrast) ?? ordinary)
        })
    }

    /// The text colour at a strength for each appearance, for surfaces that let what is behind
    /// them show. The contrast values work as above.
    fileprivate static func ink(
        light: CGFloat, dark: CGFloat, lightContrast: CGFloat? = nil, darkContrast: CGFloat? = nil
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let ordinary = isDark ? dark : light
            let strong = (isDark ? darkContrast : lightContrast) ?? ordinary
            return UIColor(rgb: isDark ? 0xFFFFFF : 0x0B1526)
                .withAlphaComponent(traits.accessibilityContrast == .high ? strong : ordinary)
        })
    }
}

extension UIColor {
    fileprivate convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension View {
    /// Fades and lifts a section into place when it first appears, in sequence by `order`.
    func entrance(order: Int) -> some View {
        modifier(Entrance(order: order))
    }
}

private struct Entrance: ViewModifier {
    let order: Int
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown || reduceMotion ? 0 : 10)
            .animation(.smooth(duration: 0.35).delay(Double(order) * 0.04), value: isShown)
            .onAppear { isShown = true }
    }
}
