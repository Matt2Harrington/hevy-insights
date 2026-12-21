import InsightsData
import SwiftUI

/// Before and after of a suggested routine change, with one button to save it to Hevy as a
/// new routine. The routine it was copied from is never edited.
struct RoutineChangeView: View {
    let change: RoutineChange
    let liftName: String
    let model: InsightsModel

    @State private var isSaving = false
    @State private var outcome: InsightsModel.SaveOutcome?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let presentation = RoutineChangePresentation(change)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(presentation.title)
                            .font(.title2.bold())
                        Text(presentation.explanation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("New routine")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(change.draft.title)
                            .font(.headline)
                        Text("A copy of “\(change.sourceTitle)”. The original stays exactly as it is.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .card()
                    ForEach(change.diffs) { diff in
                        DiffCard(diff: diff)
                    }
                    SaveOutcomeNote(outcome: outcome, isDemo: model.showsDemo)
                }
            }
            .contentMargins(16, for: .scrollContent)
            .pageBackground()
            .safeAreaInset(edge: .bottom) {
                SaveBar(
                    isSaving: isSaving, wasSaved: wasSaved, canSave: !model.showsDemo,
                    save: save, done: { dismiss() }
                )
            }
            .navigationTitle(liftName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .sensoryFeedback(.success, trigger: wasSaved)
    }

    private var wasSaved: Bool {
        if case .saved = outcome { true } else { false }
    }

    private func save() {
        isSaving = true
        Task {
            outcome = await model.save(change)
            isSaving = false
        }
    }
}

private struct DiffCard: View {
    let diff: RoutineChange.ExerciseDiff

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(diff.name)
                .font(.headline)
            HStack(alignment: .top, spacing: 12) {
                SetColumn(
                    title: "Before",
                    lines: RoutineChangePresentation.lines(diff.before),
                    emptyNote: "Not in this routine",
                    isAfter: false
                )
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                    .padding(.top, 22)
                    .accessibilityHidden(true)
                SetColumn(
                    title: "After",
                    lines: RoutineChangePresentation.lines(diff.after),
                    emptyNote: "Removed",
                    isAfter: true
                )
            }
        }
        .card()
    }
}

private struct SetColumn: View {
    let title: LocalizedStringResource
    let lines: [String]
    let emptyNote: LocalizedStringResource
    let isAfter: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            if lines.isEmpty {
                Text(emptyNote)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.subheadline.weight(isAfter ? .semibold : .regular))
                    .monospacedDigit()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceRaised, in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

private struct SaveOutcomeNote: View {
    let outcome: InsightsModel.SaveOutcome?
    let isDemo: Bool

    var body: some View {
        switch outcome {
        case .saved(let title):
            StatusLabel(
                status: StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.good),
                text: "Saved to Hevy as “\(title)”. You will find it with your routines."
            )
            .font(.subheadline)
            .card()
        case .failed(let message):
            StatusLabel(status: .caution, text: message)
                .font(.subheadline)
                .card()
        case nil:
            if isDemo {
                Text("This is demo data, so there is no account to save to. Connect Hevy in the Sources tab to save changes to your own routines.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SaveBar: View {
    let isSaving: Bool
    let wasSaved: Bool
    let canSave: Bool
    let save: () -> Void
    let done: () -> Void

    var body: some View {
        Button(action: wasSaved ? done : save) {
            if isSaving {
                ProgressView()
                    .tint(.white)
            } else {
                Text(wasSaved ? "Done" : "Save to Hevy as a new routine")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(isSaving || (!canSave && !wasSaved))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}
