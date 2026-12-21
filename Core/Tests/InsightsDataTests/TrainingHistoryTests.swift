import Engine
import Foundation
import HevyKit
import InsightsData
import Testing

@Suite struct TrainingHistoryTests {
    @Test func aSessionIsOneWorkoutsSetsOfAnExercise() {
        let workouts = [
            workout("w2", daysAgo: 1, [exercise("bench", "Bench Press", [set(0, 102.5, 5)])]),
            workout("w1", daysAgo: 8, [
                exercise("bench", "Bench Press", [set(0, 60, 10, .warmup), set(1, 100, 5)]),
                exercise("squat", "Squat", index: 1, [set(0, 140, 5)]),
            ]),
        ]

        let histories = TrainingHistory.liftHistories(from: workouts)

        #expect(histories == [
            LiftHistory(templateID: "bench", name: "Bench Press", sessions: [
                LiftSession(date: daysAgo(8), sets: [LiftSet(kind: .warmup, weightKg: 60, reps: 10), LiftSet(weightKg: 100, reps: 5)]),
                LiftSession(date: daysAgo(1), sets: [LiftSet(weightKg: 102.5, reps: 5)]),
            ]),
            LiftHistory(templateID: "squat", name: "Squat", sessions: [
                LiftSession(date: daysAgo(8), sets: [LiftSet(weightKg: 140, reps: 5)])
            ]),
        ])
        #expect(histories.map(\.id) == ["bench", "squat"])
    }

    @Test func repeatedEntriesOfAnExerciseMergeInIndexOrder() {
        // The API does not promise index order, for exercises or for sets.
        let workouts = [
            workout("w1", daysAgo: 1, [
                exercise("bench", "Bench Press", index: 2, [set(0, 80, 8)]),
                exercise("row", "Row", index: 1, [set(0, 70, 8)]),
                exercise("bench", "Bench Press", index: 0, [set(1, 100, 5), set(0, 60, 10, .warmup)]),
            ])
        ]

        let bench = TrainingHistory.liftHistories(from: workouts).first { $0.templateID == "bench" }

        #expect(bench?.sessions == [
            LiftSession(date: daysAgo(1), sets: [
                LiftSet(kind: .warmup, weightKg: 60, reps: 10), LiftSet(weightKg: 100, reps: 5), LiftSet(weightKg: 80, reps: 8),
            ])
        ])
    }

    @Test func setTypesMapToSetKinds() {
        let workouts = [
            workout("w1", daysAgo: 1, [
                exercise("bench", "Bench Press", [
                    set(0, 60, 10, .warmup), set(1, 100, 5, .normal), set(2, 80, 8, .dropset),
                    set(3, 90, 6, .failure), set(4, 95, 5, .unknown),
                ])
            ])
        ]

        let kinds = TrainingHistory.liftHistories(from: workouts).first?.sessions.first?.sets.map(\.kind)

        #expect(kinds == [.warmup, .normal, .dropset, .failure, .normal])
    }

    @Test func setsWithNoRepsAreDroppedAndAMissingWeightIsBodyweight() {
        let workouts = [
            workout("w1", daysAgo: 1, [
                exercise("pull-up", "Pull Up", [set(0, nil, 8), set(1, nil, nil), set(2, nil, 0)]),
                // A timed hold has no reps at all, so nothing of it is left.
                exercise("plank", "Plank", index: 1, [WorkoutSet(index: 0, type: .normal, durationSeconds: 60)]),
                exercise("empty", "Empty", index: 2, []),
            ])
        ]

        let histories = TrainingHistory.liftHistories(from: workouts)

        #expect(histories == [
            LiftHistory(templateID: "pull-up", name: "Pull Up", sessions: [
                LiftSession(date: daysAgo(1), sets: [LiftSet(weightKg: 0, reps: 8)])
            ])
        ])
    }

    @Test func theNameIsTheTitleFromTheMostRecentWorkout() {
        let workouts = [
            workout("w1", daysAgo: 20, [exercise("bench", "Bench Press", [set(0, 100, 5)])]),
            workout("w3", daysAgo: 1, [exercise("bench", "Bench Press (Barbell)", [set(0, 100, 5)])]),
            workout("w2", daysAgo: 10, [exercise("bench", "Barbell Bench", [set(0, 100, 5)])]),
        ]

        let histories = TrainingHistory.liftHistories(from: workouts)

        #expect(histories.map(\.name) == ["Bench Press (Barbell)"])
        #expect(histories[0].sessions.map(\.date) == [daysAgo(20), daysAgo(10), daysAgo(1)])
    }

    private func history(_ name: String, sessionsDaysAgo: [Double], weightKg: Double = 100, reps: Int = 5) -> LiftHistory {
        LiftHistory(
            templateID: name.lowercased(), name: name,
            sessions: sessionsDaysAgo.sorted(by: >).map {
                LiftSession(date: daysAgo($0), sets: [LiftSet(weightKg: weightKg, reps: reps)])
            }
        )
    }

    @Test func mainLiftsAreTheOnesTrainedMostInTheLastTwelveWeeks() {
        let histories = [
            history("Curl", sessionsDaysAgo: [1, 8, 15]),
            history("Squat", sessionsDaysAgo: [2, 9, 16, 23, 30]),
            history("Bench", sessionsDaysAgo: [3, 10, 17]),
            // Too few sessions.
            history("Row", sessionsDaysAgo: [4, 11]),
            // Plenty of sessions, but only two inside the 84 days.
            history("Deadlift", sessionsDaysAgo: [5, 80, 85, 90, 100, 120]),
        ]

        let main = TrainingHistory.mainLifts(from: histories, now: now)

        // Most sessions first; Bench and Curl tie on three and go by name.
        #expect(main.map(\.name) == ["Squat", "Bench", "Curl"])
        // The whole history is kept, not only the recent part.
        #expect(main[0] == histories[1])
    }

    @Test func mainLiftsOnlyCountSessionsWithAnEstimableSet() {
        let histories = [
            // Twenty reps is too many to estimate a one-rep max from.
            history("Lateral Raise", sessionsDaysAgo: [1, 8, 15, 22], weightKg: 10, reps: 20),
            // Bodyweight: no weight to estimate from.
            history("Pull Up", sessionsDaysAgo: [1, 8, 15, 22], weightKg: 0, reps: 8),
            history("Bench", sessionsDaysAgo: [1, 8, 15]),
        ]

        #expect(TrainingHistory.mainLifts(from: histories, now: now).map(\.name) == ["Bench"])
    }

    @Test func mainLiftsRespectTheLimitAndTheMinimum() {
        let histories = [
            history("Bench", sessionsDaysAgo: [1, 8, 15, 22]),
            history("Squat", sessionsDaysAgo: [1, 8, 15]),
            history("Row", sessionsDaysAgo: [1, 8]),
            // In the future as far as `now` is concerned.
            history("Press", sessionsDaysAgo: [-1, -2, -3]),
        ]

        #expect(TrainingHistory.mainLifts(from: histories, now: now, limit: 1).map(\.name) == ["Bench"])
        #expect(TrainingHistory.mainLifts(from: histories, now: now, limit: 0).isEmpty)
        #expect(TrainingHistory.mainLifts(from: histories, now: now, minimumSessions: 2).map(\.name) == ["Bench", "Squat", "Row"])
        #expect(TrainingHistory.mainLifts(from: histories, now: now, minimumSessions: 5).isEmpty)
    }

    private let mixedWorkouts = [
        workout("w2", daysAgo: 1, [
            exercise("bench", "Bench Press", [set(0, 100, 5)]),
            exercise("squat", "Squat", index: 1, [set(0, 140, 5)]),
        ]),
        workout("w1", daysAgo: 5, [
            exercise("press", "Overhead Press", [set(0, 50, 6)]),
            exercise("mystery", "Mystery Lift", index: 1, [set(0, 20, 10)]),
        ]),
    ]
    private let templates = [template("bench", .chest), template("squat", .quadriceps), template("press", .shoulders)]

    @Test func sessionsCanBeLimitedToMuscleGroups() {
        let sessions = TrainingHistory.sessions(from: mixedWorkouts, training: [.chest, .shoulders], templates: templates)

        #expect(sessions == [
            LiftSession(date: daysAgo(5), sets: [LiftSet(weightKg: 50, reps: 6)]),
            LiftSession(date: daysAgo(1), sets: [LiftSet(weightKg: 100, reps: 5)]),
        ])
        #expect(TrainingHistory.sessions(from: mixedWorkouts, training: [.calves], templates: templates).isEmpty)
        #expect(TrainingHistory.sessions(from: mixedWorkouts, training: [], templates: templates).isEmpty)
    }

    @Test func anExerciseWithNoKnownTemplateOnlyCountsWhenNothingIsFiltered() {
        let everything = TrainingHistory.sessions(from: mixedWorkouts, training: nil, templates: [])
        #expect(everything.count == 4)
        #expect(everything.map(\.date) == [daysAgo(5), daysAgo(5), daysAgo(1), daysAgo(1)])

        // "other" is where an unknown muscle group lands; a missing template is not that.
        let other = TrainingHistory.sessions(from: mixedWorkouts, training: [.other], templates: templates)
        #expect(other.isEmpty)
    }
}
