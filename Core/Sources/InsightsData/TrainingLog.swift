import Engine
import Foundation
import HevyKit

/// One lift within one workout, as an exercise's history lists it.
public struct SessionLog: Sendable, Equatable, Identifiable {
    /// The workout's id.
    public let id: String
    public let workoutTitle: String
    public let date: Date
    /// In the order they were logged, warmups included.
    public let sets: [LiftSet]
}

/// What was trained over the last 7 calendar days, today included.
public struct TrainingWeek: Sendable, Equatable {
    public struct Day: Sendable, Equatable, Identifiable {
        /// Midnight at the start of the day.
        public let date: Date
        public let didTrain: Bool

        public var id: Date { date }
    }

    /// Oldest first, ending with today.
    public let days: [Day]
    public let workouts: Int
    public let duration: TimeInterval
    /// Working sets.
    public let sets: Int
    public let tonnageKg: Double
}

extension TrainingHistory {
    /// Every workout that has the lift, newest first. Follows the same rules as `liftHistories`:
    /// sets with no reps are dropped, and repeated entries in one workout are joined.
    public static func log(of templateID: String, in workouts: [Workout]) -> [SessionLog] {
        workouts
            .compactMap { workout -> SessionLog? in
                let sets = liftSets(of: templateID, in: workout)
                guard !sets.isEmpty else { return nil }
                return SessionLog(id: workout.id, workoutTitle: workout.title, date: workout.startTime, sets: sets)
            }
            .sorted { a, b in a.date != b.date ? a.date > b.date : a.id < b.id }
    }

    /// The last 7 calendar days. Workouts dated after `now` are ignored.
    public static func week(from workouts: [Workout], now: Date, calendar: Calendar = .current) -> TrainingWeek {
        let today = calendar.startOfDay(for: now)
        let dates = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let recent = workouts.filter { $0.startTime >= (dates.first ?? today) && $0.startTime <= now }
        let trained = Set(recent.map { calendar.startOfDay(for: $0.startTime) })
        let volumes = TrainingVolume.perSession(of: sessions(from: recent, training: nil, templates: []))
        return TrainingWeek(
            days: dates.map { TrainingWeek.Day(date: $0, didTrain: trained.contains($0)) },
            workouts: recent.count,
            duration: recent.reduce(0) { $0 + max($1.endTime.timeIntervalSince($1.startTime), 0) },
            sets: volumes.reduce(0) { $0 + $1.sets },
            tonnageKg: volumes.reduce(0) { $0 + $1.tonnageKg }
        )
    }
}
