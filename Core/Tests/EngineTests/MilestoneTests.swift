@testable import Engine
import Foundation
import Testing

@Suite struct MilestoneTests {
    /// A Friday. Weeks run from Monday here.
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    func workouts(_ daysAgo: [Int], tonnage: Double = 0, lifts: [String: Double] = [:]) -> [MilestoneWorkout] {
        daysAgo.map {
            MilestoneWorkout(
                id: "w\($0)", date: now.addingTimeInterval(-Double($0) * 86_400), tonnageKg: tonnage, heaviestKg: lifts
            )
        }
    }

    func reached(_ workouts: [MilestoneWorkout], _ rules: MilestoneRules = .kilograms) -> [Milestone] {
        rules.reached(in: workouts, calendar: calendar)
    }

    @Test func theTenthWorkoutEarnsAMedalOnItsDay() throws {
        // Every ten days, so there is never a run of weeks.
        let found = reached(workouts((0..<12).map { $0 * 14 }))
        #expect(found.map(\.kind) == [.workouts])
        #expect(found.first?.mark == 10)
        // The tenth of twelve, counted from the oldest.
        #expect(found.first?.sessionID == "w28")
    }

    @Test func weeksInARowCountCalendarWeeksNotWorkouts() {
        let twiceAWeek = workouts([0, 2, 7, 9, 14, 16, 21, 23])
        let found = reached(twiceAWeek).filter { $0.kind == .weeksInARow }
        #expect(found.map(\.mark) == [4])
        #expect(found.first?.date == now.addingTimeInterval(-2 * 86_400))
    }

    @Test func aMissedWeekStartsTheRunAgain() {
        #expect(reached(workouts([0, 7, 14, 28, 35, 42])).isEmpty)
    }

    @Test func aRunReachedTwiceEarnsOneMedal() {
        let twoRuns = workouts([0, 7, 14, 21, 70, 77, 84, 91])
        #expect(reached(twoRuns).filter { $0.kind == .weeksInARow }.map(\.mark) == [4])
    }

    @Test func totalWeightAddsUpInTheirOwnUnit() {
        let heavy = workouts([40, 20, 0], tonnage: 4_000)
        // 12,000 kg, which is 26,455 lb.
        #expect(reached(heavy).filter { $0.kind == .totalWeight }.map(\.mark) == [10_000])
        #expect(reached(heavy, .pounds).filter { $0.kind == .totalWeight }.map(\.mark) == [25_000])
    }

    @Test func aLiftCountsAtWholePlatesAndOnlyTheHighestAtOnce() {
        let sessions = workouts([40], lifts: ["squat": 102.5]) + workouts([20], lifts: ["squat": 137.5])
            + workouts([0], lifts: ["squat": 140])
        let found = reached(sessions)
        // Starting at 102.5 passes 60 and 100 together.
        #expect(found.map(\.mark) == [100, 140])
        #expect(found.allSatisfy { $0.kind == .lift("squat") })
    }

    @Test func poundsSurviveBeingStoredInKilograms() {
        #expect(reached(workouts([0], lifts: ["bench": 102.05]), .pounds).map(\.mark) == [225])
        #expect(reached(workouts([0], lifts: ["bench": 101.6]), .pounds).map(\.mark) == [135])
    }

    @Test func progressPointsAtTheNextMark() throws {
        let progress = MilestoneRules.kilograms.progress(
            in: workouts([0, 7, 14, 21, 28], tonnage: 3_000), now: now, calendar: calendar
        )
        #expect(progress == [
            MilestoneProgress(kind: .workouts, current: 5, next: 10),
            MilestoneProgress(kind: .weeksInARow, current: 5, next: 8),
            MilestoneProgress(kind: .totalWeight, current: 15_000, next: 25_000),
        ])
        #expect(try #require(progress.first).fraction == 0.5)
    }

    @Test func aRunSurvivesThisWeekButNotAMissedOne() {
        func run(_ daysAgo: [Int]) -> Double? {
            MilestoneRules.kilograms.progress(in: workouts(daysAgo), now: now, calendar: calendar)
                .first { $0.kind == .weeksInARow }?.current
        }
        // Nothing yet this week.
        #expect(run([7, 14, 21]) == 3)
        #expect(run([14, 21, 28]) == 0)
    }

    @Test func noWorkoutsHaveNoProgress() {
        #expect(MilestoneRules.kilograms.progress(in: [], now: now, calendar: calendar).isEmpty)
        #expect(reached([]).isEmpty)
    }
}
