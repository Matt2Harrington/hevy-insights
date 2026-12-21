import Foundation

/// Estimated one-rep max, used to compare sessions done at different weights and reps.
public enum OneRepMax {
    /// Above this many reps the estimate is too loose to compare, so the set is ignored.
    public static let maxReps = 12

    public struct Estimate: Sendable, Equatable {
        /// Estimated one-rep max in kilograms.
        public let value: Double
        /// The set the estimate came from.
        public let weightKg: Double
        public let reps: Int
    }

    /// Epley: `weight * (1 + reps / 30)`. A single is taken at face value.
    /// Returns nil for sets that cannot be estimated: no weight, no reps, or more than `maxReps`.
    public static func epley(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, reps >= 1, reps <= maxReps else { return nil }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }

    /// The best estimate from a session's normal and failure sets. Warmups and drop sets are ignored.
    public static func best(in session: LiftSession) -> Estimate? {
        session.sets
            .filter { $0.kind == .normal || $0.kind == .failure }
            .compactMap { set in
                epley(weightKg: set.weightKg, reps: set.reps).map {
                    Estimate(value: $0, weightKg: set.weightKg, reps: set.reps)
                }
            }
            .max { $0.value < $1.value }
    }
}

/// One session's best estimate, for charting a lift over time.
public struct TrendPoint: Sendable, Equatable, Identifiable {
    public let date: Date
    public let estimate: OneRepMax.Estimate

    public var id: Date { date }
}

extension OneRepMax {
    /// The best estimate of each session, oldest first. Sessions with no comparable set are left out.
    public static func trend(of sessions: [LiftSession]) -> [TrendPoint] {
        sessions
            .sorted { $0.date < $1.date }
            .compactMap { session in best(in: session).map { TrendPoint(date: session.date, estimate: $0) } }
    }

    /// The highest estimate in a trend: the best so far. The earliest wins a tie, since
    /// that is when the mark was first set.
    public static func record(in trend: [TrendPoint]) -> TrendPoint? {
        trend.reduce(nil as TrendPoint?) { best, point in
            guard let best else { return point }
            return point.estimate.value > best.estimate.value ? point : best
        }
    }
}
