import Foundation

/// The best a lift has ever been, by the measures Hevy lists as personal records.
/// Warmups never set a record, and neither does a set with no weight or no reps.
public struct LiftRecords: Sendable, Equatable {
    /// A set that holds a record, and when it was done.
    public struct SetRecord: Sendable, Equatable {
        public let date: Date
        public let weightKg: Double
        public let reps: Int

        public var volumeKg: Double { weightKg * Double(reps) }
    }

    /// The heaviest set. At equal weight, the one with more reps.
    public let heaviest: SetRecord?
    /// The session with the highest estimated one-rep max.
    public let bestEstimate: TrendPoint?
    /// The set with the most weight times reps.
    public let bestSetVolume: SetRecord?
    /// The session with the most weight times reps.
    public let bestSessionVolume: SessionVolume?
    /// The heaviest weight for each number of reps done, fewest reps first.
    public let byReps: [SetRecord]

    /// The earliest set or session wins every tie, since that is when the mark was first set.
    public init(sessions: [LiftSession]) {
        let oldestFirst = sessions.sorted { $0.date < $1.date }
        let sets = oldestFirst.flatMap { session in
            session.sets
                .filter { TrainingVolume.isWorking($0) && $0.weightKg > 0 }
                .map { SetRecord(date: session.date, weightKg: $0.weightKg, reps: $0.reps) }
        }

        heaviest = Self.first(of: sets) { ($0.weightKg, Double($0.reps)) > ($1.weightKg, Double($1.reps)) }
        bestEstimate = OneRepMax.record(in: OneRepMax.trend(of: oldestFirst))
        bestSetVolume = Self.first(of: sets) { $0.volumeKg > $1.volumeKg }
        bestSessionVolume = Self.first(of: TrainingVolume.perSession(of: oldestFirst).filter { $0.tonnageKg > 0 }) {
            $0.tonnageKg > $1.tonnageKg
        }
        byReps = Dictionary(grouping: sets, by: \.reps)
            .compactMap { _, sets in Self.first(of: sets) { $0.weightKg > $1.weightKg } }
            .sorted { $0.reps < $1.reps }
    }

    /// The best element, keeping the first one when several are equal.
    private static func first<Element>(of elements: [Element], isBetter: (Element, Element) -> Bool) -> Element? {
        elements.reduce(nil as Element?) { best, element in
            guard let best else { return element }
            return isBetter(element, best) ? element : best
        }
    }
}
