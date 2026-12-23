import Foundation

/// A round number reached. Unlike a record it can never be beaten, so it is kept for good.
public struct Milestone: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Hashable {
        case workouts
        /// Calendar weeks in a row with at least one workout.
        case weeksInARow
        /// Everything ever lifted, added up.
        case totalWeight
        /// A weight on the bar for one lift, by its id.
        case lift(String)
    }

    public struct ID: Hashable, Sendable {
        public let kind: Kind
        public let mark: Double
    }

    public let kind: Kind
    /// The round number. Weights are in the person's own unit: 225 means 225 lb to someone who
    /// trains in pounds.
    public let mark: Double
    /// The workout that reached it.
    public let sessionID: String
    public let date: Date

    public var id: ID { ID(kind: kind, mark: mark) }
}

/// How far along the way to the next one.
public struct MilestoneProgress: Sendable, Equatable, Identifiable {
    public let kind: Milestone.Kind
    public let current: Double
    public let next: Double

    public var id: Milestone.Kind { kind }
    /// 0 to 1.
    public var fraction: Double { next > 0 ? min(max(current / next, 0), 1) : 0 }
}

/// What milestones need to know about one workout.
public struct MilestoneWorkout: Sendable, Equatable {
    public let id: String
    public let date: Date
    /// Weight times reps over its working sets.
    public let tonnageKg: Double
    /// The heaviest working set of each barbell lift, by the lift's id.
    public let heaviestKg: [String: Double]

    public init(id: String, date: Date, tonnageKg: Double, heaviestKg: [String: Double]) {
        self.id = id
        self.date = date
        self.tonnageKg = tonnageKg
        self.heaviestKg = heaviestKg
    }
}

public struct MilestoneRules: Sendable, Equatable {
    /// Kilograms in one of the units the weight marks are in.
    public var kilogramsPerUnit: Double
    public var workoutMarks: [Double]
    public var weekMarks: [Double]
    public var totalMarks: [Double]
    public var liftMarks: [Double]

    private static let workouts: [Double] = [10, 25, 50, 100, 200, 300, 400, 500, 750, 1_000, 1_500, 2_000, 3_000]
    private static let weeks: [Double] = [4, 8, 12, 26, 52, 78, 104, 156, 208, 260]

    /// Lifts count at whole pairs of 20 kg plates on a 20 kg bar.
    public static let kilograms = MilestoneRules(
        kilogramsPerUnit: 1, workoutMarks: workouts, weekMarks: weeks,
        totalMarks: [10_000, 25_000, 50_000, 100_000, 250_000, 500_000, 1_000_000, 2_000_000, 5_000_000],
        liftMarks: [60, 100, 140, 180, 220, 260, 300, 340, 380]
    )

    /// Lifts count at whole pairs of 45 lb plates on a 45 lb bar.
    public static let pounds = MilestoneRules(
        kilogramsPerUnit: 0.453_592_37, workoutMarks: workouts, weekMarks: weeks,
        totalMarks: [25_000, 50_000, 100_000, 250_000, 500_000, 1_000_000, 2_500_000, 5_000_000, 10_000_000],
        liftMarks: [135, 225, 315, 405, 495, 585, 675, 765, 855]
    )

    /// Every milestone reached, oldest first. A workout that passes several marks of one kind at
    /// once, such as a first session already at 100 kg, earns only the highest.
    public func reached(in workouts: [MilestoneWorkout], calendar: Calendar = .current) -> [Milestone] {
        var found: [Milestone] = []
        walk(workouts, calendar: calendar) { workout, kind, value, best in
            guard let mark = marks(for: kind).last(where: { $0 <= value && $0 > best }) else { return }
            found.append(Milestone(kind: kind, mark: mark, sessionID: workout.id, date: workout.date))
        }
        return found
    }

    /// Workouts, weeks in a row and total weight, each with what comes next. Lifts are left out:
    /// their next step is the next record. A kind with every mark reached is left out too.
    public func progress(in workouts: [MilestoneWorkout], now: Date, calendar: Calendar = .current) -> [MilestoneProgress] {
        guard !workouts.isEmpty else { return [] }
        var best: [Milestone.Kind: Double] = [:]
        var latest: [Milestone.Kind: Double] = [:]
        walk(workouts.filter { $0.date <= now }, calendar: calendar) { _, kind, value, _ in
            best[kind] = max(best[kind] ?? 0, value)
            latest[kind] = value
        }
        // A run lives on through a week that is not over. A whole week missed ends it.
        if let last = workouts.map(\.date).filter({ $0 <= now }).max(), Self.weeks(from: last, to: now, calendar: calendar) > 1 {
            latest[.weeksInARow] = 0
        }
        return [Milestone.Kind.workouts, .weeksInARow, .totalWeight].compactMap { kind in
            guard let next = marks(for: kind).first(where: { $0 > (best[kind] ?? 0) }) else { return nil }
            return MilestoneProgress(kind: kind, current: latest[kind] ?? 0, next: next)
        }
    }

    private func marks(for kind: Milestone.Kind) -> [Double] {
        switch kind {
        case .workouts: workoutMarks
        case .weeksInARow: weekMarks
        case .totalWeight: totalMarks
        case .lift: liftMarks
        }
    }

    /// Goes through the workouts in order, giving where each kind stands after every workout and
    /// the best it had been before.
    private func walk(
        _ workouts: [MilestoneWorkout], calendar: Calendar,
        visit: (MilestoneWorkout, Milestone.Kind, Double, Double) -> Void
    ) {
        var best: [Milestone.Kind: Double] = [:]
        var total = 0.0
        var run = 0
        var previous: Date?
        let oldestFirst = workouts.sorted { $0.date != $1.date ? $0.date < $1.date : $0.id < $1.id }

        for (index, workout) in oldestFirst.enumerated() {
            total += max(workout.tonnageKg, 0)
            switch previous.map({ Self.weeks(from: $0, to: workout.date, calendar: calendar) }) {
            case 0?: break
            case 1?: run += 1
            default: run = 1
            }
            previous = workout.date

            // A 225 lb set comes back from the API a hair under 225 lb in kilograms.
            func inUnit(_ kilograms: Double) -> Double { kilograms / kilogramsPerUnit + 0.05 }
            var values: [(Milestone.Kind, Double)] = [
                (.workouts, Double(index + 1)), (.weeksInARow, Double(run)), (.totalWeight, total / kilogramsPerUnit),
            ]
            values += workout.heaviestKg.sorted { $0.key < $1.key }.map { (.lift($0.key), inUnit($0.value)) }
            for (kind, value) in values {
                visit(workout, kind, value, best[kind] ?? 0)
                best[kind] = max(best[kind] ?? 0, value)
            }
        }
    }

    /// Calendar weeks between two dates: 0 in the same week, 1 from one week to the next.
    private static func weeks(from start: Date, to end: Date, calendar: Calendar) -> Int {
        guard
            let first = calendar.dateInterval(of: .weekOfYear, for: start)?.start,
            let last = calendar.dateInterval(of: .weekOfYear, for: end)?.start
        else { return 0 }
        // Rounded, because a week with a clock change is an hour longer or shorter.
        return Int((last.timeIntervalSince(first) / (7 * 86_400)).rounded())
    }
}
