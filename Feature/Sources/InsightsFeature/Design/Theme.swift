import SwiftUI
import UIKit

/// Colours and measures, sampled from the Hevy app's own screenshots: a white page, one blue,
/// near-black navy text, pale grey labels, and grey bands that divide one section from the next.
///
/// Hevy's blue and grey are light for small text, so both darken when the person has asked the
/// system for more contrast. Green and amber are kept for status, always next to an icon or an
/// arrow and never alone.
enum Theme {
    /// Buttons, selected chips, links, record values and chart marks.
    static let accent = Color(light: 0x008CFF, dark: 0x1A96FF, lightContrast: 0x0062C4, darkContrast: 0x6BBBFF)

    static let page = Color(light: 0xFFFFFF, dark: 0x000000)
    /// The band between sections, unselected chips, striped table rows and quiet buttons.
    static let fill = Color(light: 0xF2F4F7, dark: 0x1C1C1E)
    /// Row separators, tile borders and gridlines.
    static let hairline = Color(light: 0xE9EBEE, dark: 0x2C2C2E, lightContrast: 0xB4B9BF, darkContrast: 0x636366)

    static let ink = Color(light: 0x0B1526, dark: 0xFFFFFF)
    /// Section labels, captions and descriptions.
    static let label = Color(light: 0x82888F, dark: 0x98989F, lightContrast: 0x555B62, darkContrast: 0xC7C7CC)

    /// Bars that give context to the one that matters.
    static let barMuted = Color(light: 0xDCDFE3, dark: 0x3A3A3C, lightContrast: 0x9BA1A8, darkContrast: 0x7C7C80)
    /// A wash behind the plot: the usual range, or the weeks being judged.
    static let wash = Color(light: 0x0B1526, dark: 0xFFFFFF).opacity(0.06)

    static let good = Color(light: 0x4FA82B, dark: 0x6CC640, lightContrast: 0x2F7212)
    static let warning = Color(light: 0xEEA802, dark: 0xF8B827, lightContrast: 0x9A6500)
    static let destructive = Color(light: 0xE5484D, dark: 0xFF6369)
    /// The medal beside personal records.
    static let medal = Color(light: 0xF8C21C, dark: 0xF8C21C)

    /// Space between the edge of the window and content.
    static let margin: CGFloat = 16
    /// Height of the grey band between two sections, and the gap between two columns of them.
    static let band: CGFloat = 12
    static let corner: CGFloat = 8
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
