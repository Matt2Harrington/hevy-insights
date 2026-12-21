import Foundation

/// One recovery measurement over the baseline window, for charting next to the daily call.
public struct RecoveryTrend: Sendable, Equatable, Identifiable {
    public struct Point: Sendable, Equatable, Identifiable {
        public let date: Date
        public let value: Double

        public var id: Date { date }
    }

    public let input: DailyCallResult.Input
    /// Days in the baseline window that have a value, oldest first.
    public let history: [Point]
    /// Last night's value, if there was one.
    public let lastNight: Point?
    /// The usual that the daily call compares against. Nil when the window has too few
    /// days for the call to use this measurement.
    public let baseline: Baseline?

    public var id: DailyCallResult.Input { input }

    /// The window followed by last night.
    public var points: [Point] { history + (lastNight.map { [$0] } ?? []) }
}

extension DailyCall {
    /// A trend for each recovery measurement that has any values, in the order sleep,
    /// heart rate variability, resting heart rate. Uses the same window and the same
    /// baseline as `decide`, so a chart and the call never disagree.
    public func recoveryTrends(lastNight: DailyHealth?, history: [DailyHealth]) -> [RecoveryTrend] {
        let window: [DailyHealth]
        if let lastNight {
            window = baselineWindow(before: lastNight.date, in: history)
        } else if let latest = history.map(\.date).max() {
            // No reading for last night: show the window that ends with the latest day on record.
            window = baselineWindow(before: latest.addingTimeInterval(1), in: history)
        } else {
            return []
        }

        return DailyCall.recoveryMeasurements.compactMap { measurement in
            let points = window
                .sorted { $0.date < $1.date }
                .compactMap { day in
                    day[keyPath: measurement.value].map { RecoveryTrend.Point(date: day.date, value: $0) }
                }
            let latest = lastNight.flatMap { night in
                night[keyPath: measurement.value].map { RecoveryTrend.Point(date: night.date, value: $0) }
            }
            guard !points.isEmpty || latest != nil else { return nil }
            return RecoveryTrend(
                input: measurement.input,
                history: points,
                lastNight: latest,
                baseline: points.count >= settings.minimumBaselineDays ? Baseline(of: points.map(\.value)) : nil
            )
        }
    }
}
