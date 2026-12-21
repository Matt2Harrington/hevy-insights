import DemoData
import Engine
import Foundation
import Testing

@Suite struct PlateauDetectorTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let detector = PlateauDetector()

    /// Sessions of one working set each, as (days before now, weight, reps).
    func sessions(_ entries: [(Int, Double, Int)]) -> [LiftSession] {
        entries.map { daysAgo, weightKg, reps in
            LiftSession(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                sets: [LiftSet(weightKg: weightKg, reps: reps)]
            )
        }
    }

    @Test func aFlatLiftIsStalled() throws {
        let history = sessions([
            (70, 95, 5), (63, 97.5, 5), (56, 100, 5), (49, 100, 5),
            (30, 100, 5), (23, 100, 5), (16, 100, 5), (9, 100, 5), (2, 100, 5),
        ])

        let result = detector.assess(sessions: history, now: now)

        #expect(result.status == .stalled)
        let evidence = try #require(result.evidence)
        #expect(evidence.sessionsInWindow == 5)
        #expect(evidence.sessionsInBaseline == 4)
        #expect(evidence.change == 0)
        #expect(evidence.windowBest.weightKg == 100)
        #expect(result.confidence == .medium)
    }

    @Test func aLiftThatFellBackIsStalledAndShowsTheDrop() throws {
        let history = sessions([
            (60, 100, 5), (53, 100, 5), (46, 100, 5),
            (28, 95, 5), (21, 95, 5), (14, 95, 5), (7, 95, 5),
        ])

        let result = detector.assess(sessions: history, now: now)

        #expect(result.status == .stalled)
        #expect(abs(try #require(result.evidence).change - (-0.05)) < 0.0001)
    }

    @Test func aRisingLiftIsProgressing() throws {
        let history = sessions([
            (60, 100, 5), (53, 100, 5), (46, 102.5, 5),
            (28, 102.5, 5), (21, 105, 5), (14, 105, 5), (7, 107.5, 5),
        ])

        let result = detector.assess(sessions: history, now: now)

        #expect(result.status == .progressing)
        let evidence = try #require(result.evidence)
        #expect(evidence.windowBest.weightKg == 107.5)
        #expect(evidence.baselineBest.weightKg == 102.5)
        #expect(evidence.change > 0.04)
    }

    @Test func oneMoreRepCountsAsProgress() {
        // Same weight, but 6 reps instead of 5 lifts the estimate by about 2.9%.
        let history = sessions([
            (60, 100, 5), (53, 100, 5), (46, 100, 5),
            (28, 100, 5), (21, 100, 5), (14, 100, 6), (7, 100, 6),
        ])
        #expect(detector.assess(sessions: history, now: now).status == .progressing)
    }

    @Test func fewerThanFourRecentSessionsIsNotEnoughData() {
        let history = sessions([(60, 100, 5), (53, 100, 5), (21, 100, 5), (14, 100, 5), (7, 100, 5)])

        let result = detector.assess(sessions: history, now: now)

        #expect(result.status == .notEnoughData(.tooFewRecentSessions(found: 3, needed: 4)))
        #expect(result.evidence == nil)
        #expect(result.confidence == nil)
    }

    @Test func aLiftWithNoEarlierHistoryIsNotEnoughData() {
        let history = sessions([(28, 100, 5), (21, 100, 5), (14, 100, 5), (7, 100, 5)])
        #expect(detector.assess(sessions: history, now: now).status == .notEnoughData(.noEarlierSessions))
    }

    @Test func sessionsWithoutAComparableSetDoNotCount() {
        // Four recent sessions, but one is warmups only and one is a 20-rep set.
        var history = sessions([(60, 100, 5), (28, 100, 5), (21, 100, 5), (7, 60, 20)])
        history.append(
            LiftSession(
                date: now.addingTimeInterval(-14 * 86_400),
                sets: [LiftSet(kind: .warmup, weightKg: 60, reps: 10)]
            )
        )
        #expect(
            detector.assess(sessions: history, now: now).status
                == .notEnoughData(.tooFewRecentSessions(found: 2, needed: 4))
        )
    }

    @Test func anOldPeakDoesNotMaskARecentRebuild() {
        // A 140 kg best two years ago, a long break, and steady progress since coming back.
        let history = sessions([
            (730, 140, 5),
            (60, 80, 5), (53, 82.5, 5), (46, 85, 5),
            (28, 87.5, 5), (21, 90, 5), (14, 92.5, 5), (7, 95, 5),
        ])
        #expect(detector.assess(sessions: history, now: now).status == .progressing)
    }

    @Test func futureSessionsAreIgnored() {
        let history = sessions([
            (60, 100, 5), (53, 100, 5), (46, 100, 5),
            (28, 100, 5), (21, 100, 5), (14, 100, 5), (7, 100, 5),
            (-3, 120, 5),  // dated after `now`
        ])
        #expect(detector.assess(sessions: history, now: now).status == .stalled)
    }

    @Test func confidenceRisesWithSessionsAndFallsWithAThinBaseline() {
        let baseline: [(Int, Double, Int)] = [(60, 100, 5), (53, 100, 5), (46, 100, 5)]

        let four = sessions(baseline + [(28, 100, 5), (21, 100, 5), (14, 100, 5), (7, 100, 5)])
        #expect(detector.assess(sessions: four, now: now).confidence == .low)

        let eight = sessions(baseline + (1...8).map { ($0 * 4, 100, 5) })
        #expect(detector.assess(sessions: eight, now: now).confidence == .high)

        // Same eight recent sessions, but only one earlier session to compare with.
        let thin = sessions([(60, 100, 5)] + (1...8).map { ($0 * 4, 100, 5) })
        #expect(detector.assess(sessions: thin, now: now).confidence == .medium)
    }

    @Test func aChangeRightAtTheThresholdLowersConfidence() {
        // 100.4 kg for 5 is 0.4% up: just under the 0.5% that counts as progress.
        let history = sessions(
            [(60, 100, 5), (53, 100, 5), (46, 100, 5)] + (1...8).map { ($0 * 4, 100.4, 5) }
        )

        let result = detector.assess(sessions: history, now: now)

        #expect(result.status == .stalled)
        #expect(result.confidence == .medium)
    }

    @Test func settingsChangeTheCall() {
        let history = sessions([(60, 100, 5), (53, 100, 5), (21, 100, 5), (14, 100, 5), (7, 100, 5)])
        var settings = PlateauDetector.Settings()
        settings.minimumSessions = 3

        #expect(PlateauDetector(settings: settings).assess(sessions: history, now: now).status == .stalled)
    }

    @Test func demoLiftsCoverEveryOutcome() {
        func status(_ lift: DemoLift) -> PlateauAssessment { detector.assess(sessions: lift.sessions, now: now) }

        let bench = status(DemoLifts.stalledBench(now: now))
        #expect(bench.status == .stalled)
        #expect(bench.confidence == .medium)

        let squat = status(DemoLifts.progressingSquat(now: now))
        #expect(squat.status == .progressing)
        #expect(squat.confidence == .high)

        let deadlift = status(DemoLifts.thinBaselineDeadlift(now: now))
        #expect(deadlift.status == .stalled)
        #expect(deadlift.confidence == .low)

        #expect(
            status(DemoLifts.newOverheadPress(now: now)).status
                == .notEnoughData(.tooFewRecentSessions(found: 3, needed: 4))
        )
        #expect(DemoLifts.all(now: now).count == 4)
    }
}
