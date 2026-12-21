import SwiftUI
import UIKit

/// Colours and measures, matched to the Hevy app's exercise and statistics screens: one blue
/// accent, a plain white page (black in dark mode) with sections divided by hairlines rather
/// than floating cards, grey tiles for grouped numbers, and system type.
///
/// Chart marks use a blue that was checked for contrast against white and against a dark
/// grey; black, the dark page, only widens that contrast.
/// Green and amber are kept for status, always next to an icon and a label.
enum Theme {
    /// Buttons, selected chips, links.
    static let accent = Color(light: 0x1D83EA, dark: 0x1D83EA)

    static let page = Color(light: 0xFFFFFF, dark: 0x000000)
    /// What a chart sits on. The same as the page: sections are not raised off it.
    static let surface = page
    /// A tile inside a section, an unselected chip, a selected row.
    static let surfaceRaised = Color(light: 0xF2F4F7, dark: 0x1C1C1E)
    static let hairline = Color(light: 0x0B0B0B, dark: 0xFFFFFF).opacity(0.10)

    /// The one data colour.
    static let series = Color(light: 0x257DE0, dark: 0x338CED)
    /// Context bars beside the one that matters.
    static let seriesMuted = Color(light: 0x84B9F3, dark: 0x1757AC)
    static let grid = Color(light: 0xE7E7E7, dark: 0x303030)
    static let axis = Color(light: 0xC2C2C2, dark: 0x474747)
    /// Axis labels, reference lines and legends.
    static let chartInk = Color(light: 0x666666, dark: 0x9C9C9C)
    /// A wash behind the plot: the usual range, or the weeks being judged.
    static let band = Color(light: 0x0B0B0B, dark: 0xFFFFFF).opacity(0.07)

    static let good = Color(light: 0x0AAC23, dark: 0x0AAC23)
    static let warning = Color(light: 0xFBB315, dark: 0xFBB315)
    static let neutral = Color(light: 0x83898F, dark: 0x83898F)

    static let cardRadius: CGFloat = 12
    /// Sections stack with no gap: the hairline under each one divides them.
    static let gap: CGFloat = 0
    /// Space between two columns of sections on a wide window.
    static let columnGap: CGFloat = 32
}

extension Color {
    /// A colour with its own value for each appearance, from 0xRRGGBB.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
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
    /// One section of a screen: flat on the page, full width, with a hairline beneath it.
    func card() -> some View {
        self
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) {
                Theme.hairline.frame(height: 1)
            }
    }

    /// Fades and lifts a panel into place when it first appears, in sequence by `order`.
    func entrance(order: Int) -> some View {
        modifier(Entrance(order: order))
    }

    /// The page colour behind every screen.
    func pageBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.page.ignoresSafeArea())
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

/// The full-width blue button used for the one main action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Theme.accent.opacity(isEnabled ? 1 : 0.4), in: .rect(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A quieter button for a second action: a tint of its own colour behind accent text.
struct SecondaryButtonStyle: ButtonStyle {
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isDestructive ? Color.red : Theme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background((isDestructive ? Color.red : Theme.accent).opacity(0.12), in: .rect(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
