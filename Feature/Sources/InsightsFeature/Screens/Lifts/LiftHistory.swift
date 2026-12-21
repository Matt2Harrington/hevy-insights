import InsightsData
import SwiftUI

/// Every session of a lift, newest first: the workout it was in and the sets that were done.
struct LiftHistorySections: View {
    let name: String
    let log: [SessionLog]

    var body: some View {
        // Lazy, because a long history can run to hundreds of sessions.
        LazyVStack(spacing: Theme.band) {
            ForEach(log) { session in
                SessionSection(name: name, session: session)
            }
        }
    }
}

private struct SessionSection: View {
    let name: String
    let session: SessionLog

    var body: some View {
        PageSection(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.workoutTitle)
                    .text(.heading)
                Text(session.date, format: .dateTime.day().month(.abbreviated).year().hour().minute())
                    .text(.caption)
                    .foregroundStyle(Theme.label)
            }
            HStack(spacing: 12) {
                ExerciseBadge(size: 38)
                Text(name)
                    .text(.bodyStrong)
            }
            SetTable(columns: ["Weight & reps"], rows: rows)
        }
    }

    private var rows: [SetTable.Row] {
        let markers = SetMarker.markers(for: session.sets.map(\.kind))
        return zip(session.sets, markers).enumerated().map { index, entry in
            let (set, marker) = entry
            let reps = Format.inflected("^[\(set.reps) rep](inflect: true)")
            return SetTable.Row(
                id: index, marker: marker,
                cells: [SetTable.Cell(text: set.weightKg > 0 ? "\(Format.weight(set.weightKg)) × \(reps)" : reps)]
            )
        }
    }
}
