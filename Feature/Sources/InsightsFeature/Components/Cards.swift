import Engine
import SwiftUI

/// The heading of a card.
struct CardTitle: View {
    let text: LocalizedStringResource
    var caption: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.headline)
            if let caption {
                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A status as an icon in its colour next to plain text. Colour never carries it alone.
struct StatusLabel: View {
    let status: StatusStyle
    let text: LocalizedStringResource

    var body: some View {
        // A plain row, not a Label: a Label leaves a wide gap after the icon and wraps its title early.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: status.symbol)
                .foregroundStyle(status.tint)
                .accessibilityHidden(true)
            Text(text)
        }
    }
}

/// Three dots, lit from the left, with the level spelled out next to them.
struct ConfidenceBadge: View {
    let confidence: Confidence

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Confidence.allCases, id: \.self) { step in
                    Circle()
                        .fill(.primary.opacity(step <= confidence ? 0.85 : 0.18))
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            Text(confidence.label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }
}

struct ChipOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: LocalizedStringResource

    var id: Value { value }
}

/// A row of pills for choosing what a chart shows, placed under the chart as Hevy does.
struct ChipPicker<Value: Hashable>: View {
    let options: [ChipOption<Value>]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    let isSelected = option.value == selection
                    Button {
                        selection = option.value
                    } label: {
                        Text(option.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(isSelected ? Theme.accent : Theme.surfaceRaised, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: selection)
        .animation(.snappy(duration: 0.2), value: selection)
    }
}

/// A headline number with what it is and one line of context.
struct StatTile: View {
    let label: LocalizedStringResource
    let value: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold())
                .contentTransition(.numericText())
            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        // Fills its grid cell, so tiles in a row end up the same height.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.surfaceRaised, in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// The reading above a chart: the latest value, or the one under the finger.
struct ChartReadout: View {
    let value: String
    let caption: Text

    var body: some View {
        // Hevy's chart heading: the number in bold with what it is beside it in blue. The two
        // stack when they do not fit on one line.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                number
                context
            }
            VStack(alignment: .leading, spacing: 2) {
                number
                context
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var number: some View {
        Text(value)
            .font(.title3.bold())
            .contentTransition(.numericText())
            .fixedSize()
    }

    private var context: some View {
        caption
            .font(.subheadline)
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
    }
}

/// Marks the numbers on screen as made up. Sits in the toolbar.
struct DemoBadge: View {
    var body: some View {
        Label {
            Text("Demo data")
        } icon: {
            Image(systemName: "testtube.2")
                .foregroundStyle(Theme.warning)
        }
        .font(.caption.weight(.semibold))
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 4)
        .accessibilityLabel("Demo data. These numbers are made up.")
    }
}

/// A sync problem, shown above the last good data.
struct SyncNotice: View {
    let message: LocalizedStringResource

    var body: some View {
        Label {
            Text(message)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
        }
        .font(.footnote)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceRaised, in: .rect(cornerRadius: 10))
        .padding(.top, 12)
    }
}

/// The standing reminder of what the feature is and is not.
struct Disclaimer: View {
    var body: some View {
        Text("Calls come from patterns in your own numbers, not causes. Training guidance only, not medical advice.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16)
    }
}
