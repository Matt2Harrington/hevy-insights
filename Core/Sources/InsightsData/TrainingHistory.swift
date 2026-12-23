import Engine
import Foundation
import HevyKit

/// One exercise's sessions across the whole history.
public struct LiftHistory: Sendable, Equatable, Identifiable {
    public let templateID: String
    /// The title from the most recent workout that has the exercise.
    public let name: String
    /// Oldest first.
    public let sessions: [LiftSession]

    public var id: String { templateID }

    public init(templateID: String, name: String, sessions: [LiftSession]) {
        self.templateID = templateID
        self.name = name
        self.sessions = sessions
    }
}

/// Turns Hevy workouts into the sessions the Engine works on.
public enum TrainingHistory {
    /// How far back `mainLifts` looks, in days.
    public static let mainLiftWindowDays = 84

    /// One history per exercise template, ordered by name. A session is one workout's sets of
    /// that exercise (several entries of the same exercise in one workout merge into one session,
    /// in index order), dated at the workout's start. Sets with no reps are dropped; a missing
    /// weight counts as 0 kg (bodyweight). `SetType` maps to `SetKind` (normal, warmup, dropset,
    /// failure; unknown -> normal). Exercises left with no sets are dropped.
    public static func liftHistories(from workouts: [Workout]) -> [LiftHistory] {
        var names: [String: String] = [:]
        var sessions: [String: [LiftSession]] = [:]

        // Oldest first, so sessions come out in order and the latest title is the one kept.
        let oldestFirst = workouts.sorted { a, b in
            a.startTime != b.startTime ? a.startTime < b.startTime : a.id < b.id
        }
        for workout in oldestFirst {
            for (id, entries) in Dictionary(grouping: workout.exercises, by: \.exerciseTemplateID) {
                let sets = liftSets(of: id, in: workout)
                guard !sets.isEmpty else { continue }
                sessions[id, default: []].append(LiftSession(date: workout.startTime, sets: sets))
                names[id] = entries.max { $0.index < $1.index }?.title
            }
        }

        return sessions
            .map { id, sessions in LiftHistory(templateID: id, name: names[id] ?? "", sessions: sessions) }
            .sorted { a, b in a.name != b.name ? a.name < b.name : a.templateID < b.templateID }
    }

    /// The lifts worth analysing: those with at least `minimumSessions` sessions that have an
    /// estimable set (`OneRepMax.best(in:) != nil`) in the 12 weeks before `now`, most sessions
    /// in that window first (ties: name ascending), capped at `limit`.
    public static func mainLifts(
        from histories: [LiftHistory], now: Date, limit: Int = 8, minimumSessions: Int = 3
    ) -> [LiftHistory] {
        let windowStart = now.addingTimeInterval(-Double(mainLiftWindowDays) * 86_400)
        let counted = histories.map { history in
            let recent = history.sessions.filter {
                $0.date > windowStart && $0.date <= now && OneRepMax.best(in: $0) != nil
            }
            return (history: history, sessions: recent.count)
        }
        return counted
            .filter { $0.sessions >= minimumSessions }
            .sorted { a, b in
                if a.sessions != b.sessions { return a.sessions > b.sessions }
                if a.history.name != b.history.name { return a.history.name < b.history.name }
                return a.history.templateID < b.history.templateID
            }
            .prefix(max(limit, 0))
            .map(\.history)
    }

    /// Every session of the exercises whose primary muscle group is in `muscles`, oldest first;
    /// all exercises when `muscles` is nil. An exercise with no known template only counts when
    /// `muscles` is nil.
    public static func sessions(
        from workouts: [Workout], training muscles: Set<MuscleGroup>?, templates: [ExerciseTemplate]
    ) -> [LiftSession] {
        var histories = liftHistories(from: workouts)
        if let muscles {
            let primary = primaryMuscles(of: templates)
            histories = histories.filter { history in primary[history.templateID].map(muscles.contains) ?? false }
        }
        // The sort is stable, so two exercises from one workout stay in name order.
        return histories.flatMap(\.sessions).sorted { $0.date < $1.date }
    }

    /// Where a lift came in every workout that has it, oldest first. Work counts as being for the
    /// same muscles when its primary muscle group is one the lift trains, primarily or not.
    public static func placements(
        of templateID: String, in workouts: [Workout], templates: [ExerciseTemplate]
    ) -> [LiftPlacement] {
        guard let lift = templates.first(where: { $0.id == templateID }) else { return [] }
        // "Other" says nothing about what is trained, so it matches nothing.
        let muscles = Set([lift.primaryMuscleGroup] + lift.secondaryMuscleGroups).subtracting([.other])
        let primary = primaryMuscles(of: templates)
        return workouts.compactMap { workout -> LiftPlacement? in
            let entries = workout.exercises.filter { $0.exerciseTemplateID == templateID && $0.sets.contains { ($0.reps ?? 0) > 0 } }
            guard let place = entries.map(\.index).min() else { return nil }
            let sets = workout.exercises
                .filter { $0.index < place && primary[$0.exerciseTemplateID].map(muscles.contains) == true }
                .flatMap(\.sets)
                .count { $0.type != .warmup && ($0.reps ?? 0) > 0 }
            return LiftPlacement(date: workout.startTime, sameMuscleSetsBefore: sets)
        }
        .sorted { $0.date < $1.date }
    }

    /// Primary muscle group by template id.
    static func primaryMuscles(of templates: [ExerciseTemplate]) -> [String: MuscleGroup] {
        var primary: [String: MuscleGroup] = [:]
        for template in templates { primary[template.id] = template.primaryMuscleGroup }
        return primary
    }

    /// The sets of one exercise in one workout, in the order they were logged. Several entries of
    /// the same exercise are joined.
    static func liftSets(of templateID: String, in workout: Workout) -> [LiftSet] {
        workout.exercises
            .filter { $0.exerciseTemplateID == templateID }
            .sorted { $0.index < $1.index }
            .flatMap { exercise in exercise.sets.sorted { $0.index < $1.index }.compactMap(liftSet) }
    }

    private static func liftSet(_ set: WorkoutSet) -> LiftSet? {
        guard let reps = set.reps, reps > 0 else { return nil }
        return LiftSet(kind: kind(of: set.type), weightKg: set.weightKg ?? 0, reps: reps)
    }

    static func kind(of type: SetType) -> SetKind {
        switch type {
        case .warmup: .warmup
        case .dropset: .dropset
        case .failure: .failure
        case .normal, .unknown: .normal
        }
    }
}
