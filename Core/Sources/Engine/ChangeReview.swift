import Foundation

/// How a lift has done since a routine change was first tried.
///
/// This compares before and after. Plenty else changes in the same weeks, so it can say the lift
/// went up since the change, never that the change is why.
public struct ChangeReview: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        /// No workout has been done with it yet.
        case notStarted
        /// Being tried, with too little to go by yet.
        case tooEarly(sessions: Int, sessionsNeeded: Int, daysLeft: Int)
        /// Nothing in the weeks before it to compare with.
        case nothingToCompare
        case improved, unchanged, lower
    }

    public let status: Status
    /// The first workout with it.
    public let start: Date?
    /// The best of the weeks before `start`, and the best since. Nil while there is no result.
    public let before: OneRepMax.Estimate?
    public let after: OneRepMax.Estimate?
    /// Low with few sessions on either side.
    public let confidence: Confidence?

    /// 0.03 is 3% up. Nil while there is no result.
    public var change: Double? {
        guard let before, let after else { return nil }
        return after.value / before.value - 1
    }
}

public struct ChangeReviewer: Sendable {
    public struct Settings: Sendable, Equatable {
        /// Weeks a change is given before anything is said about it, in days.
        public var minimumDays = 21
        /// Sessions of the lift needed in that time.
        public var minimumSessions = 3
        /// The result is settled after this long, in days. What happens later has other reasons.
        public var reviewDays = 56
        /// How far back before the change the lift is compared with, in days.
        public var beforeDays = 35
        /// The smallest relative difference that counts. Matches the plateau detector's.
        public var minimumChange = 0.005

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// - Parameters:
    ///   - sessions: Every session of the lift.
    ///   - workouts: When the changed routine was done.
    public func review(sessions: [LiftSession], workouts: [Date], now: Date) -> ChangeReview {
        guard let start = workouts.filter({ $0 <= now }).min() else {
            return ChangeReview(status: .notStarted, start: nil, before: nil, after: nil, confidence: nil)
        }
        let end = min(now, start.addingTimeInterval(Double(settings.reviewDays) * 86_400))
        let trend = OneRepMax.trend(of: sessions)
        let since = trend.filter { $0.date >= start && $0.date <= end }
        let earlier = trend.filter {
            $0.date < start && $0.date >= start.addingTimeInterval(-Double(settings.beforeDays) * 86_400)
        }

        func unfinished(_ status: ChangeReview.Status) -> ChangeReview {
            ChangeReview(status: status, start: start, before: nil, after: nil, confidence: nil)
        }
        let daysIn = Int(now.timeIntervalSince(start) / 86_400)
        guard daysIn >= settings.minimumDays, since.count >= settings.minimumSessions else {
            return unfinished(
                .tooEarly(
                    sessions: since.count, sessionsNeeded: settings.minimumSessions, daysLeft: max(settings.minimumDays - daysIn, 0)
                )
            )
        }
        guard let before = OneRepMax.record(in: earlier)?.estimate, let after = OneRepMax.record(in: since)?.estimate else {
            return unfinished(.nothingToCompare)
        }
        let change = after.value / before.value - 1
        return ChangeReview(
            status: change >= settings.minimumChange ? .improved : change <= -settings.minimumChange ? .lower : .unchanged,
            start: start, before: before, after: after,
            confidence: min(earlier.count, since.count) >= 4 ? .medium : .low
        )
    }
}
