import Foundation

/// How one day's training went, across every lift done that day.
///
/// Different lifts cannot be compared in kilograms, so each is measured against its own last few
/// sessions and the lifts are then averaged. That also takes out steady progress: a lift that
/// climbs for months does not make every later day look like a good one.
public struct TrainingDay: Sendable, Equatable {
    /// Midnight at the start of the day.
    public let date: Date
    /// Working sets across all lifts.
    public let sets: Int
    /// Best estimated one-rep max against each lift's recent average. 0.02 is 2% above it.
    /// Nil when no lift done that day has enough recent sessions to compare with.
    public let strength: Double?
    /// Weight times reps, compared the same way.
    public let volume: Double?

    public init(date: Date, sets: Int, strength: Double? = nil, volume: Double? = nil) {
        self.date = date
        self.sets = sets
        self.strength = strength
        self.volume = volume
    }

    /// Earlier sessions of a lift that make up its recent average. All of them are needed.
    static let comparedSessions = 3
    /// Sessions longer ago than this do not count as recent.
    static let recentDays = 42

    /// Every day with at least one working set, oldest first.
    ///
    /// - Parameter lifts: The sessions of each lift, one array per lift.
    public static func all(from lifts: [[LiftSession]], calendar: Calendar = .current) -> [TrainingDay] {
        var sets: [Date: Int] = [:]
        var strength: [Date: [Double]] = [:]
        var volume: [Date: [Double]] = [:]

        for sessions in lifts {
            let volumes = TrainingVolume.perSession(of: sessions)
            for session in volumes {
                sets[calendar.startOfDay(for: session.date), default: 0] += session.sets
            }
            let estimates = OneRepMax.trend(of: sessions).map { (date: $0.date, value: $0.estimate.value) }
            for change in changes(in: estimates) {
                strength[calendar.startOfDay(for: change.date), default: []].append(change.value)
            }
            let tonnages = volumes.map { (date: $0.date, value: $0.tonnageKg) }
            for change in changes(in: tonnages) {
                volume[calendar.startOfDay(for: change.date), default: []].append(change.value)
            }
        }

        return sets.keys.sorted().map { day in
            TrainingDay(
                date: day, sets: sets[day] ?? 0,
                strength: strength[day].flatMap { Baseline(of: $0)?.mean },
                volume: volume[day].flatMap { Baseline(of: $0)?.mean }
            )
        }
    }

    /// Each value against the average of the ones just before it. Values must be oldest first.
    private static func changes(in values: [(date: Date, value: Double)]) -> [(date: Date, value: Double)] {
        values.indices.dropFirst(comparedSessions).compactMap { index in
            let current = values[index]
            let earlier = values[(index - comparedSessions)..<index]
            guard
                current.date.timeIntervalSince(earlier[earlier.startIndex].date) <= Double(recentDays) * 86_400,
                let usual = Baseline(of: earlier.map(\.value)), usual.mean > 0
            else { return nil }
            return (date: current.date, value: current.value / usual.mean - 1)
        }
    }
}
