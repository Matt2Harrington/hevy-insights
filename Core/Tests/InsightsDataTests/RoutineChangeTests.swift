import Engine
import Foundation
import HevyKit
import Testing

@testable import InsightsData

@Suite struct RoutineChangeTests {
    private func lift(_ sessions: [(daysAgo: Double, weightKg: Double, reps: Int)]) -> LiftHistory {
        LiftHistory(
            templateID: "bench", name: "Bench Press",
            sessions: sessions.sorted { $0.daysAgo > $1.daysAgo }.map {
                LiftSession(date: daysAgo($0.daysAgo), sets: [LiftSet(weightKg: $0.weightKg, reps: $0.reps)])
            }
        )
    }

    private var heavyBench: LiftHistory { lift([(10, 97.5, 5), (3, 100, 5)]) }

    private let push = Routine(
        id: "r-push", title: "Push Day", folderID: 4, updatedAt: daysAgo(100), createdAt: daysAgo(200),
        exercises: [
            RoutineExercise(
                index: 0, title: "Bench Press", exerciseTemplateID: "bench", restSeconds: 180,
                pinnedNotes: [ExerciseNote(content: "Pause on the chest.")],
                sets: [
                    routineSet(0, 60, 10, .warmup), routineSet(1, 100, 5), routineSet(2, 95, 5, .failure),
                    routineSet(3, nil, 5),
                ]
            ),
            RoutineExercise(
                index: 1, title: "Fly", exerciseTemplateID: "fly", supersetID: 1, restSeconds: 60,
                pinnedNotes: [ExerciseNote(content: "Slow.")],
                sets: [routineSet(0, 15, nil, range: RepRange(start: 10, end: 15)), routineSet(1, 15, 12, .dropset)]
            ),
        ]
    )
    private let legs = routine("r-legs", "Leg Day", [routineExercise("squat", "Squat", rest: 200, [routineSet(0, 140, 5)])])
    private let pull = routine("r-pull", "Pull Day", [routineExercise("row", "Row", [routineSet(0, 70, 8)])])

    private func snapshot(_ routines: [Routine], performed: [(routineID: String, daysAgo: Double)]) -> HevySnapshot {
        let workouts = performed.enumerated().map { workout("w\($0.offset)", daysAgo: $0.element.daysAgo, routineID: $0.element.routineID) }
        return HevySnapshot(workouts: workouts, routines: routines, templates: [], syncedAt: now)
    }

    // MARK: Shifting the rep range

    @Test func aHeavyLiftMovesToEightsAtTheWeightWithTheSameEstimate() throws {
        let snapshot = snapshot([push, legs], performed: [("r-push", 3), ("r-legs", 1)])

        let change = try #require(RoutineChangeBuilder.change(for: .staleStimulus, lift: heavyBench, snapshot: snapshot, now: now))

        #expect(change.kind == .staleStimulus)
        #expect(change.id == .staleStimulus)
        #expect(change.sourceRoutineID == "r-push")
        #expect(change.sourceTitle == "Push Day")
        #expect(change.draft.title == "Push Day (rep change)")

        // 100 x 5 estimates 116.67; at 8 reps that is 92.1, which rounds down to 90.
        let range = RepRange(start: 8, end: 10)
        let untouched = RoutineDraft(copyOf: push, title: "Push Day (rep change)")
        var expected = untouched
        expected.exercises[0].sets = [
            RoutineDraft.Set(type: .warmup, weightKg: 60, reps: 10),
            RoutineDraft.Set(type: .normal, weightKg: 90, reps: 8, repRange: range),
            RoutineDraft.Set(type: .failure, weightKg: 90, reps: 8, repRange: range),
            // No weight before, none after.
            RoutineDraft.Set(type: .normal, weightKg: nil, reps: 8, repRange: range),
        ]
        #expect(change.draft == expected)
        // Everything about the copy that is not the lift's sets is what a plain copy gives.
        #expect(change.draft.exercises[1] == untouched.exercises[1])
        #expect(change.draft.exercises[0].restSeconds == 180)
        #expect(change.draft.exercises[0].pinnedNotes == ["Pause on the chest."])
        #expect(change.draft.folderID == 4)

        #expect(change.diffs == [
            RoutineChange.ExerciseDiff(
                templateID: "bench", name: "Bench Press",
                before: [
                    RoutineChange.SetLine(type: .warmup, weightKg: 60, reps: 10, repRange: nil),
                    RoutineChange.SetLine(type: .normal, weightKg: 100, reps: 5, repRange: nil),
                    RoutineChange.SetLine(type: .failure, weightKg: 95, reps: 5, repRange: nil),
                    RoutineChange.SetLine(type: .normal, weightKg: nil, reps: 5, repRange: nil),
                ],
                after: [
                    RoutineChange.SetLine(type: .warmup, weightKg: 60, reps: 10, repRange: nil),
                    RoutineChange.SetLine(type: .normal, weightKg: 90, reps: 8, repRange: range),
                    RoutineChange.SetLine(type: .failure, weightKg: 90, reps: 8, repRange: range),
                    RoutineChange.SetLine(type: .normal, weightKg: nil, reps: 8, repRange: range),
                ]
            )
        ])
    }

    @Test func aLighterLiftMovesToFives() throws {
        let snapshot = snapshot([push], performed: [("r-push", 3)])
        // 60 x 10 estimates 80; at 5 reps that is 68.6, which rounds down to 67.5.
        let highReps = lift([(3, 60, 10)])

        let change = try #require(RoutineChangeBuilder.change(for: .staleStimulus, lift: highReps, snapshot: snapshot, now: now))

        let working = change.draft.exercises[0].sets[1]
        #expect(working == RoutineDraft.Set(type: .normal, weightKg: 67.5, reps: 5, repRange: RepRange(start: 4, end: 6)))
    }

    @Test func sixRepsStillCountsAsHeavy() throws {
        let snapshot = snapshot([push], performed: [("r-push", 3)])

        let six = try #require(RoutineChangeBuilder.change(for: .staleStimulus, lift: lift([(3, 100, 6)]), snapshot: snapshot, now: now))
        let seven = try #require(RoutineChangeBuilder.change(for: .staleStimulus, lift: lift([(3, 100, 7)]), snapshot: snapshot, now: now))

        #expect(six.draft.exercises[0].sets[1].reps == 8)
        #expect(seven.draft.exercises[0].sets[1].reps == 5)
    }

    @Test func theReferenceSetComesFromTheLatestSessionThatHasOne() throws {
        let snapshot = snapshot([push], performed: [("r-push", 3)])
        // The newest session is twenty reps, which gives no estimate, so the one before it is used.
        let history = lift([(20, 80, 5), (10, 100, 5), (3, 60, 20)])

        let change = try #require(RoutineChangeBuilder.change(for: .staleStimulus, lift: history, snapshot: snapshot, now: now))

        #expect(change.draft.exercises[0].sets[1].weightKg == 90)
    }

    @Test func theCopyComesFromTheRoutineWithTheLiftThatWasPerformedLast() throws {
        let other = routine("r-upper", "Upper", updatedDaysAgo: 1, [routineExercise("bench", "Bench Press", [routineSet(0, 100, 5)])])

        let pushLast = snapshot([other, push], performed: [("r-upper", 10), ("r-push", 3), ("r-upper", 20)])
        #expect(RoutineChangeBuilder.change(for: .staleStimulus, lift: heavyBench, snapshot: pushLast, now: now)?.sourceRoutineID == "r-push")

        let upperLast = snapshot([other, push], performed: [("r-upper", 2), ("r-push", 3)])
        #expect(RoutineChangeBuilder.change(for: .staleStimulus, lift: heavyBench, snapshot: upperLast, now: now)?.sourceRoutineID == "r-upper")
    }

    @Test func whenNoRoutineWithTheLiftWasPerformedTheNewestEditWins() {
        let older = routine("r-old", "Old Push", updatedDaysAgo: 50, [routineExercise("bench", "Bench Press", [routineSet(0, 100, 5)])])
        let newer = routine("r-new", "New Push", updatedDaysAgo: 5, [routineExercise("bench", "Bench Press", [routineSet(0, 100, 5)])])
        let snapshot = snapshot([older, newer, legs], performed: [("r-legs", 1)])

        let change = RoutineChangeBuilder.change(for: .staleStimulus, lift: heavyBench, snapshot: snapshot, now: now)

        #expect(change?.sourceRoutineID == "r-new")
        #expect(change?.draft.title == "New Push (rep change)")
    }

    @Test func thereIsNoRepChangeWithoutARoutineThatHasTheLift() {
        let snapshot = snapshot([legs, pull], performed: [("r-legs", 1), ("r-pull", 2)])

        #expect(RoutineChangeBuilder.change(for: .staleStimulus, lift: heavyBench, snapshot: snapshot, now: now) == nil)
    }

    @Test func thereIsNoRepChangeWhenTheRoutineAlreadyLooksLikeIt() {
        let already = routine("r-push", "Push Day", [
            routineExercise("bench", "Bench Press", [routineSet(0, 60, 10, .warmup), routineSet(1, 90, 8, range: RepRange(start: 8, end: 10))])
        ])
        let snapshot = snapshot([already], performed: [("r-push", 3)])

        #expect(RoutineChangeBuilder.change(for: .staleStimulus, lift: heavyBench, snapshot: snapshot, now: now) == nil)
    }

    // MARK: Adding a second weekly session

    @Test func theLiftIsAddedToTheRoutineInUseThatLacksIt() throws {
        let snapshot = snapshot([push, pull, legs], performed: [("r-push", 3), ("r-pull", 6), ("r-legs", 2), ("r-legs", 9)])

        let change = try #require(RoutineChangeBuilder.change(for: .frequency, lift: heavyBench, snapshot: snapshot, now: now))

        #expect(change.kind == .frequency)
        #expect(change.sourceRoutineID == "r-legs")
        #expect(change.sourceTitle == "Leg Day")
        #expect(change.draft.title == "Leg Day + Bench Press")

        // 90% of 100 kg, for the reps of the reference set; rest time comes from Push Day's bench.
        let added = RoutineDraft.Exercise(
            exerciseTemplateID: "bench", restSeconds: 180,
            sets: Array(repeating: RoutineDraft.Set(type: .normal, weightKg: 90, reps: 5), count: 3)
        )
        var expected = RoutineDraft(copyOf: legs, title: "Leg Day + Bench Press")
        expected.exercises.append(added)
        #expect(change.draft == expected)
        #expect(change.draft.exercises[0] == RoutineDraft(copyOf: legs, title: "").exercises[0])
        #expect(change.draft.exercises[1].pinnedNotes.isEmpty)
        #expect(change.draft.exercises[1].supersetID == nil)

        let line = RoutineChange.SetLine(type: .normal, weightKg: 90, reps: 5, repRange: nil)
        #expect(change.diffs == [
            RoutineChange.ExerciseDiff(templateID: "bench", name: "Bench Press", before: [], after: [line, line, line])
        ])
    }

    @Test func theAddedWeightIsRoundedDown() throws {
        let snapshot = snapshot([push, legs], performed: [("r-legs", 2)])
        // 90% of 97.5 kg is 87.75.
        let history = lift([(3, 97.5, 6)])

        let change = try #require(RoutineChangeBuilder.change(for: .frequency, lift: history, snapshot: snapshot, now: now))

        #expect(change.draft.exercises.last?.sets.map(\.weightKg) == [87.5, 87.5, 87.5])
        #expect(change.draft.exercises.last?.sets.map(\.reps) == [6, 6, 6])
    }

    @Test func aLiftInNoRoutineIsAddedWithNoRestTime() throws {
        let snapshot = snapshot([legs], performed: [("r-legs", 2)])

        let change = try #require(RoutineChangeBuilder.change(for: .frequency, lift: heavyBench, snapshot: snapshot, now: now))

        #expect(change.draft.exercises.last?.exerciseTemplateID == "bench")
        #expect(change.draft.exercises.last?.restSeconds == nil)
    }

    @Test func thereIsNoSecondSessionWithoutAnotherRoutineInUse() {
        // Pull Day was last done more than four weeks ago; Leg Day never.
        let lapsed = snapshot([push, pull, legs], performed: [("r-push", 3), ("r-pull", 29)])
        #expect(RoutineChangeBuilder.change(for: .frequency, lift: heavyBench, snapshot: lapsed, now: now) == nil)

        // Every routine in use already has the lift.
        let upper = routine("r-upper", "Upper", [routineExercise("bench", "Bench Press", [routineSet(0, 100, 5)])])
        let everywhere = snapshot([push, upper], performed: [("r-push", 3), ("r-upper", 1)])
        #expect(RoutineChangeBuilder.change(for: .frequency, lift: heavyBench, snapshot: everywhere, now: now) == nil)
    }

    @Test func weightsCanStepInPounds() throws {
        let snapshot = snapshot([push, legs], performed: [("r-push", 3), ("r-legs", 1)])
        let fivePounds = 2.267_961_85

        let change = try #require(
            RoutineChangeBuilder.change(for: .frequency, lift: heavyBench, snapshot: snapshot, weightStep: fivePounds, now: now)
        )

        // 90% of 100 kg is 198.4 lb, which rounds down to 195.
        let weight = try #require(change.draft.exercises.last?.sets.first?.weightKg)
        #expect(abs(weight / fivePounds * 5 - 195) < 0.001)
    }

    // MARK: A lighter week

    @Test func aLighterWeekKeepsHalfTheWorkingSetsAndEveryWarmUp() throws {
        let snapshot = snapshot([push, legs], performed: [("r-push", 3), ("r-legs", 1)])

        let change = try #require(RoutineChangeBuilder.change(for: .fatigue, lift: heavyBench, snapshot: snapshot, now: now))

        #expect(change.draft.title == "Push Day (lighter week)")
        #expect(change.liftID == "bench")
        // Three working sets become two, and two become one, at the weights they had.
        #expect(change.draft.exercises.map { $0.sets.map(\.type) } == [[.warmup, .normal, .failure], [.normal]])
        #expect(change.draft.exercises[0].sets.map(\.weightKg) == [60, 100, 95])
        #expect(change.diffs.map(\.name) == ["Bench Press", "Fly"])
        #expect(change.diffs.map(\.before.count) == [4, 2])
        #expect(change.diffs.map(\.after.count) == [3, 1])
    }

    @Test func aRoutineOfSingleSetsCannotBeMadeLighter() {
        let single = routine("r-one", "One", [routineExercise("bench", "Bench Press", [routineSet(0, 100, 5)])])
        let snapshot = snapshot([single], performed: [("r-one", 3)])
        #expect(RoutineChangeBuilder.change(for: .fatigue, lift: heavyBench, snapshot: snapshot, now: now) == nil)
    }

    // MARK: The lift first

    private func late(superset: Int?) -> Routine {
        Routine(
            id: "r-late", title: "Chest", updatedAt: daysAgo(100), createdAt: daysAgo(200),
            exercises: [
                routineExercise("dip", "Dip", index: 0, [routineSet(0, 10, 8)]),
                RoutineExercise(
                    index: 1, title: "Fly", exerciseTemplateID: "fly", supersetID: superset, sets: [routineSet(0, 15, 12)]
                ),
                RoutineExercise(
                    index: 2, title: "Bench Press", exerciseTemplateID: "bench", supersetID: superset, sets: [routineSet(0, 100, 5)]
                ),
            ]
        )
    }

    @Test func aLateLiftMovesToTheFront() throws {
        let snapshot = snapshot([late(superset: nil)], performed: [("r-late", 3)])

        let change = try #require(RoutineChangeBuilder.change(for: .order, lift: heavyBench, snapshot: snapshot, now: now))

        #expect(change.draft.title == "Chest (Bench Press first)")
        #expect(change.draft.exercises.map(\.exerciseTemplateID) == ["bench", "dip", "fly"])
        #expect(change.diffs.map(\.movedFrom) == [3])
        #expect(change.diffs.first?.before == change.diffs.first?.after)
    }

    @Test func aSupersetMovesTogether() throws {
        let snapshot = snapshot([late(superset: 1)], performed: [("r-late", 3)])
        let change = try #require(RoutineChangeBuilder.change(for: .order, lift: heavyBench, snapshot: snapshot, now: now))
        #expect(change.draft.exercises.map(\.exerciseTemplateID) == ["fly", "bench", "dip"])
    }

    @Test func aLiftThatIsAlreadyFirstStaysWhereItIs() {
        let snapshot = snapshot([push], performed: [("r-push", 3)])
        #expect(RoutineChangeBuilder.change(for: .order, lift: heavyBench, snapshot: snapshot, now: now) == nil)
    }

    // MARK: Every kind

    @Test func sleepFoodAndBodyWeightHaveNoRoutineChange() {
        let snapshot = snapshot([push, legs], performed: [("r-push", 3), ("r-legs", 1)])
        for kind in [Finding.Kind.recovery, .nutrition, .bodyWeight] {
            #expect(RoutineChangeBuilder.change(for: kind, lift: heavyBench, snapshot: snapshot, now: now) == nil)
        }
    }

    @Test func thereIsNoChangeWithoutAnEstimableSet() {
        let snapshot = snapshot([push, legs], performed: [("r-push", 3), ("r-legs", 1)])
        let tooManyReps = lift([(3, 40, 20)])
        let empty = LiftHistory(templateID: "bench", name: "Bench Press", sessions: [])

        for kind in Finding.Kind.allCases {
            #expect(RoutineChangeBuilder.change(for: kind, lift: tooManyReps, snapshot: snapshot, now: now) == nil)
            #expect(RoutineChangeBuilder.change(for: kind, lift: empty, snapshot: snapshot, now: now) == nil)
        }
    }

    @Test func thereIsNoChangeForALiftTooLightToRoundDown() {
        let snapshot = snapshot([push, legs], performed: [("r-push", 3), ("r-legs", 1)])
        // Anything derived from 2 kg rounds down to nothing.
        let light = lift([(3, 2, 10)])

        for kind in [Finding.Kind.staleStimulus, .frequency] {
            #expect(RoutineChangeBuilder.change(for: kind, lift: light, snapshot: snapshot, now: now) == nil)
        }
    }

    @Test func weightsRoundDownToTheStep() {
        #expect(RoutineChangeBuilder.weightStep == 2.5)
        #expect(RoutineChangeBuilder.roundedDown(92.1) == 90)
        #expect(RoutineChangeBuilder.roundedDown(92.49) == 90)
        #expect(RoutineChangeBuilder.roundedDown(92.5) == 92.5)
        #expect(RoutineChangeBuilder.roundedDown(2.4) == 0)
        // A whole step that floating point left a hair short stays a whole step.
        #expect(RoutineChangeBuilder.roundedDown(89.99999999999999) == 90)
    }
}
