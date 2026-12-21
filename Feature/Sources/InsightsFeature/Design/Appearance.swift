import SwiftUI

/// What a host can change about how the feature looks.
public struct InsightsAppearance: Equatable, Sendable {
    /// The family name of a font the host app has registered. Nil uses the system font.
    ///
    /// Hevy ships its own typeface. The feature does not bundle a copy, so inside the Hevy app
    /// this one name is what makes its text match the screens around it.
    public var fontFamily: String?

    public init(fontFamily: String? = nil) {
        self.fontFamily = fontFamily
    }
}

extension EnvironmentValues {
    @Entry var insightsAppearance = InsightsAppearance()
}

extension View {
    /// Sets the look of every Insights screen inside this view.
    public func insightsAppearance(_ appearance: InsightsAppearance) -> some View {
        environment(\.insightsAppearance, appearance)
    }

    /// The font for a piece of text, by the job it does. Scales with Dynamic Type.
    func text(_ role: TextRole) -> some View {
        modifier(TextRoleModifier(role: role))
    }
}

/// Every size and weight of text in the feature.
enum TextRole {
    /// The daily call.
    case hero
    /// The name of the thing a screen is about.
    case title
    /// The number that heads a chart, an exercise or workout name.
    case heading
    case body
    case bodyStrong
    /// Descriptions under a row or heading.
    case detail
    case caption
    /// Chart axes and table column names.
    case micro

    var style: Font.TextStyle {
        switch self {
        case .hero: .title
        case .title: .title3
        case .heading: .headline
        case .body, .bodyStrong: .callout
        case .detail: .subheadline
        case .caption: .footnote
        case .micro: .caption2
        }
    }

    /// The size of `style` at the default text size, for a font that is not the system's.
    var size: CGFloat {
        switch self {
        case .hero: 28
        case .title: 20
        case .heading: 17
        case .body, .bodyStrong: 16
        case .detail: 15
        case .caption: 13
        case .micro: 11
        }
    }

    var weight: Font.Weight {
        switch self {
        case .hero, .title, .heading: .bold
        case .bodyStrong: .semibold
        case .body, .detail, .caption, .micro: .regular
        }
    }
}

private struct TextRoleModifier: ViewModifier {
    let role: TextRole
    @Environment(\.insightsAppearance) private var appearance

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: Font {
        let base = appearance.fontFamily.map { Font.custom($0, size: role.size, relativeTo: role.style) }
        return (base ?? .system(role.style)).weight(role.weight)
    }
}
