import DemoData
import Engine
import Foundation
import HevyKit

/// A made-up Hevy account, so demo mode runs the same pipeline as a real one.
public enum DemoHevy {
    /// Id of the demo routine treated as today's session ("Push Day").
    public static let plannedRoutineID = "demo-push-day"

    private static let legRoutineID = "demo-leg-day"
    private static let pullRoutineID = "demo-pull-day"

    private struct Exercise {
        let name: String
        let templateID: String
        let primary: MuscleGroup
        let secondary: [MuscleGroup]
        let equipment: String
        /// The routine its workouts are started from.
        let routineID: String
        let restSeconds: Int
    }

    private static let exercises = [
        Exercise(
            name: "Bench Press (Barbell)", templateID: "demo-bench", primary: .chest,
            secondary: [.triceps, .shoulders], equipment: "barbell", routineID: plannedRoutineID, restSeconds: 180
        ),
        Exercise(
            name: "Overhead Press (Barbell)", templateID: "demo-overhead-press", primary: .shoulders,
            secondary: [.triceps], equipment: "barbell", routineID: plannedRoutineID, restSeconds: 150
        ),
        Exercise(
            name: "Incline Bench Press (Dumbbell)", templateID: "demo-incline-bench", primary: .chest,
            secondary: [.shoulders, .triceps], equipment: "dumbbell", routineID: plannedRoutineID, restSeconds: 120
        ),
        Exercise(
            name: "Triceps Pushdown", templateID: "demo-triceps-pushdown", primary: .triceps,
            secondary: [], equipment: "machine", routineID: plannedRoutineID, restSeconds: 90
        ),
        Exercise(
            name: "Squat (Barbell)", templateID: "demo-squat", primary: .quadriceps,
            secondary: [.glutes, .hamstrings], equipment: "barbell", routineID: legRoutineID, restSeconds: 180
        ),
        Exercise(
            name: "Deadlift (Barbell)", templateID: "demo-deadlift", primary: .lowerBack,
            secondary: [.hamstrings, .glutes], equipment: "barbell", routineID: pullRoutineID, restSeconds: 180
        ),
    ]

    /// A made-up account built from `DemoLifts.all(now:)`: one workout per lift session (same
    /// dates, same sets, warmups included), the routines "Push Day" (`DemoDay.plan`), "Leg Day"
    /// and "Pull Day", and one template per exercise. Bench and overhead press workouts link to
    /// Push Day, squat to Leg Day, deadlift to Pull Day.
    public static func snapshot(now: Date) -> HevySnapshot {
        // Before the oldest demo workout.
        let created = now.addingTimeInterval(-150 * 86_400)

        let workouts = DemoLifts.all(now: now).flatMap { lift -> [Workout] in
            guard let exercise = exercises.first(where: { $0.name == lift.name }) else { return [] }
            let sessions = lift.sessions.sorted { $0.date < $1.date }
            return sessions.enumerated().map { number, session in
                let end = session.date.addingTimeInterval(3_600)
                return Workout(
                    id: "\(exercise.templateID)-\(number + 1)",
                    title: title(of: exercise.routineID),
                    routineID: exercise.routineID,
                    startTime: session.date, endTime: end, updatedAt: end, createdAt: end,
                    exercises: [
                        WorkoutExercise(
                            index: 0, title: exercise.name, exerciseTemplateID: exercise.templateID,
                            sets: session.sets.enumerated().map { index, set in
                                WorkoutSet(index: index, type: setType(set.kind), weightKg: set.weightKg, reps: set.reps)
                            }
                        )
                    ]
                )
            }
        }

        let push = DemoDay.plan.exercises.map { (name: $0.name, sets: $0.sets, reps: $0.reps, weightKg: $0.weightKg) }
        let routines = [
            routine(id: plannedRoutineID, created: created, plan: push),
            routine(id: legRoutineID, created: created, plan: [(name: "Squat (Barbell)", sets: 3, reps: 5, weightKg: 145)]),
            routine(id: pullRoutineID, created: created, plan: [(name: "Deadlift (Barbell)", sets: 3, reps: 5, weightKg: 160)]),
        ]

        let templates = exercises.map { exercise in
            ExerciseTemplate(
                id: exercise.templateID, title: exercise.name, type: "weight_reps",
                primaryMuscleGroup: exercise.primary, secondaryMuscleGroups: exercise.secondary,
                equipment: exercise.equipment
            )
        }

        return HevySnapshot(
            workouts: HevySnapshot.newestFirst(workouts), routines: routines, templates: templates, syncedAt: now
        )
    }

    private static func title(of routineID: String) -> String {
        switch routineID {
        case plannedRoutineID: DemoDay.plan.title
        case legRoutineID: "Leg Day"
        default: "Pull Day"
        }
    }

    /// Exercises that are not in the demo table are left out.
    private static func routine(
        id: String, created: Date, plan: [(name: String, sets: Int, reps: Int, weightKg: Double)]
    ) -> Routine {
        let planned = plan.compactMap { line in
            exercises.first { $0.name == line.name }.map { (exercise: $0, line: line) }
        }
        return Routine(
            id: id, title: title(of: id), updatedAt: created, createdAt: created,
            exercises: planned.enumerated().map { index, entry in
                RoutineExercise(
                    index: index, title: entry.exercise.name, exerciseTemplateID: entry.exercise.templateID,
                    restSeconds: entry.exercise.restSeconds,
                    sets: (0..<entry.line.sets).map {
                        RoutineSet(index: $0, type: .normal, weightKg: entry.line.weightKg, reps: entry.line.reps)
                    }
                )
            }
        )
    }

    private static func setType(_ kind: SetKind) -> SetType {
        switch kind {
        case .normal: .normal
        case .warmup: .warmup
        case .dropset: .dropset
        case .failure: .failure
        }
    }
}
