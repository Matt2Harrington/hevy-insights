import DemoData
import Foundation
import Testing

@testable import Engine

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}()

private func day(_ daysAgo: Int) -> Date { now.addingTimeInterval(-Double(daysAgo) * 86_400) }

/// A repeatable run of values between 0 and 1 with no pattern in it.
private func noise(_ count: Int, seed: UInt64) -> [Double] {
    var state = seed
    return (0..<count).map { _ in
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 33) / Double(1 << 31)
    }
}

struct CorrelationTests {
    @Test func valuesThatRiseTogetherScoreOneHoweverUnevenly() throws {
        let together = try #require(Correlation([1, 2, 3, 4, 5], [1, 4, 9, 16, 1_000]))
        #expect(abs(together.coefficient - 1) < 1e-9)
        #expect(together.chance < 0.001)
        let opposite = try #require(Correlation([1, 2, 3, 4, 5], [9, 7, 5, 3, 1]))
        #expect(abs(opposite.coefficient + 1) < 1e-9)
    }

    @Test func aKnownCoefficientAndItsChance() throws {
        // Rank differences 1, 1, 1, 1, 1, 1, 0, 0, 0, 0: 1 - 6 * 6 / (10 * 99) = 0.9636.
        let result = try #require(Correlation([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], [2, 1, 4, 3, 6, 5, 7, 8, 9, 10]))
        #expect(abs(result.coefficient - 0.963_636) < 1e-5)
        #expect(result.count == 10)
    }

    @Test func equalValuesShareARank() {
        #expect(Correlation.ranks(of: [7, 5, 7, 1]) == [2.5, 1, 2.5, 0])
    }

    @Test func nothingToCompareIsNil() {
        #expect(Correlation([1, 2, 3], [1, 2, 3]) == nil)
        #expect(Correlation([1, 1, 1, 1], [1, 2, 3, 4]) == nil)
        #expect(Correlation([1, 2, 3, 4], [1, 2, 3]) == nil)
    }

    @Test func removingDriftLeavesOnlyWhatIsAroundTheLine() {
        let dates = (0..<4).map { now.addingTimeInterval(Double($0) * 86_400) }
        let flat = Correlation.removingDrift(from: [10, 12, 14, 16], over: dates)
        #expect(flat.allSatisfy { abs($0) < 1e-9 })
    }
}

struct TrainingDayTests {
    private func session(_ daysAgo: Int, _ weightKg: Double, _ reps: Int = 5) -> LiftSession {
        LiftSession(date: day(daysAgo), sets: [
            LiftSet(kind: .warmup, weightKg: 40, reps: 10), LiftSet(weightKg: weightKg, reps: reps),
        ])
    }

    @Test func aSessionIsComparedWithTheThreeBeforeIt() throws {
        let days = TrainingDay.all(
            from: [[session(21, 100), session(14, 100), session(7, 100), session(0, 110)]], calendar: calendar
        )
        #expect(days.count == 4)
        #expect(days.dropLast().allSatisfy { $0.strength == nil && $0.volume == nil })
        #expect(abs(try #require(days.last?.strength) - 0.10) < 1e-9)
        #expect(abs(try #require(days.last?.volume) - 0.10) < 1e-9)
    }

    @Test func liftsDoneOnOneDayAreAveragedAndTheirSetsAdded() throws {
        let earlier = [21, 14, 7]
        let days = TrainingDay.all(
            from: [
                earlier.map { session($0, 100) } + [session(0, 110)],
                earlier.map { session($0, 50) } + [session(0, 50)],
            ],
            calendar: calendar
        )
        // Warm-ups are not counted.
        #expect(days.last?.sets == 2)
        #expect(abs(try #require(days.last?.strength) - 0.05) < 1e-9)
    }

    @Test func sessionsFromLongAgoAreNotRecent() {
        let days = TrainingDay.all(
            from: [[session(60, 100), session(14, 100), session(7, 100), session(0, 110)]], calendar: calendar
        )
        #expect(days.last?.strength == nil)
    }
}

struct CorrelationAnalysisTests {
    private let rules = CorrelationAnalysis()

    private func finding(
        _ outcome: CorrelationFinding.Outcome, _ factor: CorrelationFinding.Factor, in findings: [CorrelationFinding]
    ) -> CorrelationFinding? {
        findings.first { $0.id == .init(outcome: outcome, factor: factor) }
    }

    /// A session every other day, each as strong as the sleep before it was long.
    private func sleepDrivesStrength(sessions: Int) -> [CorrelationFinding] {
        let values = noise(sessions, seed: 7)
        return rules.analyze(
            training: values.enumerated().map { TrainingDay(date: day($0 * 2), sets: 9, strength: $1 / 10) },
            health: values.enumerated().map { DailyHealth(date: day($0 * 2), sleepHours: 6 + $1 * 2) },
            nutrition: [], now: now, calendar: calendar
        )
    }

    @Test func aStrongPatternIsFoundWithMediumConfidence() throws {
        let result = try #require(finding(.strength, .sleep, in: sleepDrivesStrength(sessions: 20)))
        #expect(result.verdict == .pattern(.medium))
        #expect(result.points.count == 20)
        #expect(result.points.map(\.date) == result.points.map(\.date).sorted())
        let split = try #require(result.split)
        #expect(split.above > split.rest)
        #expect(split.daysAbove + split.daysRest == 20)
    }

    @Test func tooFewDaysIsNotEnoughData() throws {
        let result = try #require(finding(.strength, .sleep, in: sleepDrivesStrength(sessions: 13)))
        #expect(result.verdict == .notEnoughData(needed: 14))
        #expect(result.coefficient == nil)
        #expect(result.split == nil)
    }

    @Test func pairsThatShareNoDaysAreLeftOut() {
        // No food was logged and HRV was never measured, so only two pairs have anything to compare.
        #expect(sleepDrivesStrength(sessions: 20).map(\.id) == [
            .init(outcome: .strength, factor: .sleep), .init(outcome: .sleep, factor: .sets),
        ])
        #expect(rules.analyze(training: [], health: [], nutrition: [], now: now, calendar: calendar).isEmpty)
    }

    @Test func unrelatedValuesAreNotAPattern() throws {
        let (a, b) = (noise(40, seed: 1), noise(40, seed: 99))
        let findings = rules.analyze(
            training: a.enumerated().map { TrainingDay(date: day($0 * 2), sets: 9, strength: $1) },
            health: b.enumerated().map { DailyHealth(date: day($0 * 2), sleepHours: $1) },
            nutrition: [], now: now, calendar: calendar
        )
        #expect(try #require(finding(.strength, .sleep, in: findings)).verdict == .noClearPattern)
    }

    /// Sleep and calories both climb for three months but are unrelated from one day to the next.
    @Test func sharedDriftAloneIsNotAPattern() throws {
        let (a, b) = (noise(80, seed: 3), noise(80, seed: 41))
        let findings = rules.analyze(
            training: [],
            health: a.enumerated().map { DailyHealth(date: day($0), sleepHours: 9 - Double($0) * 0.03 + $1 * 0.5) },
            nutrition: b.enumerated().map { DailyNutrition(date: day($0), energyKcal: 3_000 - Double($0) * 10 + $1 * 200) },
            now: now, calendar: calendar
        )
        let result = try #require(finding(.sleep, .energy, in: findings))
        #expect(try #require(result.coefficient) > 0.7)
        #expect(result.verdict == .noClearPattern)
    }

    @Test func foodIsTakenFromTheDayBeforeAndSleepFromTheSameMorning() throws {
        let findings = rules.analyze(
            training: [TrainingDay(date: day(3), sets: 9, strength: 0.02)],
            health: [DailyHealth(date: day(3), sleepHours: 8), DailyHealth(date: day(4), sleepHours: 5)],
            nutrition: [
                DailyNutrition(date: day(3), energyKcal: 2_000), DailyNutrition(date: day(4), energyKcal: 2_600),
            ],
            now: now, calendar: calendar
        )
        #expect(finding(.strength, .sleep, in: findings)?.points.map(\.factor) == [8])
        #expect(finding(.strength, .energy, in: findings)?.points.map(\.factor) == [2_600])
    }

    @Test func partlyLoggedFoodDaysAreSkipped() {
        let findings = rules.analyze(
            training: [TrainingDay(date: day(3), sets: 9, strength: 0.02)], health: [],
            nutrition: [DailyNutrition(date: day(4), energyKcal: 400, proteinG: 20)], now: now, calendar: calendar
        )
        #expect(findings.isEmpty)
    }

    @Test func restDaysCountAsNoSetsButOnlyOnceTrainingHasStarted() throws {
        let findings = rules.analyze(
            training: [TrainingDay(date: day(3), sets: 9)],
            health: (0...5).map { DailyHealth(date: day($0), sleepHours: 7) },
            nutrition: [], now: now, calendar: calendar
        )
        // The nights after days 3, 2 and 1. Days 5 and 4 are before the first workout.
        #expect(try #require(finding(.sleep, .sets, in: findings)).points.map(\.factor) == [9, 0, 0])
    }

    @Test func daysOutsideTheWindowAreIgnored() {
        let findings = rules.analyze(
            training: [TrainingDay(date: day(95), sets: 9, strength: 0.1)],
            health: [DailyHealth(date: day(95), sleepHours: 8)], nutrition: [], now: now, calendar: calendar
        )
        #expect(findings.isEmpty)
    }

    /// One pair that just clears the chance bar, among many that do not, could be luck.
    @Test func aWeakPatternAmongManyPairsGetsLowConfidence() throws {
        let sleep = noise(60, seed: 5)
        let other = (0..<6).map { noise(60, seed: UInt64(100 + $0)) }
        let findings = rules.analyze(
            training: (0..<60).map {
                TrainingDay(date: day($0), sets: 9, strength: sleep[$0] * 0.1 + other[0][$0], volume: other[1][$0])
            },
            health: (0..<60).map {
                DailyHealth(date: day($0), sleepHours: sleep[$0], hrvSDNN: other[2][$0], restingHR: other[3][$0])
            },
            nutrition: (0..<60).map {
                DailyNutrition(date: day($0), energyKcal: 2_000 + other[4][$0] * 500, proteinG: 100 + other[5][$0] * 50)
            },
            now: now, calendar: calendar
        )
        let result = try #require(finding(.strength, .sleep, in: findings))
        #expect(result.verdict == .pattern(.low))

        // The same days with nothing else tested: the one pair stands out.
        let alone = rules.analyze(
            training: result.points.map { TrainingDay(date: $0.date, sets: 9, strength: $0.outcome) },
            health: result.points.map { DailyHealth(date: $0.date, sleepHours: $0.factor) },
            nutrition: [], now: now, calendar: calendar
        )
        #expect(finding(.strength, .sleep, in: alone)?.verdict == .pattern(.medium))
    }

    @Test func patternsComeFirstThenUnclearThenTooFewDays() {
        let demo = DemoDay.health(now: now)
        let findings = rules.analyze(
            training: TrainingDay.all(from: DemoLifts.all(now: now).map(\.sessions)),
            health: demo.history + [demo.lastNight], nutrition: DemoDay.nutrition(now: now), now: now
        )
        #expect(findings.first?.id == .init(outcome: .strength, factor: .sleep))
        #expect(findings.first?.verdict == .pattern(.medium))
        #expect(Set(findings.map(\.outcome)).count == 4)
        for outcome in CorrelationFinding.Outcome.allCases {
            let hasPattern = findings.filter { $0.outcome == outcome }.map { $0.confidence != nil }
            #expect(hasPattern == hasPattern.sorted { $0 && !$1 })
        }
    }
}
