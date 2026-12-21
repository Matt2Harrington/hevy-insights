import DemoData
import Engine
import Foundation
import Testing

@Suite struct DailyCallTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let rule = DailyCall()

    /// `days` of history alternating around 7.5 h sleep, 60 ms HRV and 55 bpm, so each has a
    /// spread of about 0.5 h, 5 ms and 2 bpm.
    func history(days: Int = 28) -> [DailyHealth] {
        (1...days).map { daysAgo in
            let swing: Double = daysAgo.isMultiple(of: 2) ? 1 : -1
            return DailyHealth(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                sleepHours: 7.5 + 0.5 * swing, hrvSDNN: 60 + 5 * swing, restingHR: 55 + 2 * swing
            )
        }
    }

    func night(sleep: Double? = 7.5, hrv: Double? = 60, heart: Double? = 55) -> DailyHealth {
        DailyHealth(date: now, sleepHours: sleep, hrvSDNN: hrv, restingHR: heart)
    }

    let usualLoad = TrainingLoad(recentSets: 12, typicalWeeklySets: 12)

    @Test func anOrdinaryNightMeansTrainAsPlanned() {
        let result = rule.decide(lastNight: night(), history: history(), load: usualLoad)

        #expect(result.call == .asPlanned)
        #expect(result.drivers.map(\.input) == [.sleep, .hrv, .restingHeartRate, .trainingLoad])
        #expect(result.drivers.allSatisfy { $0.lean == .neutral })
        #expect(result.confidence == .high)
        #expect(result.limitations.isEmpty)
    }

    @Test func twoInputsBelowBaselineMeanBackOff() throws {
        // Sleep and HRV each about 1.5 spreads below usual.
        let result = rule.decide(lastNight: night(sleep: 6.7, hrv: 52), history: history(), load: usualLoad)

        #expect(result.call == .backOff)
        let sleep = try #require(result.drivers.first { $0.input == .sleep })
        #expect(sleep.lean == .backOff)
        #expect(abs(sleep.baseline - 7.5) < 0.001)
        #expect(sleep.deviation < -1 && sleep.deviation > -2)
    }

    @Test func oneInputSlightlyDownIsNotEnoughToBackOff() {
        let result = rule.decide(lastNight: night(sleep: 6.7), history: history(), load: usualLoad)
        #expect(result.call == .asPlanned)
    }

    @Test func oneInputFarBelowBaselineIsEnoughToBackOff() {
        // 5 hours is about 5 spreads below a 7.5 hour usual.
        let result = rule.decide(lastNight: night(sleep: 5), history: history(), load: usualLoad)
        #expect(result.call == .backOff)
    }

    @Test func aHigherRestingHeartRateLeansTowardsBackingOff() throws {
        let result = rule.decide(lastNight: night(heart: 60), history: history(), load: usualLoad)

        let heart = try #require(result.drivers.first { $0.input == .restingHeartRate })
        #expect(heart.lean == .backOff)
        #expect(heart.deviation < 0)
    }

    @Test func twoInputsAboveBaselineMeanPush() {
        let result = rule.decide(lastNight: night(sleep: 8.4, hrv: 68), history: history(), load: usualLoad)
        #expect(result.call == .push)
        #expect(result.confidence == .high)
    }

    @Test func mixedSignalsStayAsPlannedWithLowerConfidence() {
        // Slept well and HRV is up, but the week has been heavy.
        let heavy = TrainingLoad(recentSets: 18, typicalWeeklySets: 12)
        let result = rule.decide(lastNight: night(sleep: 8.4, hrv: 68), history: history(), load: heavy)

        #expect(result.call == .asPlanned)
        #expect(result.confidence == .medium)
    }

    @Test func aHeavyWeekAndOnePoorInputMeanBackOff() {
        let heavy = TrainingLoad(recentSets: 16, typicalWeeklySets: 12)
        let result = rule.decide(lastNight: night(hrv: 52), history: history(), load: heavy)
        #expect(result.call == .backOff)
    }

    @Test func aShortHealthHistoryFallsBackToLoadAndSaysSo() {
        let result = rule.decide(lastNight: night(sleep: 4), history: history(days: 10), load: usualLoad)

        #expect(result.call == .asPlanned)
        #expect(result.drivers.map(\.input) == [.trainingLoad])
        #expect(result.limitations == [.healthHistoryTooShort(days: 10, needed: 14)])
        #expect(result.confidence == .low)
    }

    @Test func loadAloneCanArgueForLessButNeverForMore() {
        let light = TrainingLoad(recentSets: 4, typicalWeeklySets: 12)
        let heavy = TrainingLoad(recentSets: 18, typicalWeeklySets: 12)

        #expect(rule.decide(lastNight: nil, history: [], load: light).call == .asPlanned)
        let result = rule.decide(lastNight: nil, history: [], load: heavy)
        #expect(result.call == .backOff)
        #expect(result.limitations == [.noHealthForToday])
        #expect(result.confidence == .low)
    }

    @Test func nothingToGoOnMeansNoCall() {
        let result = rule.decide(lastNight: nil, history: [], load: nil)

        #expect(result.call == nil)
        #expect(result.confidence == nil)
        #expect(result.limitations == [.noHealthForToday, .noTrainingLoad])
    }

    @Test func aMissingMeasurementIsLeftOut() {
        let result = rule.decide(lastNight: night(hrv: nil), history: history(), load: usualLoad)

        #expect(result.drivers.map(\.input) == [.sleep, .restingHeartRate, .trainingLoad])
        #expect(result.confidence == .medium)
    }

    @Test func onlyTheBaselineWindowIsUsed() throws {
        // Old nights of 4 hours sit outside the 28-day window and must not move the baseline.
        let old = (40...60).map {
            DailyHealth(date: now.addingTimeInterval(-Double($0) * 86_400), sleepHours: 4, hrvSDNN: 60, restingHR: 55)
        }
        let result = rule.decide(lastNight: night(), history: history() + old, load: usualLoad)

        let sleep = try #require(result.drivers.first { $0.input == .sleep })
        #expect(abs(sleep.baseline - 7.5) < 0.001)
    }

    @Test func theDemoDayIsABackOffWithFullEvidence() {
        let demo = DemoDay.health(now: now)
        let result = rule.decide(lastNight: demo.lastNight, history: demo.history, load: DemoDay.load(now: now))

        #expect(result.call == .backOff)
        // Short sleep and a low HRV, an ordinary resting heart rate, and more sets than a usual week.
        #expect(result.drivers.map(\.lean) == [.backOff, .backOff, .neutral, .backOff])
        #expect(result.confidence == .high)
        #expect(result.limitations.isEmpty)
    }
}
