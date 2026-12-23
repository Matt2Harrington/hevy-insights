import InsightsData
import SwiftUI

/// The routine that is likely next, or the one the person picked.
struct PlanSection: View {
    let plan: PlannedSession?
    let wasPicked: Bool
    let routines: [RoutineChoice]
    let nextMedals: [NextMedal]
    let isBackingOff: Bool
    @Binding var plannedRoutineID: String?

    var body: some View {
        let withinReach = medalsWithinReach
        PageSection {
            HStack {
                SectionLabel(title: "Today's session")
                Spacer(minLength: 8)
                if !routines.isEmpty {
                    OptionButton(title: "Today's session", options: options, selection: $plannedRoutineID, label: "Change")
                }
            }
            if let plan {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.title)
                        .text(.heading)
                    DividedRows(data: plan.exercises) { exercise in
                        PlanRow(exercise: exercise, medal: isBackingOff ? nil : withinReach[exercise.templateID])
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
                if isBackingOff, !withinReach.isEmpty {
                    Note("A medal is within reach in this session, but today's call is to back off. Save the attempt for another day.")
                }
                if !wasPicked {
                    Note("A suggestion: the routine you have gone longest without. Hevy has no schedule to read, so change it if you are doing something else.")
                }
            } else {
                Note("No routine used in the last 4 weeks, so there is no session to suggest. Training load above covers all your training.")
            }
        }
    }

    /// By template id, for the exercises in the plan.
    private var medalsWithinReach: [String: NextMedal] {
        let planned = Set(plan?.exercises.map(\.templateID) ?? [])
        let medals = nextMedals.filter { $0.next.isWithinReach && planned.contains($0.id.liftID) }
        return Dictionary(medals.map { ($0.id.liftID, $0) }) { first, _ in first }
    }

    private var options: [Option<String?>] {
        [Option(value: nil, title: "Suggested")] + routines.map { Option(value: $0.id, title: "\($0.title)") }
    }
}

private struct PlanRow: View {
    let exercise: PlannedSession.Exercise
    /// The medal this exercise could earn today, when one is within reach.
    let medal: NextMedal?

    var body: some View {
        HStack(spacing: 12) {
            ExerciseBadge(size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .text(.body)
                Text(summary)
                    .text(.detail)
                    .foregroundStyle(Theme.label)
                if let medal {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Image(systemName: "medal.fill")
                            .foregroundStyle(Theme.medal)
                            .accessibilityHidden(true)
                        Text("\(String(localized: NextMedalPresentation(medal).targets)) for a medal")
                    }
                    .text(.caption)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    /// Sets, reps and weight, leaving out whatever the routine does not set.
    private var summary: String {
        var parts = [Format.inflected("^[\(exercise.sets) set](inflect: true)")]
        if let reps = exercise.reps { parts.append(Format.inflected("^[\(reps) rep](inflect: true)")) }
        if let weight = exercise.weightKg, weight > 0 { parts.append(Format.weight(weight)) }
        return parts.joined(separator: " · ")
    }
}
