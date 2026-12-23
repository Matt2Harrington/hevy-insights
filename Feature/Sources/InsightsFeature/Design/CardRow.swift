import SwiftUI

/// Large cards shown one at a time, the full width of their section. Each swipe moves one card on,
/// and a dot for each sits underneath. Every card is as tall as the tallest, so nothing below moves
/// while swiping.
struct CardRow<Data: RandomAccessCollection, Card: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder let card: (Data.Element) -> Card

    @State private var current: Data.Element.ID?
    @State private var width: CGFloat = 0

    /// Enough to keep the neighbours out of the margins while a card is at rest.
    private let spacing = Theme.margin * 2

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(data) { element in
                        card(element)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background { CardSurface() }
                            .frame(width: cardWidth)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            // A scroll view draws on into the safe area, which would show the next card behind a
            // tab bar at the side.
            .clipped()
            // To both edges of the section, as every sideways row does.
            .padding(.horizontal, -Theme.margin)
            if data.count > 1 { dots }
        }
        .sensoryFeedback(.selection, trigger: current) { old, new in old != nil && new != nil }
    }

    private var cardWidth: CGFloat {
        // Before the first measurement, something close to a phone's.
        width > 0 ? width - Theme.margin * 2 : 300
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(data) { element in
                Circle()
                    .fill(element.id == (current ?? data.first?.id) ? Theme.accent : Theme.barMuted)
                    .frame(width: 7, height: 7)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy(duration: 0.2), value: current)
        .accessibilityHidden(true)
    }
}

/// A rounded rectangle lit from its top corner, in the blue the page glows with.
private struct CardSurface: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
        shape
            .fill(LinearGradient(gradient: Theme.card, startPoint: .topLeading, endPoint: .bottomTrailing))
            .strokeBorder(
                LinearGradient(colors: [Theme.cardEdge, Theme.hairline], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1
            )
    }
}
