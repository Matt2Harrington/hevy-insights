import Engine
import Foundation
import Testing

@Suite struct OneRepMaxTests {
    @Test func epleyMatchesTheFormula() throws {
        // 100 kg for 5: 100 * (1 + 5/30) = 116.67
        let estimate = try #require(OneRepMax.epley(weightKg: 100, reps: 5))
        #expect(abs(estimate - 116.6667) < 0.001)
        #expect(OneRepMax.epley(weightKg: 60, reps: 12) == 60 * 1.4)
    }

    @Test func aSingleIsTakenAtFaceValue() {
        #expect(OneRepMax.epley(weightKg: 140, reps: 1) == 140)
    }

    @Test(arguments: [(100.0, 13), (100.0, 0), (0.0, 5), (-20.0, 5)])
    func setsThatCannotBeEstimatedReturnNil(weightKg: Double, reps: Int) {
        #expect(OneRepMax.epley(weightKg: weightKg, reps: reps) == nil)
    }

    @Test func bestSetIgnoresWarmupsDropSetsAndHighReps() throws {
        let session = LiftSession(
            date: .now,
            sets: [
                LiftSet(kind: .warmup, weightKg: 200, reps: 5),   // would win if warmups counted
                LiftSet(kind: .dropset, weightKg: 190, reps: 5),  // would win if drop sets counted
                LiftSet(kind: .normal, weightKg: 100, reps: 5),   // 116.67
                LiftSet(kind: .failure, weightKg: 95, reps: 8),   // 120.33, the best
                LiftSet(kind: .normal, weightKg: 90, reps: 15),   // 135 by formula, but over 12 reps
            ]
        )

        let best = try #require(OneRepMax.best(in: session))

        #expect(best.weightKg == 95)
        #expect(best.reps == 8)
        #expect(abs(best.value - 120.3333) < 0.001)
    }

    @Test func aSessionWithNoComparableSetHasNoEstimate() {
        let session = LiftSession(
            date: .now,
            sets: [LiftSet(kind: .warmup, weightKg: 60, reps: 10), LiftSet(weightKg: 40, reps: 20)]
        )
        #expect(OneRepMax.best(in: session) == nil)
        #expect(OneRepMax.best(in: LiftSession(date: .now, sets: [])) == nil)
    }
}

@Suite struct TrendTests {
    @Test func trendIsOldestFirstAndSkipsSessionsWithNoComparableSet() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let sessions = [
            LiftSession(date: t0.addingTimeInterval(86_400 * 2), sets: [LiftSet(weightKg: 105, reps: 5)]),
            LiftSession(date: t0, sets: [LiftSet(weightKg: 100, reps: 5)]),
            LiftSession(date: t0.addingTimeInterval(86_400), sets: [LiftSet(kind: .warmup, weightKg: 60, reps: 10)]),
        ]

        let trend = OneRepMax.trend(of: sessions)

        #expect(trend.map(\.estimate.weightKg) == [100, 105])
        #expect(trend.map(\.date) == [t0, t0.addingTimeInterval(86_400 * 2)])
    }

    @Test func recordIsTheHighestEstimateAndTheEarliestWinsATie() throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let trend = OneRepMax.trend(
            of: [
                LiftSession(date: t0, sets: [LiftSet(weightKg: 100, reps: 5)]),
                LiftSession(date: t0.addingTimeInterval(86_400), sets: [LiftSet(weightKg: 105, reps: 5)]),
                LiftSession(date: t0.addingTimeInterval(86_400 * 2), sets: [LiftSet(weightKg: 105, reps: 5)]),
                LiftSession(date: t0.addingTimeInterval(86_400 * 3), sets: [LiftSet(weightKg: 102.5, reps: 5)]),
            ]
        )

        let record = try #require(OneRepMax.record(in: trend))

        #expect(record.estimate.weightKg == 105)
        #expect(record.date == t0.addingTimeInterval(86_400))
        #expect(OneRepMax.record(in: []) == nil)
    }
}
