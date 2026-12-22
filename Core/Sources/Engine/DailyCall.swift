import Foundation

/// One day's recovery measurements. Any of them may be missing.
public struct DailyHealth: Sendable, Equatable {
    public var date: Date
    public var sleepHours: Double?
    /// Heart rate variability (SDNN), in milliseconds.
    public var hrvSDNN: Double?
    /// Resting heart rate, in beats per minute.
    public var restingHR: Double?

    public init(date: Date, sleepHours: Double? = nil, hrvSDNN: Double? = nil, restingHR: Double? = nil) {
        self.date = date
        self.sleepHours = sleepHours
        self.hrvSDNN = hrvSDNN
        self.restingHR = restingHR
    }
}

/// Recent work for the muscle groups in today's planned session.
public struct TrainingLoad: Sendable, Equatable {
    /// Working sets in the last 7 days.
    public var recentSets: Int
    /// Usual working sets per week, averaged over the weeks before.
    public var typicalWeeklySets: Double

    public init(recentSets: Int, typicalWeeklySets: Double) {
        self.recentSets = recentSets
        self.typicalWeeklySets = typicalWeeklySets
    }
}

/// The daily call: push, train as planned, or back off.
///
/// Last night's sleep, HRV and resting heart rate are each compared with the person's own
/// rolling baseline, and recent training load with their usual week. Each input leans one way
/// or stays neutral; the call follows the leans.
///
/// This is training guidance from patterns in the data. It is not a health assessment.
/// All thresholds are starting defaults to tune against real data.
public struct DailyCall: Sendable {
    public struct Settings: Sendable, Equatable {
        /// Days of history that form the baseline.
        public var baselineDays = 28
        /// Days with a value needed before a measurement is used at all.
        public var minimumBaselineDays = 14
        /// Standard deviations from baseline at which an input starts to lean.
        public var notableDeviation = 1.0
        /// A single recovery input this far below baseline is enough to back off.
        public var strongDeviation = 2.0
        /// Recent sets at or above this multiple of a usual week lean towards backing off.
        public var highLoadRatio = 1.3
        /// Recent sets at or below this multiple of a usual week lean towards pushing.
        public var lowLoadRatio = 0.7

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// - Parameters:
    ///   - lastNight: Measurements for the night before today's session, if any.
    ///   - history: Earlier days. Only the baseline window before `lastNight` is used.
    ///   - load: Recent training load for today's muscle groups, if known.
    public func decide(lastNight: DailyHealth?, history: [DailyHealth], load: TrainingLoad?) -> DailyCallResult {
        var drivers: [DailyCallResult.Driver] = []
        var limitations: [DailyCallResult.Limitation] = []

        if let lastNight {
            let baseline = baselineWindow(before: lastNight.date, in: history)
            var longestHistory = 0

            for measurement in DailyCall.recoveryMeasurements {
                let values = baseline.compactMap { $0[keyPath: measurement.value] }
                longestHistory = max(longestHistory, values.count)
                guard let value = lastNight[keyPath: measurement.value],
                    values.count >= settings.minimumBaselineDays,
                    let usual = Baseline(of: values)
                else { continue }
                let deviation = measurement.sign * usual.deviation(of: value)
                drivers.append(
                    .init(
                        input: measurement.input, value: value, baseline: usual.mean, deviation: deviation,
                        lean: lean(forDeviation: deviation)
                    )
                )
            }
            if drivers.isEmpty {
                limitations.append(
                    .healthHistoryTooShort(days: longestHistory, needed: settings.minimumBaselineDays)
                )
            }
        } else {
            limitations.append(.noHealthForToday)
        }
        let hasHealth = !drivers.isEmpty

        if let load, load.typicalWeeklySets > 0 {
            let ratio = Double(load.recentSets) / load.typicalWeeklySets
            let lean: DailyCallResult.Lean =
                ratio >= settings.highLoadRatio ? .backOff : ratio <= settings.lowLoadRatio ? .push : .neutral
            drivers.append(
                .init(
                    input: .trainingLoad, value: Double(load.recentSets), baseline: load.typicalWeeklySets,
                    deviation: ratio - 1, lean: lean
                )
            )
        } else {
            limitations.append(.noTrainingLoad)
        }

        guard !drivers.isEmpty else {
            return DailyCallResult(call: nil, drivers: [], confidence: nil, limitations: limitations)
        }

        let towardsBackOff = drivers.filter { $0.lean == .backOff }.count
        let towardsPush = drivers.filter { $0.lean == .push }.count
        let stronglyDown = drivers.contains {
            $0.input != .trainingLoad && $0.deviation <= -settings.strongDeviation
        }

        let call: DailyCallResult.Call
        if !hasHealth {
            // Load alone can argue for less, never for more.
            call = towardsBackOff > 0 ? .backOff : .asPlanned
        } else if stronglyDown || towardsBackOff >= 2 {
            call = .backOff
        } else if towardsPush >= 2 && towardsBackOff == 0 {
            call = .push
        } else {
            call = .asPlanned
        }

        var confidence: Confidence =
            switch drivers.count {
            case 4...: .high
            case 3: .medium
            default: .low
            }
        // Inputs pulling in opposite directions make any call less certain.
        if towardsPush > 0 && towardsBackOff > 0 { confidence = confidence.lowered }
        if !hasHealth { confidence = .low }

        return DailyCallResult(call: call, drivers: drivers, confidence: confidence, limitations: limitations)
    }

    /// Higher sleep and HRV are better; a higher resting heart rate is worse.
    static let recoveryMeasurements: [(input: DailyCallResult.Input, value: KeyPath<DailyHealth, Double?> & Sendable, sign: Double)] = [
        (.sleep, \.sleepHours, 1), (.hrv, \.hrvSDNN, 1), (.restingHeartRate, \.restingHR, -1),
    ]

    /// The days that form the baseline for a night on `date`: the `baselineDays` before it.
    func baselineWindow(before date: Date, in history: [DailyHealth]) -> [DailyHealth] {
        let start = date.addingTimeInterval(-Double(settings.baselineDays) * 86_400)
        return history.filter { $0.date >= start && $0.date < date }.sorted { $0.date < $1.date }
    }

    private func lean(forDeviation deviation: Double) -> DailyCallResult.Lean {
        if deviation >= settings.notableDeviation { return .push }
        if deviation <= -settings.notableDeviation { return .backOff }
        return .neutral
    }
}

public struct DailyCallResult: Sendable, Equatable {
    public enum Call: Sendable, Equatable { case push, asPlanned, backOff }

    /// Which way one input points.
    public enum Lean: Sendable, Equatable { case push, neutral, backOff }

    public enum Input: Sendable, Equatable { case sleep, hrv, restingHeartRate, trainingLoad }

    /// One input to the call, with the numbers to show next to it.
    public struct Driver: Sendable, Equatable, Identifiable {
        public let input: Input
        /// Last night's value, or working sets in the last 7 days.
        public let value: Double
        /// The person's own baseline: a rolling mean, or their usual weekly sets.
        public let baseline: Double
        /// For recovery inputs: standard deviations from baseline, signed so that positive
        /// means better recovery. For training load: the relative difference from a usual week.
        public let deviation: Double
        public let lean: Lean

        public var id: Input { input }
    }

    /// Something the call could not take into account. Shown with the call, never hidden.
    public enum Limitation: Sendable, Hashable {
        case healthHistoryTooShort(days: Int, needed: Int)
        case noHealthForToday
        case noTrainingLoad
    }

    /// Nil when there was nothing to base a call on.
    public let call: Call?
    public let drivers: [Driver]
    public let confidence: Confidence?
    public let limitations: [Limitation]
}
