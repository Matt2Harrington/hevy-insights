import Foundation

/// The work done in one session of a lift. Warmups are left out.
public struct SessionVolume: Sendable, Equatable, Identifiable {
    public let date: Date
    /// Working sets.
    public let sets: Int
    /// Reps across the working sets.
    public let reps: Int
    /// Weight times reps, summed over the working sets, in kilograms.
    public let tonnageKg: Double
    /// The heaviest working set's weight.
    public let heaviestKg: Double
    /// The most weight times reps in one working set.
    public let bestSetKg: Double

    public var id: Date { date }
}

/// The work done in one 7-day stretch.
public struct WeekVolume: Sendable, Equatable, Identifiable {
    /// The week covers the 7 days up to and including `end`, and nothing at or before `start`.
    public let start: Date
    public let end: Date
    /// Sessions that had at least one working set.
    public let sessions: Int
    public let sets: Int
    public let tonnageKg: Double

    public var id: Date { end }
}

/// A usual week, averaged over the weeks before the latest one.
public struct UsualWeek: Sendable, Equatable {
    public let sets: Double
    public let tonnageKg: Double
    /// How many weeks the average covers.
    public let weeks: Int
}

public enum TrainingVolume {
    /// Earlier weeks needed before anything is called usual.
    public static let minimumWeeksForUsual = 2

    /// A set counts as work when it is not a warmup and has at least one rep.
    static func isWorking(_ set: LiftSet) -> Bool {
        set.kind != .warmup && set.reps > 0
    }

    public static func volume(of session: LiftSession) -> SessionVolume {
        let working = session.sets.filter(isWorking)
        return SessionVolume(
            date: session.date,
            sets: working.count,
            reps: working.reduce(0) { $0 + $1.reps },
            tonnageKg: working.reduce(0) { $0 + max($1.weightKg, 0) * Double($1.reps) },
            heaviestKg: working.map { max($0.weightKg, 0) }.max() ?? 0,
            bestSetKg: working.map { max($0.weightKg, 0) * Double($0.reps) }.max() ?? 0
        )
    }

    /// Volume per session, oldest first. Sessions with no working sets are left out.
    public static func perSession(of sessions: [LiftSession]) -> [SessionVolume] {
        sessions
            .sorted { $0.date < $1.date }
            .map(volume(of:))
            .filter { $0.sets > 0 }
    }

    /// Volume per week for the `weeks` 7-day stretches ending at `now`, oldest first.
    /// Weeks are counted back from `now`, not from Monday, so the last one is always
    /// "the last 7 days". Weeks with no training are included with zeros.
    public static func weekly(of sessions: [LiftSession], now: Date, weeks: Int) -> [WeekVolume] {
        guard weeks > 0 else { return [] }
        let week: TimeInterval = 7 * 86_400
        var sessionCounts = [Int](repeating: 0, count: weeks)
        var setCounts = [Int](repeating: 0, count: weeks)
        var tonnages = [Double](repeating: 0, count: weeks)

        for volume in perSession(of: sessions) {
            let age = now.timeIntervalSince(volume.date)
            guard age >= 0 else { continue }
            let weeksAgo = Int(age / week)
            guard weeksAgo < weeks else { continue }
            sessionCounts[weeksAgo] += 1
            setCounts[weeksAgo] += volume.sets
            tonnages[weeksAgo] += volume.tonnageKg
        }

        return (0..<weeks).reversed().map { weeksAgo in
            let end = now.addingTimeInterval(-Double(weeksAgo) * week)
            return WeekVolume(
                start: end.addingTimeInterval(-week), end: end,
                sessions: sessionCounts[weeksAgo], sets: setCounts[weeksAgo], tonnageKg: tonnages[weeksAgo]
            )
        }
    }

    /// The average of every week before the last one. Empty weeks before the first week
    /// with any training are ignored, so time before a lift was started does not count
    /// against it. Nil with fewer than `minimumWeeksForUsual` weeks to average.
    public static func usualWeek(before weeks: [WeekVolume]) -> UsualWeek? {
        let earlier = weeks.dropLast().drop { $0.sets == 0 }
        guard earlier.count >= minimumWeeksForUsual else { return nil }
        let count = Double(earlier.count)
        return UsualWeek(
            sets: Double(earlier.reduce(0) { $0 + $1.sets }) / count,
            tonnageKg: earlier.reduce(0) { $0 + $1.tonnageKg } / count,
            weeks: earlier.count
        )
    }

    /// The last 7 days against a usual week, as the daily call takes it.
    /// Nil when there are too few earlier weeks to know what is usual.
    public static func load(from weeks: [WeekVolume]) -> TrainingLoad? {
        guard let latest = weeks.last, let usual = usualWeek(before: weeks), usual.sets > 0 else { return nil }
        return TrainingLoad(recentSets: latest.sets, typicalWeeklySets: usual.sets)
    }
}
