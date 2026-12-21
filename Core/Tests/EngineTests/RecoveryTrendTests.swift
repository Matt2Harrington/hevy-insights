import DemoData
import Engine
import Foundation
import Testing

@Suite struct BaselineTests {
    @Test func meanAndSampleSpread() throws {
        let baseline = try #require(Baseline(of: [2, 4, 4, 4, 5, 5, 7, 9]))

        #expect(baseline.mean == 5)
        // Sum of squared differences is 32; over 7 that is 4.571, whose root is 2.138.
        #expect(abs(baseline.spread - 2.138) < 0.001)
        #expect(baseline.count == 8)
        #expect(abs(baseline.deviation(of: 9) - 1.871) < 0.001)
    }

    @Test func noValuesMeansNoBaseline() {
        #expect(Baseline(of: []) == nil)
    }

    @Test func identicalValuesHaveNoSpreadAndNoDeviation() throws {
        let baseline = try #require(Baseline(of: [60, 60, 60]))

        #expect(baseline.spread == 0)
        #expect(baseline.deviation(of: 40) == 0)
    }

    @Test func aSingleValueHasNoSpread() throws {
        #expect(try #require(Baseline(of: [7.5])).spread == 0)
    }
}

@Suite struct RecoveryTrendTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let rule = DailyCall()

    func day(_ daysAgo: Int, sleep: Double? = nil, hrv: Double? = nil, heart: Double? = nil) -> DailyHealth {
        DailyHealth(
            date: now.addingTimeInterval(-Double(daysAgo) * 86_400), sleepHours: sleep, hrvSDNN: hrv, restingHR: heart
        )
    }

    @Test func trendsUseTheSameBaselineAsTheCall() throws {
        let demo = DemoDay.health(now: now)
        let result = rule.decide(lastNight: demo.lastNight, history: demo.history, load: nil)

        let trends = rule.recoveryTrends(lastNight: demo.lastNight, history: demo.history)

        #expect(trends.map(\.input) == [.sleep, .hrv, .restingHeartRate])
        for trend in trends {
            let driver = try #require(result.drivers.first { $0.input == trend.input })
            #expect(trend.baseline?.mean == driver.baseline)
            #expect(trend.lastNight?.value == driver.value)
        }
    }

    @Test func historyIsOldestFirstAndStaysInsideTheWindow() throws {
        // 35 days of history; the window is the 28 days before last night.
        let demo = DemoDay.health(now: now)

        let sleep = try #require(rule.recoveryTrends(lastNight: demo.lastNight, history: demo.history).first)

        #expect(sleep.history.count == 28)
        #expect(sleep.history.first?.date == now.addingTimeInterval(-28 * 86_400))
        #expect(sleep.history.last?.date == now.addingTimeInterval(-86_400))
        #expect(sleep.points.count == 29)
        #expect(sleep.points.last == sleep.lastNight)
    }

    @Test func daysWithoutAValueAreLeftOutAndAMissingMeasurementHasNoTrend() throws {
        let history = [day(3, sleep: 7), day(2, hrv: 60), day(1, sleep: 8)]

        let trends = rule.recoveryTrends(lastNight: day(0, sleep: 6), history: history)

        // Nothing ever recorded a resting heart rate, so it has no trend at all.
        #expect(trends.map(\.input) == [.sleep, .hrv])
        #expect(trends[0].history.map(\.value) == [7, 8])
        #expect(trends[1].history.map(\.value) == [60])
        #expect(trends[1].lastNight == nil)
    }

    @Test func tooFewDaysMeansNoBaselineButTheDaysStillShow() throws {
        let history = (1...13).map { day($0, sleep: 7.5) }

        let sleep = try #require(rule.recoveryTrends(lastNight: day(0, sleep: 6), history: history).first)

        #expect(sleep.history.count == 13)
        #expect(sleep.baseline == nil)
    }

    @Test func withNoReadingForLastNightTheWindowEndsAtTheLatestDay() throws {
        let history = (1...40).map { day($0, sleep: 7.5) }

        let sleep = try #require(rule.recoveryTrends(lastNight: nil, history: history).first)

        #expect(sleep.lastNight == nil)
        #expect(sleep.history.count == 28)
        #expect(sleep.history.last?.date == now.addingTimeInterval(-86_400))
    }

    @Test func noHealthAtAllMeansNoTrends() {
        #expect(rule.recoveryTrends(lastNight: nil, history: []).isEmpty)
    }
}
