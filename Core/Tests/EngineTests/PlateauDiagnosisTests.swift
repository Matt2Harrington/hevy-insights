import DemoData
import Engine
import Foundation
import Testing

@Suite struct PlateauDiagnosisTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let diagnosis = PlateauDiagnosis()

    func sessions(_ entries: [(Int, Double, Int)]) -> [LiftSession] {
        entries.map { daysAgo, weightKg, reps in
            LiftSession(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                sets: [LiftSet(weightKg: weightKg, reps: reps)]
            )
        }
    }

    func finding(_ kind: Finding.Kind, in findings: [Finding]) throws -> Finding {
        try #require(findings.first { $0.kind == kind })
    }

    @Test func onceAWeekHoldsForFrequency() throws {
        let findings = diagnosis.diagnose(
            sessions: sessions([(30, 100, 5), (23, 102.5, 5), (16, 100, 6), (9, 105, 4), (2, 100, 5)]), now: now)

        let frequency = try finding(.frequency, in: findings)
        #expect(frequency.verdict == .holds)
        #expect(frequency.evidence == .frequency(sessions: 5, sessionsPerWeek: 1, longestGapDays: 7, earlierPerWeek: nil))
        // Nothing earlier to compare with.
        #expect(frequency.confidence == .low)
    }

    /// Five weekly sessions in the window, after sessions on the given days before it.
    func weekly(after earlier: [Int]) throws -> (confidence: Confidence?, earlierPerWeek: Double?) {
        let days = earlier.sorted(by: >) + [30, 23, 16, 9, 2]
        let found = try finding(.frequency, in: diagnosis.diagnose(sessions: sessions(days.map { ($0, 100, 5) }), now: now))
        #expect(found.verdict == .holds)
        guard case .frequency(_, _, _, let rate) = found.evidence else { return (nil, nil) }
        return (found.confidence, rate)
    }

    @Test func onceAWeekCountsForMoreWhenItUsedToBeTwice() throws {
        let twice = try weekly(after: (0..<20).map { 36 + $0 * 7 / 2 })
        #expect(twice.confidence == .medium)
        #expect(abs(try #require(twice.earlierPerWeek) - 2) < 0.1)

        // Once a week before the stall as well, while the lift was improving.
        let same = try weekly(after: (0..<12).map { 37 + $0 * 7 })
        #expect(same.confidence == .low)
        #expect(abs(try #require(same.earlierPerWeek) - 1) < 0.1)
    }

    @Test func aLiftThatWasNewIsComparedFromItsFirstSession() throws {
        // Twice a week, but only for the three weeks before the window.
        let new = try weekly(after: [56, 53, 49, 46, 42, 39, 36])
        #expect(new.confidence == .medium)
        #expect(abs(try #require(new.earlierPerWeek) - 2) < 0.1)

        // Two sessions are too few to compare with.
        let tooFew = try weekly(after: [44, 37])
        #expect(tooFew.confidence == .low)
        #expect(tooFew.earlierPerWeek == nil)
    }

    @Test func aLongGapCountsForMoreWhenThereWasNoneBefore() throws {
        // About as many sessions a week as before, but with a break of 16 days.
        let window = [33, 31, 29, 27, 11, 6, 2]
        let steady = (0..<14).map { 37 + $0 * 5 }.reversed()
        let first = diagnosis.diagnose(sessions: sessions((steady + window).map { ($0, 100, 5) }), now: now)
        #expect(try finding(.frequency, in: first).confidence == .medium)

        // The weeks before had a break like it.
        let broken = steady.filter { !(50...65).contains($0) }
        let again = diagnosis.diagnose(sessions: sessions((broken + window).map { ($0, 100, 5) }), now: now)
        #expect(try finding(.frequency, in: again).verdict == .holds)
        #expect(try finding(.frequency, in: again).confidence == .low)
    }

    @Test func twiceAWeekDoesNotHoldForFrequency() throws {
        let findings = diagnosis.diagnose(sessions: sessions((0..<10).map { ($0 * 3 + 1, 100, 5) }), now: now)
        #expect(try finding(.frequency, in: findings).verdict == .doesNotHold)
    }

    @Test func aLongGapHoldsForFrequencyEvenWhenTheAverageIsFine() throws {
        // Seven sessions in five weeks, but nothing for 16 days in the middle.
        let findings = diagnosis.diagnose(
            sessions: sessions([(33, 100, 5), (31, 100, 5), (29, 100, 5), (27, 100, 5), (11, 100, 5), (6, 100, 5), (2, 100, 5)]),
            now: now)

        let frequency = try finding(.frequency, in: findings)
        #expect(frequency.verdict == .holds)
        guard case .frequency(_, let perWeek, let gap, _) = frequency.evidence else {
            Issue.record("Expected frequency evidence")
            return
        }
        #expect(perWeek > 1)
        #expect(gap == 16)
    }

    @Test func theSameTopSetRepeatedHoldsForStaleStimulus() throws {
        let findings = diagnosis.diagnose(
            sessions: sessions([(30, 100, 5), (23, 100, 5), (16, 100, 4), (9, 100, 5), (2, 100, 5)]), now: now)

        let stale = try finding(.staleStimulus, in: findings)
        #expect(stale.verdict == .holds)
        #expect(stale.evidence == .staleStimulus(weightKg: 100, sessionsAtWeight: 5, sessions: 5, lowestReps: 4, highestReps: 5))
        // Even five out of five is only medium: a stuck lift repeats its weight anyway.
        #expect(stale.confidence == .medium)
    }

    @Test func variedWeightsDoNotHoldForStaleStimulus() throws {
        let findings = diagnosis.diagnose(
            sessions: sessions([(30, 100, 5), (23, 95, 8), (16, 105, 3), (9, 100, 5), (2, 90, 10)]), now: now)
        #expect(try finding(.staleStimulus, in: findings).verdict == .doesNotHold)
    }

    @Test func sameWeightWithWidelyVaryingRepsDoesNotHold() throws {
        let findings = diagnosis.diagnose(
            sessions: sessions([(30, 100, 3), (23, 100, 5), (16, 100, 8), (9, 100, 4), (2, 100, 6)]), now: now)
        #expect(try finding(.staleStimulus, in: findings).verdict == .doesNotHold)
    }

    @Test func tooFewSessionsIsNotEnoughData() throws {
        let findings = diagnosis.diagnose(sessions: sessions([(20, 100, 5)]), now: now)

        #expect(findings.allSatisfy { $0.verdict == .notEnoughData && $0.evidence == nil && $0.confidence == nil })
        #expect(findings.count == Finding.Kind.allCases.count)
    }

    @Test func sessionsOutsideTheWindowAreIgnored() throws {
        // Varied work two months ago must not hide five identical recent sessions.
        let findings = diagnosis.diagnose(
            sessions: sessions([
                (70, 80, 8), (63, 85, 6), (56, 90, 5),
                (30, 100, 5), (23, 100, 5), (16, 100, 5), (9, 100, 5), (2, 100, 5),
            ]), now: now)
        #expect(try finding(.staleStimulus, in: findings).verdict == .holds)
    }

    @Test func findingsThatHoldComeFirstMostConfidentFirst() {
        // Twice a week (frequency does not hold) at an unchanged top set (stale stimulus holds).
        let twiceWeekly = diagnosis.diagnose(sessions: sessions((0..<10).map { ($0 * 3 + 1, 100, 5) }), now: now)
        // Everything that needs more than the lift's own recent sessions was not tested and comes last.
        #expect(twiceWeekly.map(\.kind) == [.staleStimulus, .frequency, .recovery, .fatigue, .order, .nutrition, .bodyWeight])
        #expect(twiceWeekly.map(\.verdict) == [.holds, .doesNotHold] + Array(repeating: .notEnoughData, count: 5))

        // Both hold for the demo bench; the repeated top set comes after anything else that holds.
        let bench = diagnosis.diagnose(sessions: DemoLifts.stalledBench(now: now).sessions, now: now)
        #expect(bench.prefix(3).map(\.kind) == [.frequency, .staleStimulus, .fatigue])
        #expect(bench.prefix(3).map(\.verdict) == [.holds, .holds, .doesNotHold])
        // It was benched once a week while it was climbing too.
        #expect(bench.prefix(2).map(\.confidence) == [.low, .medium])
        #expect(bench.dropFirst(3).allSatisfy { $0.verdict == .notEnoughData })
    }

    @Test func aRepeatedTopSetComesAfterALessConfidentExplanation() {
        // Twice a week, so frequency does not hold, and always done after the same muscles.
        let placements = (0..<10).map {
            LiftPlacement(date: now.addingTimeInterval(-Double($0 * 3 + 1) * 86_400), sameMuscleSetsBefore: 4)
        }
        let findings = diagnosis.diagnose(
            sessions: sessions((0..<10).map { ($0 * 3 + 1, 100, 5) }), now: now, placements: placements)

        #expect(findings.prefix(2).map(\.kind) == [.order, .staleStimulus])
        #expect(findings.prefix(2).map(\.verdict) == [.holds, .holds])
        #expect(findings.prefix(2).map(\.confidence) == [.low, .medium])
    }

    // MARK: Recovery

    /// `during` for the 35 days of the window and `before` for the 55 days ahead of it, with an
    /// ordinary swing from night to night.
    func nights(sleep: (before: Double, during: Double)?, hrv: (before: Double, during: Double)? = nil) -> [DailyHealth] {
        (0..<90).map { daysAgo in
            let swing = Double(daysAgo % 5) - 2
            return DailyHealth(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                sleepHours: sleep.map { (daysAgo < 35 ? $0.during : $0.before) + swing * 0.4 },
                hrvSDNN: hrv.map { (daysAgo < 35 ? $0.during : $0.before) + swing * 4 }
            )
        }
    }

    func recovery(_ health: [DailyHealth]) throws -> Finding {
        try finding(.recovery, in: diagnosis.diagnose(sessions: [], now: now, health: health))
    }

    @Test func shorterNightsDuringTheStallHoldForRecovery() throws {
        let found = try recovery(nights(sleep: (before: 7.5, during: 6.6)))

        #expect(found.verdict == .holds)
        #expect(found.confidence == .medium)
        guard case .recovery(let sleep?, true, nil, false) = found.evidence else {
            Issue.record("Expected shorter sleep, got \(String(describing: found.evidence))")
            return
        }
        #expect(abs(sleep.during - 6.6) < 0.01)
        #expect(abs(sleep.before - 7.5) < 0.01)
    }

    @Test func aFewMinutesLessSleepDoesNotHold() throws {
        #expect(try recovery(nights(sleep: (before: 7.5, during: 7.2))).verdict == .doesNotHold)
    }

    @Test func lowerVariabilityHoldsOnItsOwn() throws {
        let found = try recovery(nights(sleep: (before: 7.5, during: 7.5), hrv: (before: 60, during: 50)))
        #expect(found.verdict == .holds)
        guard case .recovery(_, false, _, true) = found.evidence else {
            Issue.record("Expected lower variability only")
            return
        }
    }

    @Test func aBigSwingWithTooFewNightsIsNotTested() throws {
        let few = nights(sleep: (before: 8, during: 5)).filter { $0.date > now.addingTimeInterval(-45 * 86_400) }
        #expect(try recovery(few).verdict == .notEnoughData)
    }

    @Test func aDifferenceInsideTheUsualSwingDoesNotHold() throws {
        // Nights between 3 and 11 hours: half an hour less on average says nothing.
        let wild = (0..<90).map { daysAgo in
            DailyHealth(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                sleepHours: (daysAgo < 35 ? 6.5 : 7.1) + (daysAgo.isMultiple(of: 2) ? 4 : -4)
            )
        }
        #expect(try recovery(wild).verdict == .doesNotHold)
    }

    // MARK: Fatigue

    /// Sessions of `sets` equal sets.
    func volume(_ entries: [(daysAgo: Int, weightKg: Double, sets: Int)]) -> [LiftSession] {
        entries.map { entry in
            LiftSession(
                date: now.addingTimeInterval(-Double(entry.daysAgo) * 86_400),
                sets: Array(repeating: LiftSet(weightKg: entry.weightKg, reps: 5), count: entry.sets)
            )
        }
    }

    @Test func moreSetsWithWeakerSessionsHoldsForFatigue() throws {
        let sessions = volume(
            [66, 59, 52, 45, 38].map { ($0, 100, 3) } + [31, 24, 17, 10, 3].map { ($0, 96, 6) }
        )
        let found = try finding(.fatigue, in: diagnosis.diagnose(sessions: sessions, now: now))

        #expect(found.verdict == .holds)
        #expect(found.confidence == .low)
        guard case .fatigue(let sets, let estimate) = found.evidence else {
            Issue.record("Expected fatigue evidence")
            return
        }
        #expect(sets == Finding.Comparison(during: 6, before: 3))
        #expect(abs(estimate.change + 0.04) < 0.001)
    }

    @Test func moreSetsAtTheSameStrengthIsNotFatigue() throws {
        let sessions = volume([66, 59, 52, 45, 38].map { ($0, 100, 3) } + [31, 24, 17, 10, 3].map { ($0, 100, 6) })
        #expect(try finding(.fatigue, in: diagnosis.diagnose(sessions: sessions, now: now)).verdict == .doesNotHold)
    }

    @Test func weakerSessionsOnTheSameWorkIsNotFatigue() throws {
        let sessions = volume([66, 59, 52, 45, 38].map { ($0, 100, 3) } + [31, 24, 17, 10, 3].map { ($0, 95, 3) })
        #expect(try finding(.fatigue, in: diagnosis.diagnose(sessions: sessions, now: now)).verdict == .doesNotHold)
    }

    // MARK: Order

    func order(_ window: [Int], earlier: [Int]) throws -> Finding {
        let placements = window.enumerated().map { ($0.offset * 7 + 2, $0.element) }
            + earlier.enumerated().map { ($0.offset * 7 + 37, $0.element) }
        return try finding(.order, in: diagnosis.diagnose(sessions: [], now: now, placements: placements.map {
            LiftPlacement(date: now.addingTimeInterval(-Double($0.0) * 86_400), sameMuscleSetsBefore: $0.1)
        }))
    }

    @Test func comingLateHoldsMoreFirmlyWhenItIsNew() throws {
        let moved = try order([6, 6, 4, 6, 6], earlier: [0, 0, 0, 0])
        #expect(moved.verdict == .holds)
        #expect(moved.confidence == .medium)
        #expect(moved.evidence == .order(sessionsAfterOthers: 5, sessions: 5, earlierShare: 0))

        // It was always done late, also while it improved.
        let always = try order([6, 6, 4, 6, 6], earlier: [6, 6, 6])
        #expect(always.verdict == .holds)
        #expect(always.confidence == .low)
    }

    @Test func comingFirstMostDaysDoesNotHoldForOrder() throws {
        #expect(try order([0, 0, 6, 0, 6], earlier: []).verdict == .doesNotHold)
        #expect(try order([6, 6, 6], earlier: []).verdict == .notEnoughData)
    }

    // MARK: Body weight

    func bodyWeight(from start: Double, to end: Double) throws -> Finding {
        let weights = stride(from: 0, through: 48, by: 3).map { daysAgo in
            DailyBodyWeight(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400), weightKg: end + (start - end) * Double(daysAgo) / 48
            )
        }
        return try finding(.bodyWeight, in: diagnosis.diagnose(sessions: [], now: now, bodyWeights: weights))
    }

    @Test func losingWeightHoldsForBodyWeight() throws {
        let found = try bodyWeight(from: 84, to: 80)
        #expect(found.verdict == .holds)
        guard case .bodyWeight(let weight) = found.evidence else {
            Issue.record("Expected body weight evidence")
            return
        }
        #expect(weight.during < weight.before)
    }

    @Test func steadyOrRisingWeightDoesNotHold() throws {
        #expect(try bodyWeight(from: 82.4, to: 82).verdict == .doesNotHold)
        #expect(try bodyWeight(from: 80, to: 84).verdict == .doesNotHold)
    }
}
