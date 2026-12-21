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
        #expect(frequency.evidence == .frequency(sessions: 5, sessionsPerWeek: 1, longestGapDays: 7))
        #expect(frequency.confidence == .medium)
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
        guard case .frequency(_, let perWeek, let gap) = frequency.evidence else {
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
        #expect(stale.confidence == .high)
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
        // With no food log, the nutrition check was not tested and comes last.
        #expect(twiceWeekly.map(\.kind) == [.staleStimulus, .frequency, .nutrition])
        #expect(twiceWeekly.map(\.verdict) == [.holds, .doesNotHold, .notEnoughData])

        // Both hold for the demo bench; stale stimulus is the more confident of the two.
        let bench = diagnosis.diagnose(sessions: DemoLifts.stalledBench(now: now).sessions, now: now)
        #expect(bench.map(\.kind) == [.staleStimulus, .frequency, .nutrition])
        #expect(bench.map(\.verdict) == [.holds, .holds, .notEnoughData])
        #expect(bench.map(\.confidence) == [.high, .medium, nil])
    }
}
