import Engine
import Foundation
import HevyKit

/// One medal: a personal record, and the exercise and workout it came from.
public struct Medal: Sendable, Equatable, Identifiable {
    public struct ID: Hashable, Sendable {
        public let workoutID: String
        public let templateID: String
        public let kind: RecordKind
    }

    public let id: ID
    public let exercise: String
    public let muscle: MuscleGroup?
    public let workoutTitle: String
    public let mark: RecordMark
}

/// Hevy marks a record with a medal in the app, but its API does not return them, so they are
/// worked out again from the workouts.
public enum MedalCase {
    /// Every medal ever earned, newest first.
    public static func medals(
        from workouts: [Workout], templates: [ExerciseTemplate], calendar: Calendar = .current
    ) -> [Medal] {
        let templates = Dictionary(templates.map { ($0.id, $0) }) { first, _ in first }
        let titles = Dictionary(workouts.map { ($0.id, $0.title) }) { first, _ in first }

        var names: [String: String] = [:]
        var sessions: [String: [PerformedSession]] = [:]
        let oldestFirst = workouts.sorted { a, b in
            a.startTime != b.startTime ? a.startTime < b.startTime : a.id < b.id
        }
        for workout in oldestFirst {
            // An exercise entered twice in one workout is one session.
            for (id, entries) in Dictionary(grouping: workout.exercises, by: \.exerciseTemplateID) {
                let ordered = entries.sorted { $0.index < $1.index }
                sessions[id, default: []].append(
                    PerformedSession(id: workout.id, date: workout.startTime, sets: ordered.flatMap(\.sets).map(performed))
                )
                names[id] = ordered.last?.title
            }
        }

        let medals = sessions.flatMap { id, sessions in
            RecordHistory
                .marks(of: sessions, style: style(ofType: templates[id]?.type), calendar: calendar)
                .map { mark in
                    Medal(
                        id: Medal.ID(workoutID: mark.sessionID, templateID: id, kind: mark.kind),
                        exercise: names[id] ?? templates[id]?.title ?? "", muscle: templates[id]?.primaryMuscleGroup,
                        workoutTitle: titles[mark.sessionID] ?? "", mark: mark
                    )
                }
        }
        return medals.sorted { a, b in
            if a.mark.date != b.mark.date { return a.mark.date > b.mark.date }
            if a.exercise != b.exercise { return a.exercise < b.exercise }
            if a.id.templateID != b.id.templateID { return a.id.templateID < b.id.templateID }
            return order(a.id.kind) < order(b.id.kind)
        }
    }

    /// Hevy's exercise types. One this client does not know is read as weight and reps, which
    /// earns nothing unless both were logged.
    static func style(ofType type: String?) -> ExerciseStyle {
        switch type {
        case "reps_only", "bodyweight_assisted_reps": .reps
        case "bodyweight_reps": .weightedBodyweight
        case "duration": .duration
        case "weight_duration": .weightAndDuration
        case "distance_duration": .distanceAndDuration
        case "short_distance_weight": .weightAndDistance
        default: .weightAndReps
        }
    }

    private static func order(_ kind: RecordKind) -> Int { RecordKind.allCases.firstIndex(of: kind) ?? 0 }

    private static func performed(_ set: WorkoutSet) -> PerformedSet {
        PerformedSet(
            kind: TrainingHistory.kind(of: set.type), weightKg: set.weightKg ?? 0, reps: set.reps ?? 0,
            distanceMeters: set.distanceMeters ?? 0, seconds: set.durationSeconds ?? 0
        )
    }
}
