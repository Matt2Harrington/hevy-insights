import Foundation
import HevyKit

/// A routine read as the session someone is about to do.
public struct PlannedSession: Sendable, Equatable, Identifiable {
    public struct Exercise: Sendable, Equatable, Identifiable {
        public let templateID: String
        public let name: String
        /// Non-warmup sets.
        public let sets: Int
        /// The first non-warmup set's reps, else the start of its rep range.
        public let reps: Int?
        /// The first non-warmup set's weight.
        public let weightKg: Double?
        /// Unique within the session even when an exercise appears twice.
        public var id: String

        public init(templateID: String, name: String, sets: Int, reps: Int?, weightKg: Double?, id: String) {
            self.templateID = templateID
            self.name = name
            self.sets = sets
            self.reps = reps
            self.weightKg = weightKg
            self.id = id
        }
    }

    public let routineID: String
    public let title: String
    /// Routine order. Exercises with no non-warmup sets are left out.
    public let exercises: [Exercise]
    /// Primary muscle groups of its exercises. Empty when no template is known.
    public let muscles: Set<MuscleGroup>

    public var id: String { routineID }

    public init(routineID: String, title: String, exercises: [Exercise], muscles: Set<MuscleGroup>) {
        self.routineID = routineID
        self.title = title
        self.exercises = exercises
        self.muscles = muscles
    }
}

/// Hevy has no "planned for today" field, so which session comes next is a stated guess
/// that the person can override.
public enum SessionPlanner {
    /// How far back a routine counts as part of the current rotation, in days.
    public static let rotationDays = 28

    public static func session(for routine: Routine, templates: [ExerciseTemplate]) -> PlannedSession {
        let exercises = routine.exercises.sorted { $0.index < $1.index }.compactMap { exercise -> PlannedSession.Exercise? in
            let working = exercise.sets.sorted { $0.index < $1.index }.filter { $0.type != .warmup }
            guard let first = working.first else { return nil }
            return PlannedSession.Exercise(
                templateID: exercise.exerciseTemplateID,
                name: exercise.title,
                sets: working.count,
                reps: first.reps ?? first.repRange?.start,
                weightKg: first.weightKg,
                id: "\(exercise.index)-\(exercise.exerciseTemplateID)"
            )
        }
        let primary = TrainingHistory.primaryMuscles(of: templates)
        return PlannedSession(
            routineID: routine.id,
            title: routine.title,
            exercises: exercises,
            muscles: Set(exercises.compactMap { primary[$0.templateID] })
        )
    }

    /// Of the routines performed in the 28 days before `now` (a workout's `routineID`), the one
    /// performed least recently: the likeliest to be next in a rotation. Nil when none was performed.
    public static func nextSession(
        routines: [Routine], workouts: [Workout], templates: [ExerciseTemplate], now: Date
    ) -> PlannedSession? {
        let windowStart = now.addingTimeInterval(-Double(rotationDays) * 86_400)
        let inRotation = RoutineUse.all(of: routines, in: workouts, upTo: now).filter { $0.lastPerformed > windowStart }
        return inRotation.last.map { session(for: $0.routine, templates: templates) }
    }
}

/// A routine and when a workout was last started from it.
struct RoutineUse {
    let routine: Routine
    let lastPerformed: Date

    /// The routines that were performed at least once, most recently performed first.
    /// Workouts dated after `now` are ignored.
    static func all(of routines: [Routine], in workouts: [Workout], upTo now: Date) -> [RoutineUse] {
        var latest: [String: Date] = [:]
        for workout in workouts where workout.startTime <= now {
            guard let id = workout.routineID else { continue }
            latest[id] = max(latest[id] ?? workout.startTime, workout.startTime)
        }
        let uses = routines.compactMap { routine -> RoutineUse? in
            guard let date = latest[routine.id] else { return nil }
            return RoutineUse(routine: routine, lastPerformed: date)
        }
        // Ties go by id so the order never depends on how the routines arrived.
        return uses.sorted { (a: RoutineUse, b: RoutineUse) -> Bool in
            if a.lastPerformed != b.lastPerformed { return a.lastPerformed > b.lastPerformed }
            return a.routine.id < b.routine.id
        }
    }
}
