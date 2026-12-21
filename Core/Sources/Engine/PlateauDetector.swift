import Foundation

/// Decides whether a lift has stopped improving.
///
/// The recent window (default: the last 5 weeks) is compared with the baseline period just
/// before it (default: the 12 weeks before that). A lift is stalled when the best estimated
/// one-rep max in the window does not beat the baseline's best by at least `minimumGain`.
///
/// The baseline is a recent period, not all-time history, so that someone rebuilding after a
/// long break is not called stalled while they are in fact improving.
///
/// All thresholds are starting defaults to tune against real data. They are not established values.
public struct PlateauDetector: Sendable {
    public struct Settings: Sendable, Equatable {
        /// Length of the recent window, in days.
        public var windowDays = 35
        /// Length of the comparison period before the window, in days.
        public var baselineDays = 84
        /// Sessions needed in the window before any call is made.
        public var minimumSessions = 4
        /// The smallest relative gain that counts as progress. 0.005 is half a percent.
        public var minimumGain = 0.005

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    public func assess(sessions: [LiftSession], now: Date) -> PlateauAssessment {
        let day: TimeInterval = 86_400
        let windowStart = now.addingTimeInterval(-Double(settings.windowDays) * day)
        let baselineStart = windowStart.addingTimeInterval(-Double(settings.baselineDays) * day)

        // Only sessions with at least one comparable set count.
        let points = sessions
            .filter { $0.date <= now }
            .compactMap { session in OneRepMax.best(in: session).map { Point(date: session.date, estimate: $0) } }
        let window = points.filter { $0.date > windowStart }
        let baseline = points.filter { $0.date > baselineStart && $0.date <= windowStart }

        guard window.count >= settings.minimumSessions else {
            return PlateauAssessment(
                status: .notEnoughData(
                    .tooFewRecentSessions(found: window.count, needed: settings.minimumSessions)
                ),
                evidence: nil, confidence: nil
            )
        }
        guard
            let baselineBest = baseline.max(by: { $0.estimate.value < $1.estimate.value }),
            let windowBest = window.max(by: { $0.estimate.value < $1.estimate.value })
        else {
            return PlateauAssessment(status: .notEnoughData(.noEarlierSessions), evidence: nil, confidence: nil)
        }

        let change = windowBest.estimate.value / baselineBest.estimate.value - 1
        let evidence = PlateauAssessment.Evidence(
            windowStart: windowStart,
            sessionsInWindow: window.count,
            sessionsInBaseline: baseline.count,
            baselineBest: baselineBest.estimate,
            baselineBestDate: baselineBest.date,
            windowBest: windowBest.estimate,
            windowBestDate: windowBest.date,
            change: change
        )
        return PlateauAssessment(
            status: change >= settings.minimumGain ? .progressing : .stalled,
            evidence: evidence,
            confidence: confidence(for: evidence)
        )
    }

    /// More sessions give more confidence. A thin baseline, or a change that sits right at the
    /// threshold, each take one level off. "Right at" means within half the threshold, so a
    /// dead-flat lift (0% against a 0.5% threshold) is a clear stall, not a borderline one.
    private func confidence(for evidence: PlateauAssessment.Evidence) -> Confidence {
        var confidence: Confidence =
            switch evidence.sessionsInWindow {
            case 8...: .high
            case 5...: .medium
            default: .low
            }
        if evidence.sessionsInBaseline < 3 { confidence = confidence.lowered }
        if abs(evidence.change - settings.minimumGain) < settings.minimumGain / 2 {
            confidence = confidence.lowered
        }
        return confidence
    }

    private struct Point {
        let date: Date
        let estimate: OneRepMax.Estimate
    }
}

public struct PlateauAssessment: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case progressing
        /// No meaningful improvement in the window. A pattern in the data, not a cause.
        case stalled
        case notEnoughData(MissingData)
    }

    public enum MissingData: Sendable, Equatable {
        /// Too few sessions with a comparable set in the recent window.
        case tooFewRecentSessions(found: Int, needed: Int)
        /// Nothing in the period before the window to compare against.
        case noEarlierSessions
    }

    /// The numbers behind the call, for display next to it.
    public struct Evidence: Sendable, Equatable {
        public let windowStart: Date
        public let sessionsInWindow: Int
        public let sessionsInBaseline: Int
        public let baselineBest: OneRepMax.Estimate
        public let baselineBestDate: Date
        public let windowBest: OneRepMax.Estimate
        public let windowBestDate: Date
        /// Relative change of the window's best over the baseline's best. -0.02 is 2% down.
        public let change: Double
    }

    public let status: Status
    /// Nil when there was not enough data to make a call.
    public let evidence: Evidence?
    public let confidence: Confidence?
}
