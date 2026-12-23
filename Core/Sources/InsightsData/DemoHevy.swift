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
    private static let squatTrialRoutineID = "demo-pull-day-squat"
    /// Squats on these days, counted back from now, were done from the changed routine.
    private static let squatTrialDays: Set<Int> = [32, 25, 18, 11, 4]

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

    /// Exercises that log something other than weight and reps. They have no routine and, having
    /// no weight, no part in any lift analysis; they are here for the medals they earn.
    private struct Extra {
        let template: ExerciseTemplate
        let workoutTitle: String
        /// (days before now, what was done).
        let sessions: [(daysAgo: Double, set: WorkoutSet)]
    }

    private static let extras = [
        Extra(
            template: ExerciseTemplate(
                id: "demo-push-up", title: "Push Up", type: "reps_only", primaryMuscleGroup: .chest,
                secondaryMuscleGroups: [.triceps, .shoulders], equipment: "none"
            ),
            workoutTitle: "Hotel Workout",
            sessions: [(410, 20), (340, 24), (270, 30), (190, 36)].map { days, reps in
                (days, WorkoutSet(index: 0, type: .normal, reps: reps))
            }
        ),
        Extra(
            template: ExerciseTemplate(
                id: "demo-plank", title: "Plank", type: "duration", primaryMuscleGroup: .abdominals, equipment: "none"
            ),
            workoutTitle: "Core",
            sessions: [(300, 60), (210, 90), (100, 105), (44, 120), (17, 150)].map { days, seconds in
                (days, WorkoutSet(index: 0, type: .normal, durationSeconds: seconds))
            }
        ),
        Extra(
            template: ExerciseTemplate(
                id: "demo-running", title: "Running", type: "distance_duration", primaryMuscleGroup: .cardio, equipment: "none"
            ),
            workoutTitle: "Morning Run",
            sessions: [(380, 3_000, 1_080), (220, 5_000, 1_740), (75, 7_500, 2_610), (24, 10_000, 3_420)].map { days, metres, seconds in
                (days, WorkoutSet(index: 0, type: .normal, distanceMeters: metres, durationSeconds: seconds))
            }
        ),
    ]

    /// A made-up account built from `DemoLifts.all(now:)` and `DemoLifts.earlier(now:)`: one workout per lift session (same
    /// dates, same sets, warmups included), the routines "Push Day" (`DemoDay.plan`), "Leg Day"
    /// and "Pull Day", and one template per exercise, plus the `extras`. Bench and overhead press workouts link to
    /// Push Day, squat to Leg Day, deadlift to Pull Day.
    public static func snapshot(now: Date) -> HevySnapshot {
        // Before the oldest demo workout.
        let created = now.addingTimeInterval(-540 * 86_400)

        let earlier = DemoLifts.earlier(now: now)
        let workouts = DemoLifts.all(now: now).flatMap { lift -> [Workout] in
            guard let exercise = exercises.first(where: { $0.name == lift.name }) else { return [] }
            let sessions = (lift.sessions + earlier.filter { $0.name == lift.name }.flatMap(\.sessions))
                .sorted { $0.date < $1.date }
            return sessions.enumerated().map { number, session in
                let end = session.date.addingTimeInterval(3_600)
                let daysAgo = Int((now.timeIntervalSince(session.date) / 86_400).rounded())
                let isTrial = exercise.templateID == "demo-squat" && squatTrialDays.contains(daysAgo)
                let routineID = isTrial ? squatTrialRoutineID : exercise.routineID
                return Workout(
                    id: "\(exercise.templateID)-\(number + 1)",
                    title: title(of: routineID),
                    routineID: routineID,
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

        let extraWorkouts = extras.flatMap { extra in
            extra.sessions.enumerated().map { number, session in
                let start = now.addingTimeInterval(-session.daysAgo * 86_400)
                let end = start.addingTimeInterval(max(session.set.durationSeconds ?? 0, 900))
                return Workout(
                    id: "\(extra.template.id)-\(number + 1)", title: extra.workoutTitle,
                    startTime: start, endTime: end, updatedAt: end, createdAt: end,
                    exercises: [
                        WorkoutExercise(
                            index: 0, title: extra.template.title, exerciseTemplateID: extra.template.id, sets: [session.set]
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
            routine(
                id: squatTrialRoutineID, created: now.addingTimeInterval(-34 * 86_400),
                plan: [
                    (name: "Deadlift (Barbell)", sets: 3, reps: 5, weightKg: 160),
                    (name: "Squat (Barbell)", sets: 3, reps: 5, weightKg: 145),
                ]
            ),
        ]

        let templates = exercises.map { exercise in
            ExerciseTemplate(
                id: exercise.templateID, title: exercise.name, type: "weight_reps",
                primaryMuscleGroup: exercise.primary, secondaryMuscleGroups: exercise.secondary,
                equipment: exercise.equipment
            )
        } + extras.map(\.template)

        return HevySnapshot(
            workouts: HevySnapshot.newestFirst(workouts + extraWorkouts), routines: routines, templates: templates, syncedAt: now
        )
    }

    /// One change that was saved five weeks ago and has been used since: a second squat day.
    public static func trials(now: Date) -> [RoutineTrial] {
        [
            RoutineTrial(
                routineID: squatTrialRoutineID, routineTitle: title(of: squatTrialRoutineID), kind: .frequency,
                liftID: "demo-squat", liftName: "Squat (Barbell)", savedAt: now.addingTimeInterval(-34 * 86_400)
            )
        ]
    }

    private static func title(of routineID: String) -> String {
        switch routineID {
        case plannedRoutineID: DemoDay.plan.title
        case legRoutineID: "Leg Day"
        case squatTrialRoutineID: "Pull Day + Squat (Barbell)"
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
