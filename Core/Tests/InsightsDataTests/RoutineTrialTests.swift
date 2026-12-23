import Engine
import Foundation
import HevyKit
import InsightsData
import Testing

@Suite struct RoutineTrialTests {
    private let trial = RoutineTrial(
        routineID: "r-new", routineTitle: "Push Day (rep change)", kind: .staleStimulus, liftID: "bench",
        liftName: "Bench Press", savedAt: daysAgo(40)
    )

    @Test func onlyWorkoutsFromTheNewRoutineStartTheClock() {
        let bench = { (weight: Double) in [exercise("bench", "Bench Press", [set(0, weight, 5)])] }
        let workouts = [
            workout("a", daysAgo: 50, routineID: "r-old", bench(100)), workout("b", daysAgo: 38, routineID: "r-old", bench(100)),
            workout("c", daysAgo: 30, routineID: "r-new", bench(100)), workout("d", daysAgo: 20, routineID: "r-new", bench(102.5)),
            workout("e", daysAgo: 10, routineID: "r-new", bench(105)),
        ]

        let review = trial.review(in: workouts, histories: TrainingHistory.liftHistories(from: workouts), now: now)

        #expect(review.start == daysAgo(30))
        #expect(review.status == .improved)
        #expect(trial.review(in: Array(workouts.prefix(2)), histories: [], now: now).status == .notStarted)
    }

    @Test func trialsSurviveARelaunchAndAreDeletedOnDisconnect() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(await TrialStore(directory: directory).load().isEmpty)
        try await TrialStore(directory: directory).save([trial])
        #expect(await TrialStore(directory: directory).load() == [trial])

        try await TrialStore(directory: directory).deleteAll()
        #expect(await TrialStore(directory: directory).load().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        // Nothing to delete is not an error.
        try await TrialStore(directory: directory).deleteAll()
    }

    @Test func placementsCountEarlierWorkForTheSameMuscles() {
        let templates = [
            ExerciseTemplate(
                id: "bench", title: "Bench", type: "weight_reps", primaryMuscleGroup: .chest, secondaryMuscleGroups: [.triceps, .other]
            ),
            template("fly", .chest), template("pushdown", .triceps), template("curl", .biceps), template("odd", .other),
        ]
        let three = [set(0, 20, 10, .warmup), set(1, 40, 10), set(2, 40, 10)]
        let workouts = [
            workout("late", daysAgo: 1, [
                exercise("fly", "Fly", index: 0, three), exercise("pushdown", "Pushdown", index: 1, three),
                exercise("curl", "Curl", index: 2, three), exercise("odd", "Odd", index: 3, three),
                exercise("bench", "Bench", index: 4, three),
            ]),
            workout("first", daysAgo: 8, [exercise("bench", "Bench", index: 0, three), exercise("fly", "Fly", index: 1, three)]),
            workout("without", daysAgo: 5, [exercise("fly", "Fly", index: 0, three)]),
        ]

        let placements = TrainingHistory.placements(of: "bench", in: workouts, templates: templates)

        #expect(placements == [
            LiftPlacement(date: daysAgo(8), sameMuscleSetsBefore: 0), LiftPlacement(date: daysAgo(1), sameMuscleSetsBefore: 4),
        ])
    }
}
