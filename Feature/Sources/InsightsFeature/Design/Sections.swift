import SwiftUI

// The structure every screen shares: a scrolling page of white sections with grey between them.

/// A scrolling page. The grey shows through wherever sections leave a gap, which is what draws
/// the bands between them, in one column or two.
struct Page<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.band) {
                content
                Disclaimer()
            }
            .background(Theme.fill, ignoresSafeAreaEdges: .horizontal)
        }
        // White above and grey below, so a short page ends in grey all the way down and pulling
        // any page past its top shows white.
        .background {
            VStack(spacing: 0) {
                Theme.page
                Theme.fill
            }
            .ignoresSafeArea()
        }
        .pageStyle()
    }
}

extension View {
    /// The page colour and the text and control colours every screen starts from.
    func pageStyle() -> some View {
        self
            .foregroundStyle(Theme.ink)
            .tint(Theme.accent)
            .scrollContentBackground(.hidden)
            .background(Theme.page.ignoresSafeArea())
    }
}

/// One white section: a grey label naming it, an optional explanation behind a question mark,
/// and its content.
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
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.page, ignoresSafeAreaEdges: .horizontal)
    }
}

/// The grey name over a group of rows: "Personal Records".
struct SectionLabel: View {
    let title: LocalizedStringResource
    var symbol: String?
    var help: LocalizedStringResource?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(Theme.medal)
                    .accessibilityHidden(true)
            }
            Text(title)
                .foregroundStyle(Theme.label)
                .accessibilityAddTraits(.isHeader)
            if let help {
                Spacer(minLength: 8)
                HelpButton(text: help)
            }
        }
        .text(.body)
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
                .background(Theme.hairline, in: .circle)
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

/// Marks the numbers on screen as made up. Sits in the toolbar.
struct DemoBadge: View {
    var body: some View {
        Text("Demo data")
            .text(.caption)
            .foregroundStyle(Theme.label)
            .fixedSize()
            .accessibilityLabel("Demo data. These numbers are made up.")
    }
}
