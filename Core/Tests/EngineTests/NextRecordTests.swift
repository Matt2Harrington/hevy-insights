import DemoData
import Foundation
import Testing

@testable import Engine

@Suite struct NextRecordTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let planner = RecordPlanner()

    func sessions(_ entries: [(Int, Double, Int)]) -> [LiftSession] {
        entries.map { daysAgo, weightKg, reps in
            LiftSession(date: now.addingTimeInterval(-Double(daysAgo) * 86_400), sets: [LiftSet(weightKg: weightKg, reps: reps)])
        }
    }

    func next(_ sessions: [LiftSession], step: Double = 2.5) -> NextRecord? {
        planner.next(
            sessions: sessions, status: PlateauDetector().assess(sessions: sessions, now: now).status, weightStepKg: step, now: now
        )
    }

    @Test func offersOneMoreRepAndOneStepHeavier() throws {
        // 100 x 5 estimates 116.67. One more rep gives 120; 102.5 needs 5 reps to pass it, for 119.58.
        let record = try #require(OneRepMax.best(in: LiftSession(date: now, sets: [LiftSet(weightKg: 100, reps: 5)])))
        let targets = RecordPlanner.targets(beating: record, weightStepKg: 2.5)

        #expect(targets.map(\.weightKg) == [102.5, 100])
        #expect(targets.map(\.reps) == [5, 6])
        #expect(targets.allSatisfy { $0.estimateKg > record.value })
    }

    @Test func aRecordAtTheMostRepsCountedNeedsMoreWeight() throws {
        let record = try #require(OneRepMax.best(in: LiftSession(date: now, sets: [LiftSet(weightKg: 40, reps: 12)])))
        let targets = RecordPlanner.targets(beating: record, weightStepKg: 2.5)

        // 40 x 12 estimates 56, and 42.5 passes that at 10 reps.
        #expect(targets.map(\.weightKg) == [42.5])
        #expect(targets.map(\.reps) == [10])
    }

    @Test func aStepInPoundsIsAddedAsItIs() throws {
        let record = try #require(OneRepMax.best(in: LiftSession(date: now, sets: [LiftSet(weightKg: 102.058, reps: 5)])))
        let targets = RecordPlanner.targets(beating: record, weightStepKg: 2.268)
        #expect(targets.contains { abs($0.weightKg - 104.326) < 0.001 })
    }

    @Test func aSteadyClimbGetsARange() throws {
        let result = try #require(next(DemoLifts.progressingSquat(now: now).sessions))

        #expect(result.record.estimate.weightKg == 145)
        #expect(result.isWithinReach)
        guard case .weeks(let weeks, _) = result.forecast else {
            Issue.record("Expected a range, got \(result.forecast)")
            return
        }
        // A good day gets there sooner than an ordinary one.
        #expect(weeks == 3...4)
    }

    @Test func aPerfectLineIsForecastWhereItLeads() throws {
        // 0.5 kg a week as singles: 100 today, and 102.5 is the nearest record.
        let climbing = sessions((0...10).reversed().map { ($0 * 7, 100 - Double($0) * 0.5, 1) })
        let result = try #require(next(climbing))

        #expect(result.targets.first?.weightKg == 102.5)
        #expect(result.forecast == .weeks(5...5, confidence: .medium))
    }

    @Test func aSlowClimbIsTooFarOffToSay() throws {
        // 0.2 kg a week would need three months for 2.5 kg.
        let slow = sessions((0...10).reversed().map { ($0 * 7, 100 - Double($0) * 0.2, 1) })
        #expect(try #require(next(slow)).forecast == .tooFar)
    }

    @Test func aStalledLiftHasTargetsButNoForecast() throws {
        let result = try #require(next(DemoLifts.stalledBench(now: now).sessions))
        #expect(result.forecast == .stalled)
        #expect(result.targets.count == 2)
    }

    @Test func aNewLiftHasNoForecast() throws {
        let result = try #require(next(DemoLifts.newOverheadPress(now: now).sessions))
        #expect(result.forecast == .notEnoughData(sessions: 3, needed: 6))
    }

    @Test func erraticSessionsAreUnclear() throws {
        let erratic = sessions([(80, 100, 1), (70, 80, 1), (60, 104, 1), (50, 78, 1), (30, 106, 1), (20, 79, 1), (10, 107, 1), (3, 80, 1)])
        #expect(try #require(next(erratic)).forecast == .unclear)
    }

    @Test func anOldRecordFarAboveRecentWorkIsNotWithinReach() throws {
        let result = try #require(next(sessions([(400, 140, 3), (60, 90, 5), (30, 95, 5), (20, 95, 6), (10, 97.5, 5), (3, 100, 5)])))
        #expect(result.record.estimate.weightKg == 140)
        #expect(result.recentBest?.weightKg == 100)
        #expect(!result.isWithinReach)
    }

    @Test func aLiftWithNothingToEstimateHasNoNextRecord() {
        #expect(next(sessions([(10, 0, 8), (3, 40, 20)])) == nil)
    }
}
