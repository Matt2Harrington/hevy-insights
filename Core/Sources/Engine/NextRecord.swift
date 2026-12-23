import Foundation

/// What it would take to beat a lift's best estimated one-rep max, and roughly when that may
/// happen at the pace of the last few weeks.
public struct NextRecord: Sendable, Equatable {
    /// A set that would beat the record.
    public struct Target: Sendable, Equatable {
        public let weightKg: Double
        public let reps: Int
        /// The estimated one-rep max it would give.
        public let estimateKg: Double
    }

    public enum Forecast: Sendable, Equatable {
        /// Whole weeks from now, earliest to latest. An estimate from a pace, never a promise.
        case weeks(ClosedRange<Int>, confidence: Confidence)
        /// The lift is not improving, so there is no pace to go by.
        case stalled
        /// Further off than the stretch of training the pace was measured over.
        case tooFar
        /// Sessions go up and down too much for a pace to stand out.
        case unclear
        case notEnoughData(sessions: Int, needed: Int)
    }

    /// The session that holds the record.
    public let record: TrendPoint
    /// Sets that beat it, nearest first. Never empty.
    public let targets: [Target]
    /// The best of the last few weeks, which may be well below the record.
    public let recentBest: OneRepMax.Estimate?
    /// True when the recent best is close enough to the record to try for it.
    public let isWithinReach: Bool
    public let forecast: Forecast
}

/// Works out the next record of a lift.
///
/// The pace is a straight line through the recent sessions. Strength does not climb in a straight
/// line for long, so nothing is forecast past the length of the stretch it was drawn from.
/// All thresholds are starting defaults to tune against real data.
public struct RecordPlanner: Sendable {
    public struct Settings: Sendable, Equatable {
        /// The stretch the pace is measured over, and the furthest ahead a forecast goes. In days.
        public var paceDays = 84
        /// Sessions needed in that stretch.
        public var minimumSessions = 6
        /// They must cover at least this many days.
        public var minimumSpanDays = 28
        /// The pace must be this many times its own standard error to stand out from the noise.
        public var clearPace = 2.0
        /// How far back the recent best is looked for, in days.
        public var recentDays = 35
        /// The recent best may be this far below the record and still be within reach.
        public var reach = 0.03

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// Nil when the lift has no set that can be estimated, or nothing sensible would beat it.
    ///
    /// - Parameters:
    ///   - status: The plateau detector's call on the same sessions.
    ///   - weightStepKg: The smallest weight that is usually added.
    public func next(
        sessions: [LiftSession], status: PlateauAssessment.Status, weightStepKg: Double, now: Date
    ) -> NextRecord? {
        let trend = OneRepMax.trend(of: sessions).filter { $0.date <= now }
        guard let record = OneRepMax.record(in: trend) else { return nil }
        let targets = Self.targets(beating: record.estimate, weightStepKg: weightStepKg)
        guard let nearest = targets.first else { return nil }

        let recentStart = now.addingTimeInterval(-Double(settings.recentDays) * 86_400)
        let recentBest = OneRepMax.record(in: trend.filter { $0.date > recentStart })?.estimate
        return NextRecord(
            record: record, targets: targets, recentBest: recentBest,
            isWithinReach: recentBest.map { $0.value >= record.estimate.value * (1 - settings.reach) } ?? false,
            forecast: forecast(of: nearest.estimateKg, trend: trend, status: status, now: now)
        )
    }

    /// One more rep at the record's weight, and the fewest reps that beat it one step heavier.
    static func targets(beating record: OneRepMax.Estimate, weightStepKg: Double) -> [NextRecord.Target] {
        func target(_ weightKg: Double, reps: some Sequence<Int>) -> NextRecord.Target? {
            for count in reps {
                if let estimate = OneRepMax.epley(weightKg: weightKg, reps: count), estimate > record.value + 0.000_1 {
                    return NextRecord.Target(weightKg: weightKg, reps: count, estimateKg: estimate)
                }
            }
            return nil
        }
        let oneMoreRep = target(record.weightKg, reps: CollectionOfOne(record.reps + 1))
        let heavier = weightStepKg > 0 ? target(record.weightKg + weightStepKg, reps: 1...OneRepMax.maxReps) : nil
        return [oneMoreRep, heavier].compactMap(\.self).sorted { $0.estimateKg < $1.estimateKg }
    }

    private func forecast(
        of target: Double, trend: [TrendPoint], status: PlateauAssessment.Status, now: Date
    ) -> NextRecord.Forecast {
        if status == .stalled { return .stalled }
        let start = now.addingTimeInterval(-Double(settings.paceDays) * 86_400)
        let points = trend.filter { $0.date > start }.map {
            (day: $0.date.timeIntervalSince(now) / 86_400, value: $0.estimate.value)
        }
        guard
            status == .progressing, points.count >= settings.minimumSessions,
            let first = points.first, let last = points.last, last.day - first.day >= Double(settings.minimumSpanDays),
            let pace = Pace(points)
        else { return .notEnoughData(sessions: points.count, needed: settings.minimumSessions) }

        guard pace.perDay > 0, pace.perDay >= pace.error * settings.clearPace else { return .unclear }
        // Measured from the line's height today, not the last session's: one good or bad day should
        // not move it. Records fall on good days, so the soonest is when a good day gets there and
        // the latest is when an ordinary one does.
        let missing = max(target - pace.today, 0)
        let soonest = max(1, Int((max(missing - pace.swing, 0) / (pace.perDay + pace.error) / 7).rounded(.up)))
        let latest = max(soonest, Int((missing / (pace.perDay - pace.error) / 7).rounded(.up)))
        guard latest * 7 <= settings.paceDays else { return .tooFar }
        let isClear = points.count >= 10 && pace.perDay >= pace.error * settings.clearPace * 2
        // Never high: the next few weeks need not go like the last ones.
        return .weeks(soonest...latest, confidence: isClear ? .medium : .low)
    }

    /// A least-squares line through (day, value), with days counted from now.
    private struct Pace {
        let perDay: Double
        /// Standard error of `perDay`.
        let error: Double
        /// The line's value on day zero.
        let today: Double
        /// How far a session usually lands from the line.
        let swing: Double

        /// Nil when the points do not cover any time.
        init?(_ points: [(day: Double, value: Double)]) {
            let count = Double(points.count)
            guard count > 2 else { return nil }
            let meanDay = points.reduce(0) { $0 + $1.day } / count
            let meanValue = points.reduce(0) { $0 + $1.value } / count
            let spread = points.reduce(0) { $0 + ($1.day - meanDay) * ($1.day - meanDay) }
            guard spread > 0 else { return nil }
            let slope = points.reduce(0) { $0 + ($1.day - meanDay) * ($1.value - meanValue) } / spread
            let start = meanValue - slope * meanDay
            let misses = points.reduce(0) { sum, point in
                let miss = point.value - (start + slope * point.day)
                return sum + miss * miss
            }
            perDay = slope
            swing = (misses / (count - 2)).squareRoot()
            error = swing / spread.squareRoot()
            today = start
        }
    }
}
