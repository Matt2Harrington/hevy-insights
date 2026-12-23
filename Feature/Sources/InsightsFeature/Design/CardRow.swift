import SwiftUI

/// Cards side by side that snap into place as they are swiped, with the edge of the next one
/// showing and a dot for each underneath. Every card is as tall as the tallest, so nothing below
/// moves while swiping.
struct CardRow<Data: RandomAccessCollection, Card: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder let card: (Data.Element) -> Card

    @State private var current: Data.Element.ID?
    @State private var width: CGFloat = 0

    /// How much of the next card shows.
    private let peek: CGFloat = 28
    private let spacing: CGFloat = 12
    /// Wide enough for a phone. On anything wider, more than one shows.
    private let widest: CGFloat = 400

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(data) { element in
                        card(element)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
                            .frame(width: cardWidth)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            // To both edges of the section, as every sideways row does.
            .padding(.horizontal, -Theme.margin)
            if data.count > 1 { dots }
        }
        .sensoryFeedback(.selection, trigger: current) { old, new in old != nil && new != nil }
    }

    private var cardWidth: CGFloat {
        // Before the first measurement, something close to a phone's.
        guard width > 0 else { return 300 }
        let whole = width - Theme.margin * 2
        return min(data.count > 1 ? whole - peek : whole, widest)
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
