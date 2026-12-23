import InsightsData
import SwiftUI

/// A suggested change laid out as Hevy's routine editor: the new sets, with what they replace
/// beside them. Save posts it to Hevy as a new routine; the one it was copied from is never edited.
struct RoutineChangeView: View {
    let change: RoutineChange
    let model: InsightsModel

    @State private var isSaving = false
    @State private var outcome: InsightsModel.SaveOutcome?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let presentation = RoutineChangePresentation(change)
        NavigationStack {
            Page {
                if outcome != nil || model.showsDemo {
                    PageSection {
                        SaveOutcomeNote(outcome: outcome)
                    }
                }
                PageSection {
                    Text(change.draft.title)
                        .text(.title)
                    Note("A copy of “\(change.sourceTitle)”. The original stays exactly as it is, and everything not shown here is copied unchanged.")
                }
                ForEach(change.diffs) { diff in
                    ExerciseSection(diff: diff)
                }
                PageSection(title: "Why this change", spacing: 8) {
                    Text(presentation.title)
                        .text(.heading)
                    Note(presentation.explanation)
                }
            }
            .navigationTitle("New Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlainToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Text(wasSaved ? "Close" : "Cancel")
                            .text(.body)
                            .foregroundStyle(Theme.accent)
                            .fixedSize()
                    }
                    .buttonStyle(.plain)
                }
                PlainToolbarItem(placement: .confirmationAction) {
                    SaveButton(isSaving: isSaving, wasSaved: wasSaved, save: save)
                        .disabled(isSaving || wasSaved || model.showsDemo)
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

private struct SaveButton: View {
    let isSaving: Bool
    let wasSaved: Bool
    let save: () -> Void

    var body: some View {
        Button(action: save) {
            Text(wasSaved ? "Saved" : "Save")
                .fixedSize()
                .opacity(isSaving ? 0 : 1)
                .overlay {
                    if isSaving { ProgressView().tint(.white) }
                }
        }
        .buttonStyle(PrimaryButtonStyle(fillsWidth: false))
        .accessibilityHint("Saves to Hevy as a new routine")
    }
}

private struct ExerciseSection: View {
    let diff: RoutineChange.ExerciseDiff

    var body: some View {
        PageSection {
            HStack(spacing: 12) {
                ExerciseBadge(size: 38)
                Text(diff.name)
                    .text(.heading)
                    .foregroundStyle(Theme.accent)
            }
            if diff.before.isEmpty {
                Note("Added to this routine.")
            } else if let place = diff.movedFrom {
                Note("Moved to the front. It was exercise \(place).")
            } else if diff.after.count < diff.before.count {
                Note("^[\(diff.after.count) set](inflect: true) instead of \(diff.before.count).")
            }
            SetTable(
                columns: RoutineChangePresentation.columns(), rows: RoutineChangePresentation.rows(diff), alignment: .center
            )
        }
    }
}

private struct SaveOutcomeNote: View {
    let outcome: InsightsModel.SaveOutcome?

    var body: some View {
        switch outcome {
        case .saved(let title):
            StatusLabel(
                status: StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.good),
                text: "Saved to Hevy as “\(title)”. You will find it with your routines, and Today will show how the lift does with it."
            )
            .text(.detail)
        case .failed(let message):
            StatusLabel(status: .caution, text: message)
                .text(.detail)
        case nil:
            Note("This is demo data, so there is no account to save to. Connect Hevy in the Sources tab to save changes to your own routines.")
        }
    }
}
