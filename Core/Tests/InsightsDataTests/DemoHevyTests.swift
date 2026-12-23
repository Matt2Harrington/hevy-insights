import DemoData
import Engine
import Foundation
import HevyKit
import InsightsData
import Testing

/// The demo account has to give the same numbers through the Hevy pipeline as the fixtures give directly.
@Suite struct DemoHevyTests {
    private let snapshot = DemoHevy.snapshot(now: now)

    private func pushDay() throws -> Routine {
        try #require(snapshot.routines.first { $0.id == DemoHevy.plannedRoutineID })
    }

    private func bench() throws -> LiftHistory {
        try #require(TrainingHistory.liftHistories(from: snapshot.workouts).first { $0.templateID == "demo-bench" })
    }

    @Test func theWorkoutsMapBackToTheDemoLifts() throws {
        let histories = TrainingHistory.liftHistories(from: snapshot.workouts)
        let lifts = DemoLifts.all(now: now)
        let earlier = DemoLifts.earlier(now: now)

        // Push-ups are the only other exercise with repetitions.
        #expect(histories.count == lifts.count + 1)
        for lift in lifts {
            let history = try #require(histories.first { $0.name == lift.name })
            let sessions = earlier.filter { $0.name == lift.name }.flatMap(\.sessions) + lift.sessions
            #expect(history.sessions == sessions.sorted { $0.date < $1.date })
        }
    }

    @Test func theEarlierYearsStayOutOfEveryRecentWindow() throws {
        let recent = daysAgo(150)
        let histories = TrainingHistory.liftHistories(from: snapshot.workouts)

        #expect(DemoLifts.earlier(now: now).flatMap(\.sessions).allSatisfy { $0.date < recent })
        #expect(Set(TrainingHistory.mainLifts(from: histories, now: now).map(\.name)) == Set(DemoLifts.all(now: now).map(\.name)))
        for lift in DemoLifts.all(now: now) {
            let history = try #require(histories.first { $0.name == lift.name })
            #expect(
                PlateauDetector().assess(sessions: history.sessions, now: now)
                    == PlateauDetector().assess(sessions: lift.sessions, now: now)
            )
        }
    }

    @Test func theAccountIsWellFormed() {
        #expect(snapshot.syncedAt == now)
        #expect(snapshot.workouts == snapshot.workouts.sorted { $0.startTime > $1.startTime })
        #expect(Set(snapshot.workouts.map(\.id)).count == snapshot.workouts.count)
        let lifts = DemoLifts.all(now: now) + DemoLifts.earlier(now: now)
        let routineWorkouts = snapshot.workouts.filter { $0.routineID != nil }
        #expect(routineWorkouts.count == lifts.map(\.sessions.count).reduce(0, +))
        #expect(snapshot.routines.map(\.title) == ["Push Day", "Leg Day", "Pull Day", "Pull Day + Squat (Barbell)"])

        // Every exercise anywhere in the account has a template.
        let known = Set(snapshot.templates.map(\.id))
        let used = snapshot.workouts.flatMap(\.exercises).map(\.exerciseTemplateID)
            + snapshot.routines.flatMap(\.exercises).map(\.exerciseTemplateID)
        #expect(Set(used).isSubset(of: known))
        #expect(known.count == 9)

        // Every workout started from a routine has an exercise of that routine.
        for workout in routineWorkouts {
            let routine = snapshot.routines.first { $0.id == workout.routineID }
            #expect(routine?.exercises.contains { $0.exerciseTemplateID == workout.exercises.first?.exerciseTemplateID } == true)
        }
    }

    @Test func theTemplatesHaveTheirMuscleGroups() {
        let primary = Dictionary(uniqueKeysWithValues: snapshot.templates.map { ($0.title, $0.primaryMuscleGroup) })

        #expect(primary == [
            "Bench Press (Barbell)": .chest, "Incline Bench Press (Dumbbell)": .chest,
            "Overhead Press (Barbell)": .shoulders, "Triceps Pushdown": .triceps,
            "Squat (Barbell)": .quadriceps, "Deadlift (Barbell)": .lowerBack,
            "Push Up": .chest, "Plank": .abdominals, "Running": .cardio,
        ])
    }

    @Test func pushDayIsTheDemoPlan() throws {
        let session = SessionPlanner.session(for: try pushDay(), templates: snapshot.templates)
        let plan = DemoDay.plan

        #expect(session.title == plan.title)
        #expect(session.exercises.map(\.name) == plan.exercises.map(\.name))
        #expect(session.exercises.map(\.sets) == plan.exercises.map(\.sets))
        #expect(session.exercises.map(\.reps) == plan.exercises.map(\.reps))
        #expect(session.exercises.map(\.weightKg) == plan.exercises.map(\.weightKg))
        #expect(session.muscles == [.chest, .shoulders, .triceps])
    }

    @Test func theTrainingLoadMatchesTheDemoDay() throws {
        let muscles = SessionPlanner.session(for: try pushDay(), templates: snapshot.templates).muscles

        let sessions = TrainingHistory.sessions(from: snapshot.workouts, training: muscles, templates: snapshot.templates)
        let weeks = TrainingVolume.weekly(of: sessions, now: now, weeks: DemoDay.loadWeeks)

        #expect(DemoDay.loadWeeks == 12)
        #expect(weeks == DemoDay.loadHistory(now: now))
        #expect(TrainingVolume.load(from: weeks) == DemoDay.load(now: now))
        #expect(TrainingVolume.load(from: weeks) != nil)
    }

    @Test func theStalledBenchGetsARepChange() throws {
        let change = try #require(
            RoutineChangeBuilder.change(for: .staleStimulus, lift: try bench(), snapshot: snapshot, now: now)
        )

        #expect(change.sourceRoutineID == DemoHevy.plannedRoutineID)
        #expect(change.draft.title == "Push Day (rep change)")
        // 100 x 5 estimates 116.67; 116.67 / (1 + 8/30) = 92.1, rounded down to 90.
        let before = RoutineChange.SetLine(type: .normal, weightKg: 100, reps: 5, repRange: nil)
        let after = RoutineChange.SetLine(type: .normal, weightKg: 90, reps: 8, repRange: RepRange(start: 8, end: 10))
        #expect(change.diffs == [
            RoutineChange.ExerciseDiff(
                templateID: "demo-bench", name: "Bench Press (Barbell)",
                before: [before, before, before], after: [after, after, after]
            )
        ])
        // The other three exercises are copied as they are.
        let copy = RoutineDraft(copyOf: try pushDay(), title: "Push Day (rep change)")
        #expect(change.draft.exercises.count == 4)
        #expect(Array(change.draft.exercises.dropFirst()) == Array(copy.exercises.dropFirst()))
    }

    @Test func theStalledBenchCanBeAddedToLegDay() throws {
        // Of the routines without bench, Leg Day was done yesterday and Pull Day nine days ago.
        let change = try #require(
            RoutineChangeBuilder.change(for: .frequency, lift: try bench(), snapshot: snapshot, now: now)
        )

        #expect(change.sourceTitle == "Leg Day")
        #expect(change.draft.title == "Leg Day + Bench Press (Barbell)")
        #expect(change.draft.exercises.map(\.exerciseTemplateID) == ["demo-squat", "demo-bench"])
        let added = try #require(change.draft.exercises.last)
        #expect(added.sets == Array(repeating: RoutineDraft.Set(type: .normal, weightKg: 90, reps: 5), count: 3))
        #expect(change.diffs.map(\.before) == [[]])
        #expect(change.diffs.first?.after.count == 3)
    }

    @Test func theRotationPointsAtPullDayNext() {
        // Push was done 5 days ago, legs yesterday, pull 9 days ago.
        let next = SessionPlanner.nextSession(
            routines: snapshot.routines, workouts: snapshot.workouts, templates: snapshot.templates, now: now
        )

        #expect(next?.title == "Pull Day")
        #expect(next?.exercises.map(\.sets) == [3])
        #expect(next?.exercises.map(\.reps) == [5])
        #expect(next?.exercises.map(\.weightKg) == [160])
    }

    @Test func theSavedChangeHasWorkedOut() throws {
        let trial = try #require(DemoHevy.trials(now: now).first)
        #expect(snapshot.routines.contains { $0.id == trial.routineID && $0.title == trial.routineTitle })

        let review = trial.review(
            in: snapshot.workouts, histories: TrainingHistory.liftHistories(from: snapshot.workouts), now: now
        )

        #expect(review.status == .improved)
        #expect(review.start == daysAgo(32))
        // 132.5 x 5 before, 145 x 5 since.
        #expect(review.before?.weightKg == 132.5)
        #expect(review.after?.weightKg == 145)
    }

    @Test func theDemoAccountSurvivesTheCache() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)

        try await cache.save(snapshot)

        #expect(await cache.load() == snapshot)
    }
}
