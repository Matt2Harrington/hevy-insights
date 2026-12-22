import Foundation

/// The records Hevy awards a medal for.
public enum RecordKind: String, Sendable, CaseIterable, Codable {
    case heaviestWeight, bestOneRepMax, bestSetVolume, bestSessionVolume
    case mostReps, mostSessionReps
    case longestTime, longestDistance
}

/// What an exercise logs, which decides the records it can earn.
public enum ExerciseStyle: Sendable, Equatable {
    case weightAndReps
    /// Repetitions without a weight that counts: bodyweight and assisted exercises.
    case reps
    /// Bodyweight with optional extra weight.
    case weightedBodyweight
    case duration
    case weightAndDuration
    case distanceAndDuration
    case weightAndDistance

    /// Hevy's own table of records by type of exercise. Two gaps in it are filled here: weight
    /// over a distance is not listed, and bodyweight exercises never done with extra weight
    /// (`usesWeight` false) are treated as plain repetitions, since they would earn nothing.
    public func records(usesWeight: Bool) -> [RecordKind] {
        switch self {
        case .weightAndReps: [.heaviestWeight, .bestOneRepMax, .bestSetVolume, .bestSessionVolume]
        case .reps: [.mostReps, .mostSessionReps]
        case .weightedBodyweight: usesWeight ? [.heaviestWeight, .bestSetVolume] : [.mostReps, .mostSessionReps]
        case .duration: [.longestTime]
        case .weightAndDuration: [.heaviestWeight, .longestTime]
        case .distanceAndDuration: [.longestDistance, .longestTime]
        case .weightAndDistance: [.heaviestWeight, .longestDistance]
        }
    }
}

/// A logged set with everything a record can be made of.
public struct PerformedSet: Sendable, Equatable {
    public let kind: SetKind
    public let weightKg: Double
    public let reps: Int
    public let distanceMeters: Double
    public let seconds: Double

    public init(
        kind: SetKind = .normal, weightKg: Double = 0, reps: Int = 0, distanceMeters: Double = 0, seconds: Double = 0
    ) {
        self.kind = kind
        self.weightKg = weightKg
        self.reps = reps
        self.distanceMeters = distanceMeters
        self.seconds = seconds
    }

    /// Something was done: a set that was planned and left empty never counts.
    var wasPerformed: Bool { reps > 0 || distanceMeters > 0 || seconds > 0 }
}

/// One exercise within one workout.
public struct PerformedSession: Sendable, Equatable {
    /// The workout's id.
    public let id: String
    public let date: Date
    public let sets: [PerformedSet]

    public init(id: String, date: Date, sets: [PerformedSet]) {
        self.id = id
        self.date = date
        self.sets = sets
    }
}

/// A personal record at the moment it was set.
public struct RecordMark: Sendable, Equatable {
    public enum Standing: Sendable, Equatable, CaseIterable {
        /// Still the best ever.
        case current
        /// Beaten since, but nothing in its calendar year was better.
        case bestOfYear
        /// Beaten within the same calendar year.
        case beaten
    }

    public let kind: RecordKind
    /// In kilograms, repetitions, seconds or metres, depending on `kind`.
    public let value: Double
    /// The best before it. A first session has nothing to beat, so it never makes a mark.
    public let previous: Double
    public let sessionID: String
    public let date: Date
    /// The set that did it. Nil for records that belong to a whole session.
    public let set: PerformedSet?
    public let standing: Standing
    /// When a better one was set. Nil while it stands.
    public let beatenOn: Date?
}

public enum RecordHistory {
    /// Every record of one exercise in the order they were set.
    ///
    /// A record is a session's best that beats every session before it. Matching an earlier best
    /// is not a record, warm-ups never count, and a session earns each kind at most once.
    public static func marks(
        of sessions: [PerformedSession], style: ExerciseStyle, calendar: Calendar = .current
    ) -> [RecordMark] {
        let oldestFirst = sessions.compactMap(counted).sorted { a, b in
            a.date != b.date ? a.date < b.date : a.id < b.id
        }
        let usesWeight = oldestFirst.contains { session in session.sets.contains { $0.weightKg > 0 } }

        var found: [RecordMark] = []
        for kind in style.records(usesWeight: usesWeight) {
            found += marks(of: kind, in: oldestFirst, calendar: calendar)
        }
        // By date, keeping Hevy's order of kinds within a session.
        let order = found.indices.sorted { a, b in
            found[a].date != found[b].date ? found[a].date < found[b].date : a < b
        }
        return order.map { found[$0] }
    }

    /// The session with only the sets that can hold a record, or nil when it has none.
    private static func counted(_ session: PerformedSession) -> PerformedSession? {
        let sets = session.sets.filter { $0.kind != .warmup && $0.wasPerformed }
        return sets.isEmpty ? nil : PerformedSession(id: session.id, date: session.date, sets: sets)
    }

    private struct Best {
        let value: Double
        let set: PerformedSet?
    }

    private struct Step {
        let session: PerformedSession
        let best: Best
        let previous: Double
    }

    private static func marks(
        of kind: RecordKind, in oldestFirst: [PerformedSession], calendar: Calendar
    ) -> [RecordMark] {
        var steps: [Step] = []
        var standing: Double?
        for session in oldestFirst {
            guard let best = best(of: kind, in: session.sets) else { continue }
            guard let previous = standing else {
                standing = best.value
                continue
            }
            // Sums of the same sets in another order can differ in the last decimals.
            guard best.value > previous + 0.000_1 else { continue }
            steps.append(Step(session: session, best: best, previous: previous))
            standing = best.value
        }

        return steps.indices.map { index in
            let step = steps[index]
            let next = index + 1 < steps.count ? steps[index + 1].session.date : nil
            let standing: RecordMark.Standing =
                if let next {
                    calendar.isDate(next, equalTo: step.session.date, toGranularity: .year) ? .beaten : .bestOfYear
                } else {
                    .current
                }
            return RecordMark(
                kind: kind, value: step.best.value, previous: step.previous, sessionID: step.session.id,
                date: step.session.date, set: step.best.set, standing: standing, beatenOn: next
            )
        }
    }

    /// A session's best by one measure, or nil when it logged nothing of the kind.
    private static func best(of kind: RecordKind, in sets: [PerformedSet]) -> Best? {
        func top(_ measure: (PerformedSet) -> Double?) -> Best? {
            sets.reduce(nil as Best?) { best, set in
                guard let value = measure(set), value > best?.value ?? 0 else { return best }
                return Best(value: value, set: set)
            }
        }
        func total(_ measure: (PerformedSet) -> Double) -> Best? {
            let sum = sets.reduce(0) { $0 + measure($1) }
            return sum > 0 ? Best(value: sum, set: nil) : nil
        }
        return switch kind {
        case .heaviestWeight: top { $0.weightKg }
        case .bestOneRepMax:
            // Drop sets are left out, as in every other estimate in the app.
            top { $0.kind == .dropset ? nil : OneRepMax.epley(weightKg: $0.weightKg, reps: $0.reps) }
        case .bestSetVolume: top { $0.weightKg * Double($0.reps) }
        case .bestSessionVolume: total { $0.weightKg * Double($0.reps) }
        case .mostReps: top { Double($0.reps) }
        case .mostSessionReps: total { Double($0.reps) }
        case .longestTime: top { $0.seconds }
        case .longestDistance: top { $0.distanceMeters }
        }
    }
}
