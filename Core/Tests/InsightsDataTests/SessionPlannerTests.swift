import Foundation
import HevyKit
import InsightsData
import Testing

@Suite struct SessionPlannerTests {
    private let templates = [template("bench", .chest), template("press", .shoulders), template("fly", .chest)]

    @Test func aRoutineBecomesAPlannedSession() {
        let push = routine("r-push", "Push Day", [
            // Returned out of order, as the API may.
            routineExercise("press", "Overhead Press", index: 1, [
                routineSet(0, 50, nil, range: RepRange(start: 6, end: 8)), routineSet(1, 50, nil, range: RepRange(start: 6, end: 8)),
            ]),
            routineExercise("bench", "Bench Press", index: 0, [
                routineSet(2, 95, 6), routineSet(0, 60, 10, .warmup), routineSet(1, 100, 5),
            ]),
            routineExercise("mystery", "Mystery Lift", index: 2, [routineSet(0, nil, 12, .failure)]),
        ])

        let session = SessionPlanner.session(for: push, templates: templates)

        #expect(session.id == "r-push")
        #expect(session.title == "Push Day")
        #expect(session.exercises.map(\.name) == ["Bench Press", "Overhead Press", "Mystery Lift"])
        #expect(session.exercises.map(\.templateID) == ["bench", "press", "mystery"])
        // Warmups are not counted, and the first working set gives the numbers.
        #expect(session.exercises.map(\.sets) == [2, 2, 1])
        #expect(session.exercises.map(\.reps) == [5, 6, 12])
        #expect(session.exercises.map(\.weightKg) == [100, 50, nil])
        // The exercise with no template adds no muscle group.
        #expect(session.muscles == [.chest, .shoulders])
    }

    @Test func exercisesWithOnlyWarmupsAreLeftOut() {
        let routine = routine("r1", "Day", [
            routineExercise("bench", "Bench Press", index: 0, [routineSet(0, 60, 10, .warmup)]),
            routineExercise("fly", "Fly", index: 1, [routineSet(0, 15, 12)]),
            routineExercise("press", "Overhead Press", index: 2, []),
        ])

        let session = SessionPlanner.session(for: routine, templates: templates)

        #expect(session.exercises.map(\.name) == ["Fly"])
        #expect(session.muscles == [.chest])
    }

    @Test func aRepeatedExerciseKeepsDistinctIDs() {
        let routine = routine("r1", "Day", [
            routineExercise("bench", "Bench Press", index: 0, [routineSet(0, 100, 5)]),
            routineExercise("bench", "Bench Press", index: 1, [routineSet(0, 80, 10)]),
        ])

        let session = SessionPlanner.session(for: routine, templates: [])

        #expect(session.exercises.count == 2)
        #expect(Set(session.exercises.map(\.id)).count == 2)
        #expect(session.muscles.isEmpty)
    }

    private let routines = [
        routine("r-push", "Push Day", [routineExercise("bench", "Bench Press", [routineSet(0, 100, 5)])]),
        routine("r-pull", "Pull Day", [routineExercise("row", "Row", [routineSet(0, 70, 8)])]),
        routine("r-legs", "Leg Day", [routineExercise("squat", "Squat", [routineSet(0, 140, 5)])]),
    ]

    @Test func theNextSessionIsTheRoutineDoneLeastRecently() {
        let workouts = [
            workout("w5", daysAgo: 1, routineID: "r-push"),
            workout("w4", daysAgo: 3, routineID: "r-legs"),
            // Pull was done 5 days ago, not 12: only the latest time counts.
            workout("w3", daysAgo: 5, routineID: "r-pull"),
            workout("w2", daysAgo: 8, routineID: "r-push"),
            workout("w1", daysAgo: 12, routineID: "r-pull"),
        ]

        let next = SessionPlanner.nextSession(routines: routines, workouts: workouts, templates: templates, now: now)

        #expect(next?.routineID == "r-pull")
        #expect(next == SessionPlanner.session(for: routines[1], templates: templates))
    }

    @Test func routinesNotDoneInFourWeeksAreOutOfTheRotation() {
        let workouts = [
            workout("w3", daysAgo: 2, routineID: "r-push"),
            workout("w2", daysAgo: 6, routineID: "r-legs"),
            workout("w1", daysAgo: 29, routineID: "r-pull"),
        ]

        let next = SessionPlanner.nextSession(routines: routines, workouts: workouts, templates: templates, now: now)

        #expect(next?.routineID == "r-legs")
    }

    @Test func thereIsNoGuessWhenNoRoutineWasPerformed() {
        let workouts = [
            // Started empty, not from a routine.
            workout("w3", daysAgo: 1),
            // From a routine that has since been deleted.
            workout("w2", daysAgo: 2, routineID: "r-deleted"),
            workout("w1", daysAgo: 40, routineID: "r-push"),
        ]

        #expect(SessionPlanner.nextSession(routines: routines, workouts: workouts, templates: templates, now: now) == nil)
        #expect(SessionPlanner.nextSession(routines: routines, workouts: [], templates: templates, now: now) == nil)
    }
}
