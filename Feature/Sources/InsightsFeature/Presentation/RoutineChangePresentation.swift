import Engine
import HevyKit
import InsightsData
import SwiftUI

@MainActor
struct RoutineChangePresentation {
    let title: LocalizedStringResource
    let explanation: LocalizedStringResource

    init(_ change: RoutineChange) {
        switch change.kind {
        case .staleStimulus:
            title = "Shift the rep range"
            explanation = "A different rep range, at a weight worked out from your current estimated one-rep max, so the lift is trained in a range you have not been repeating."
        case .frequency:
            title = "Add a second weekly session"
            explanation = "The lift is added to the end of another routine you already do, a little lighter than your current top set."
        case .fatigue:
            title = "Take a lighter week"
            explanation = "The same exercises and weights with about half the working sets. Use it for a week, then go back to your usual routine."
        case .order:
            title = "Do this lift first"
            explanation = "The lift moves to the front of the session, before other work has tired the same muscles. Nothing else changes."
        case .recovery, .nutrition, .bodyWeight:
            // Never built: none of these is something a routine can change.
            title = "No routine change"
            explanation = "This explanation is not about the routine."
        }
    }

    static func columns() -> [LocalizedStringResource] {
        ["Previous", Format.weightUnitName, "Reps"]
    }

    /// The new sets beside what they replace, the way Hevy shows a last workout while logging.
    /// Whatever differs is marked; a set the routine did not have is marked throughout.
    static func rows(_ diff: RoutineChange.ExerciseDiff) -> [SetTable.Row] {
        let markers = SetMarker.markers(for: diff.after.map { SetMarker.kind(of: $0.type) })
        return zip(diff.after, markers).enumerated().map { index, entry in
            let (set, marker) = entry
            let before = diff.before.indices.contains(index) ? diff.before[index] : nil
            let previous = before.map { line in
                [line.weightKg.map { Format.weight($0) }, reps(line)].compactMap(\.self).joined(separator: " × ")
            }
            return SetTable.Row(
                id: index, marker: marker,
                cells: [
                    SetTable.Cell(text: previous ?? "–", tone: .quiet),
                    SetTable.Cell(
                        text: set.weightKg.map { Format.weightNumber($0) } ?? "–",
                        tone: set.weightKg == before?.weightKg ? .strong : .changed
                    ),
                    SetTable.Cell(
                        text: reps(set) ?? "–", tone: before != nil && reps(set) == before.flatMap(reps) ? .strong : .changed
                    ),
                ]
            )
        }
    }

    /// "8–10" for a range, "8" for a fixed number, nil when the routine sets neither.
    private static func reps(_ set: RoutineChange.SetLine) -> String? {
        if let range = set.repRange, let low = range.start, let high = range.end, low != high { return "\(low)–\(high)" }
        return set.reps.map { "\($0)" }
    }
}
