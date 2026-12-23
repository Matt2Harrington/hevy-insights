import SwiftUI

// The structure every screen shares: one scrolling surface with sections set apart by space.

/// A scrolling page. Its glow runs up behind the navigation bar and the clock, and content
/// scrolls away under both.
struct Page<Content: View>: View {
    var glow = Theme.glow
    @ViewBuilder let content: Content

    @State private var topInset: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.gap) {
                content
                Disclaimer()
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { topInset = $0 }
        .environment(\.pageTopInset, topInset)
        .pageStyle(glow: glow)
    }
}

extension EnvironmentValues {
    /// How far the top of the window is above the start of a page's content, for something at the
    /// top of a page that carries on behind the bars.
    @Entry var pageTopInset: CGFloat = 0
}

extension View {
    /// The backdrop and the text and control colours every screen starts from.
    func pageStyle(glow: Color = Theme.glow) -> some View {
        self
            .foregroundStyle(Theme.ink)
            .tint(Theme.accent)
            .scrollContentBackground(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .background { Backdrop(glow: glow).ignoresSafeArea() }
    }
}

/// The page colour with a glow at the top. Stays still while content scrolls over it.
private struct Backdrop: View {
    let glow: Color

    var body: some View {
        Theme.page
            .overlay(alignment: .top) {
                LinearGradient(gradient: .fading(glow), startPoint: .top, endPoint: .bottom)
                    .frame(height: 460)
            }
            .accessibilityHidden(true)
    }
}

extension Gradient {
    /// From `color` to nothing, easing at both ends so that no edge shows where it stops.
    static func fading(_ color: Color) -> Gradient {
        let steps = 10
        return Gradient(stops: (0...steps).map { step in
            let x = Double(step) / Double(steps)
            return Stop(color: color.opacity(1 - x * x * (3 - 2 * x)), location: x)
        })
    }
}

/// One section: its name, an optional explanation behind a question mark, and its content.
struct PageSection<Content: View>: View {
    var title: LocalizedStringResource?
    var symbol: String?
    var help: LocalizedStringResource?
    var spacing: CGFloat = 14
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if let title {
                SectionLabel(title: title, symbol: symbol, help: help)
            }
            content
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The name over a section: "Personal Records".
struct SectionLabel: View {
    let title: LocalizedStringResource
    var symbol: String?
    var help: LocalizedStringResource?
    /// Smaller for a group inside a section.
    var role = TextRole.title

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(Theme.medal)
                    .accessibilityHidden(true)
            }
            Text(title)
                .accessibilityAddTraits(.isHeader)
            if let help {
                Spacer(minLength: 8)
                HelpButton(text: help)
            }
        }
        .text(role)
    }
}

/// A question mark that explains the thing beside it.
struct HelpButton: View {
    let text: LocalizedStringResource
    @State private var isShown = false

    var body: some View {
        Button {
            isShown = true
        } label: {
            Image(systemName: "questionmark")
                .font(.caption2.bold())
                .foregroundStyle(Theme.label)
                .frame(width: 20, height: 20)
                .background(Theme.fill, in: .circle)
                .padding(8)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(-8)
        .accessibilityLabel("How this is worked out")
        .popover(isPresented: $isShown) {
            Text(text)
                .text(.detail)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 270, alignment: .leading)
                .padding(16)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// The standing reminder of what the feature is and is not.
struct Disclaimer: View {
    var body: some View {
        Text("Calls come from patterns in your own numbers, not causes. Training guidance only, not medical advice.")
            .text(.caption)
            .foregroundStyle(Theme.label)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 4)
            .padding(.bottom, 20)
    }
}

/// Marks the numbers on screen as made up.
struct DemoBadge: View {
    var body: some View {
        Text("Demo data")
            .text(.caption)
            .foregroundStyle(Theme.label)
            .fixedSize()
            .accessibilityLabel("Demo data. These numbers are made up.")
    }
}
