import SwiftUI

/// One thing that can be picked, in a row of chips, a row of tabs or a sheet.
struct Option<Value: Hashable>: Identifiable {
    let value: Value
    let title: LocalizedStringResource

    var id: Value { value }
}

/// A row of pills under a chart for choosing what it shows.
struct ChipPicker<Value: Hashable>: View {
    let options: [Option<Value>]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(options) { option in
                    let isSelected = option.value == selection
                    Button {
                        selection = option.value
                    } label: {
                        Text(option.title)
                            .text(.detail)
                            .foregroundStyle(isSelected ? Color.white : Theme.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(isSelected ? Theme.accent : Theme.fill, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .scrollIndicators(.hidden)
        // Chips run to both edges of the section, so a cut-off one says there are more.
        .padding(.horizontal, -Theme.margin)
        .sensoryFeedback(.selection, trigger: selection)
        .animation(.snappy(duration: 0.2), value: selection)
    }
}

/// Equal-width tabs across the top of a screen, with a blue line under the open one.
struct UnderlineTabs<Value: Hashable>: View {
    let options: [Option<Value>]
    @Binding var selection: Value
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .text(.body)
                        .foregroundStyle(isSelected ? Theme.accent : Theme.label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Theme.accent
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        // Covers up to the top of the window too, so nothing scrolls past above the tabs.
        .background(Theme.page, ignoresSafeAreaEdges: [.horizontal, .top])
        .sensoryFeedback(.selection, trigger: selection)
        .animation(.snappy(duration: 0.25), value: selection)
    }
}

/// The current choice in blue with a chevron. Opens a sheet of every choice.
struct OptionButton<Value: Hashable>: View {
    let title: LocalizedStringResource
    let options: [Option<Value>]
    @Binding var selection: Value
    /// Shown instead of the current choice, where naming it again would repeat what is beside it.
    var label: LocalizedStringResource?

    @State private var isChoosing = false

    var body: some View {
        Button {
            isChoosing = true
        } label: {
            HStack(spacing: 6) {
                Text(label ?? options.first { $0.value == selection }?.title ?? title)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .text(.body)
            .foregroundStyle(Theme.accent)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(title))
        .sheet(isPresented: $isChoosing) {
            OptionSheet(title: title, options: options, selection: $selection)
        }
    }
}

/// A short sheet: a title, and a white group of rows with a tick on the current one.
private struct OptionSheet<Value: Hashable>: View {
    let title: LocalizedStringResource
    let options: [Option<Value>]
    @Binding var selection: Value

    @State private var height: CGFloat = 320
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text(title)
                    .text(.body)
                    .padding(.top, 28)
                    .padding(.bottom, 16)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(options) { option in
                        OptionRow(title: option.title, isSelected: option.value == selection) {
                            selection = option.value
                            dismiss()
                        }
                        if option.id != options.last?.id {
                            Theme.hairline.frame(height: 1)
                        }
                    }
                }
                .background(Theme.page, in: .rect(cornerRadius: Theme.corner))
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 24)
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // A closed iPhone Duo keeps its right side clear for the camera and clock. A sheet this
        // short never reaches them, so it uses the full width and stays centred.
        .ignoresSafeArea(.container, edges: .horizontal)
        .foregroundStyle(Theme.ink)
        .presentationDetents([.height(min(height, 460))])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.fill)
    }
}

private struct OptionRow: View {
    let title: LocalizedStringResource
    let isSelected: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack {
                Text(title)
                    .text(.body)
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 15)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The filled blue button for the one main action.
struct PrimaryButtonStyle: ButtonStyle {
    /// True for the full-width button in a page, false for the small one in a bar or a row.
    var fillsWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .text(.body)
            .foregroundStyle(.white)
            .padding(.vertical, fillsWidth ? 11 : 7)
            .padding(.horizontal, 14)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .background(Theme.accent, in: .rect(cornerRadius: Theme.corner))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// The grey button for everything else.
struct QuietButtonStyle: ButtonStyle {
    var isDestructive = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .text(.body)
            .foregroundStyle(isDestructive ? Theme.destructive : Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
