import Engine
import Foundation
import HevyKit
@testable import InsightsData
import Testing

@Suite struct MedalCaseTests {
    private func medals(_ workouts: [Workout], _ templates: [ExerciseTemplate] = []) -> [Medal] {
        MedalCase.medals(from: workouts, templates: templates)
    }

    @Test func aMedalNamesItsExerciseAndWorkout() throws {
        let found = medals(
            [
                workout("w1", daysAgo: 10, [exercise("bench", "Bench Press", [set(0, 100, 5)])]),
                workout("w2", daysAgo: 3, [exercise("bench", "Bench Press (Barbell)", [set(0, 105, 5)])]),
            ],
            [template("bench", .chest)]
        )

        #expect(found.map(\.id.kind) == [.heaviestWeight, .bestOneRepMax, .bestSetVolume, .bestSessionVolume])
        let medal = try #require(found.first)
        #expect(medal.id == Medal.ID(workoutID: "w2", templateID: "bench", kind: .heaviestWeight))
        #expect(medal.exercise == "Bench Press (Barbell)")
        #expect(medal.muscle == .chest)
        #expect(medal.workoutTitle == "Workout")
        #expect(medal.mark.date == daysAgo(3))
    }

    @Test func anExerciseEnteredTwiceIsOneSession() {
        let found = medals([
            workout("w1", daysAgo: 10, [exercise("bench", "Bench", [set(0, 100, 5)])]),
            workout("w2", daysAgo: 3, [
                exercise("bench", "Bench", index: 0, [set(0, 80, 5)]),
                exercise("bench", "Bench", index: 1, [set(0, 80, 5)]),
            ]),
        ])
        // Neither set is a record alone; the 800 kg session is.
        #expect(found.map(\.id.kind) == [.bestSessionVolume])
        #expect(found.first?.mark.value == 800)
    }

    @Test func newestFirstAndEveryIDIsUnique() {
        let found = MedalCase.medals(from: DemoHevy.snapshot(now: now).workouts, templates: DemoHevy.snapshot(now: now).templates)

        #expect(found.map(\.mark.date) == found.map(\.mark.date).sorted(by: >))
        #expect(Set(found.map(\.id)).count == found.count)
    }

    @Test func hevysExerciseTypesMapToStyles() {
        let styles: [String: ExerciseStyle] = [
            "weight_reps": .weightAndReps, "reps_only": .reps, "bodyweight_reps": .weightedBodyweight,
            "bodyweight_assisted_reps": .reps, "duration": .duration, "weight_duration": .weightAndDuration,
            "distance_duration": .distanceAndDuration, "short_distance_weight": .weightAndDistance,
        ]
        for (type, style) in styles { #expect(MedalCase.style(ofType: type) == style) }
        #expect(MedalCase.style(ofType: nil) == .weightAndReps)
        #expect(MedalCase.style(ofType: "something_new") == .weightAndReps)
    }

    @Test func theCurrentMedalsAgreeWithTheRecordsPage() throws {
        let snapshot = DemoHevy.snapshot(now: now)
        let current = MedalCase.medals(from: snapshot.workouts, templates: snapshot.templates)
            .filter { $0.mark.standing == .current }

        for history in TrainingHistory.liftHistories(from: snapshot.workouts) where history.name != "Push Up" {
            let records = LiftRecords(sessions: history.sessions)
            func value(_ kind: RecordKind) -> Double? {
                current.first { $0.id.templateID == history.templateID && $0.id.kind == kind }?.mark.value
            }
            #expect(value(.heaviestWeight) == records.heaviest?.weightKg)
            #expect(value(.bestOneRepMax) == records.bestEstimate?.estimate.value)
            #expect(value(.bestSetVolume) == records.bestSetVolume?.volumeKg)
            #expect(value(.bestSessionVolume) == records.bestSessionVolume?.tonnageKg)
        }
    }

    @Test func theDemoCaseHasEveryStandingAndSeveralKinds() {
        let snapshot = DemoHevy.snapshot(now: now)
        let found = MedalCase.medals(from: snapshot.workouts, templates: snapshot.templates)

        for standing in RecordMark.Standing.allCases { #expect(found.contains { $0.mark.standing == standing }) }
        #expect(Set(found.map(\.id.kind)) == Set(RecordKind.allCases))
    }

    // MARK: Milestones

    @Test func onlyABarbellEarnsPlateMilestones() throws {
        func lift(_ id: String, _ equipment: String) -> ExerciseTemplate {
            ExerciseTemplate(id: id, title: id.capitalized, type: "weight_reps", primaryMuscleGroup: .chest, equipment: equipment)
        }
        let found = MedalCase.milestones(
            from: [
                workout("w1", daysAgo: 3, [
                    exercise("bench", "Bench", index: 0, [set(0, 140, 1, .warmup), set(1, 100, 5)]),
                    exercise("press", "Leg Press", index: 1, [set(0, 200, 10)]),
                ])
            ],
            templates: [lift("bench", "barbell"), lift("press", "machine")], rules: .kilograms
        )

        // The warm-up at 140 does not count.
        #expect(found.map(\.milestone.mark) == [100])
        let medal = try #require(found.first)
        #expect(medal.exercise == "Bench")
        #expect(medal.workoutTitle == "Workout")
        #expect(medal.milestone.date == daysAgo(3))
    }

    @Test func theDemoAccountHasEveryKindOfMilestone() {
        let snapshot = DemoHevy.snapshot(now: now)
        let found = MedalCase.milestones(from: snapshot.workouts, templates: snapshot.templates, rules: .kilograms)

        #expect(found.contains { $0.milestone.kind == .workouts && $0.milestone.mark == 50 })
        #expect(found.contains { $0.milestone.kind == .weeksInARow })
        #expect(found.contains { $0.milestone.kind == .totalWeight })
        #expect(found.contains { $0.exercise == "Bench Press (Barbell)" && $0.milestone.mark == 100 })
        #expect(found.map(\.milestone.date) == found.map(\.milestone.date).sorted(by: >))
        #expect(MedalCase.milestoneProgress(from: snapshot.workouts, rules: .kilograms, now: now).map(\.kind) == [
            .workouts, .weeksInARow, .totalWeight,
        ])
    }
}
