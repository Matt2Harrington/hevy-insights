import Engine
import Foundation
import HevyKit
import Testing

@testable import InsightsData

struct TrainingLogTests {
    @Test func aLiftsLogIsNewestFirstWithItsWorkoutTitle() {
        let log = TrainingHistory.log(of: "bench", in: [
            workout("old", daysAgo: 9, [exercise("bench", "Bench", [set(0, 100, 5)])]),
            workout("new", daysAgo: 2, [exercise("bench", "Bench", [set(0, 60, 10, .warmup), set(1, 102.5, 5)])]),
            workout("legs", daysAgo: 1, [exercise("squat", "Squat", [set(0, 140, 5)])]),
        ])
        #expect(log.map(\.id) == ["new", "old"])
        #expect(log.first?.workoutTitle == "Workout")
        #expect(log.first?.sets.map(\.kind) == [.warmup, .normal])
    }

    @Test func repeatedEntriesJoinAndSetsWithNoRepsAreDropped() {
        let log = TrainingHistory.log(of: "bench", in: [
            workout("a", daysAgo: 1, [
                exercise("bench", "Bench", index: 2, [set(0, 80, 8)]),
                exercise("bench", "Bench", index: 0, [set(1, 100, nil), set(0, 100, 5)]),
            ])
        ])
        #expect(log.first?.sets.map(\.weightKg) == [100, 80])
    }

    @Test func theLogMatchesTheSessionsTheRulesWorkOn() {
        let snapshot = DemoHevy.snapshot(now: now)
        for history in TrainingHistory.liftHistories(from: snapshot.workouts) {
            let log = TrainingHistory.log(of: history.templateID, in: snapshot.workouts)
            #expect(log.reversed().map(\.sets) == history.sessions.map(\.sets))
        }
    }
}

struct TrainingWeekTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    @Test func theWeekIsSevenDaysEndingTodayWithTrainingDaysMarked() {
        let week = TrainingHistory.week(
            from: [
                workout("a", daysAgo: 0, [exercise("bench", "Bench", [set(0, 60, 10, .warmup), set(1, 100, 5)])]),
                workout("b", daysAgo: 3, [exercise("squat", "Squat", [set(0, 140, 5), set(1, 140, 5)])]),
            ],
            now: now, calendar: calendar
        )
        #expect(week.days.map(\.didTrain) == [false, false, false, true, false, false, true])
        #expect(week.days.last?.date == calendar.startOfDay(for: now))
        #expect(week.workouts == 2)
        #expect(week.duration == 7_200)
        #expect(week.sets == 3)
        #expect(week.tonnageKg == 1_900)
    }

    @Test func olderAndFutureWorkoutsAreLeftOut() {
        let week = TrainingHistory.week(
            from: [
                workout("old", daysAgo: 7, [exercise("bench", "Bench", [set(0, 100, 5)])]),
                workout("future", daysAgo: -1, [exercise("bench", "Bench", [set(0, 100, 5)])]),
            ],
            now: now, calendar: calendar
        )
        #expect(week.workouts == 0)
        #expect(week.sets == 0)
        #expect(week.days.allSatisfy { !$0.didTrain })
    }
}
