import Engine
import Foundation
import HevyKit

/// A change to try in response to a finding. Nothing in Hevy is overwritten: the change is a
/// new routine built from a copy of an existing one.
public struct RoutineChange: Sendable, Equatable, Identifiable {
    public struct SetLine: Sendable, Equatable {
        public let type: SetType
        public let weightKg: Double?
        public let reps: Int?
        public let repRange: RepRange?

        public init(type: SetType, weightKg: Double?, reps: Int?, repRange: RepRange?) {
            self.type = type
            self.weightKg = weightKg
            self.reps = reps
            self.repRange = repRange
        }
    }

    /// One exercise that differs between the original routine and the copy.
    /// `before` is empty for an added exercise.
    public struct ExerciseDiff: Sendable, Equatable, Identifiable {
        public let templateID: String
        public let name: String
        public let before: [SetLine]
        public let after: [SetLine]
        /// Its old place in the routine, counted from 1, when it was moved to the front.
        public let movedFrom: Int?

        public var id: String { templateID }

        public init(templateID: String, name: String, before: [SetLine], after: [SetLine], movedFrom: Int? = nil) {
            self.templateID = templateID
            self.name = name
            self.before = before
            self.after = after
            self.movedFrom = movedFrom
        }
    }

    public let kind: Finding.Kind
    /// The stalled lift this is for.
    public let liftID: String
    public let liftName: String
    /// The routine the copy is made from.
    public let sourceRoutineID: String
    public let sourceTitle: String
    /// What gets posted to Hevy as a new routine.
    public let draft: RoutineDraft
    public let diffs: [ExerciseDiff]

    public var id: Finding.Kind { kind }

    public init(
        kind: Finding.Kind, liftID: String, liftName: String, sourceRoutineID: String, sourceTitle: String,
        draft: RoutineDraft, diffs: [ExerciseDiff]
    ) {
        self.kind = kind
        self.liftID = liftID
        self.liftName = liftName
        self.sourceRoutineID = sourceRoutineID
        self.sourceTitle = sourceTitle
        self.draft = draft
        self.diffs = diffs
    }
}

/// Builds the routine change that goes with a finding.
///
/// The rules are fixed and the numbers are starting defaults to tune against real data.
/// A finding is only the most likely explanation, so a change is something to try, not a fix.
public enum RoutineChangeBuilder {
    /// The step suggested weights are rounded down to, unless told otherwise: 2.5 kg.
    public static let weightStep = 2.5
    /// A routine counts as in use when it was performed within this many days.
    public static let recentDays = 28
    /// A lift added to a second day starts at this share of its latest top-set weight.
    public static let secondSessionShare = 0.9
    /// Sets given to a lift added to a second day.
    public static let secondSessionSets = 3

    /// Nil when the change cannot be built: the lift has no estimable set, no routine fits,
    /// the lift is too light for a weight to survive rounding down to `weightStep`, or the copy
    /// would not differ from the original. `lift.templateID` identifies the exercise.
    ///
    /// - Parameter weightStep: In kilograms. Five pounds, for someone who trains in pounds.
    public static func change(
        for kind: Finding.Kind, lift: LiftHistory, snapshot: HevySnapshot, weightStep: Double = weightStep, now: Date
    ) -> RoutineChange? {
        // The reference set: the best set of the most recent session that has an estimable one.
        let newestFirst = lift.sessions.sorted { $0.date > $1.date }
        guard let reference = newestFirst.lazy.compactMap(OneRepMax.best(in:)).first else { return nil }
        let performed = RoutineUse.all(of: snapshot.routines, in: snapshot.workouts, upTo: now)
        let home = routine(containing: lift.templateID, in: snapshot.routines, performed: performed)
        switch kind {
        case .staleStimulus:
            return repRangeShift(lift: lift, reference: reference, source: home, step: weightStep)
        case .frequency:
            return secondSession(
                lift: lift, reference: reference, home: home, performed: performed, step: weightStep, now: now
            )
        case .fatigue:
            return lighterWeek(lift: lift, source: home)
        case .order:
            return liftFirst(lift: lift, source: home)
        case .recovery, .nutrition, .bodyWeight:
            // Sleeping and eating are not something a routine can change.
            return nil
        }
    }

    /// Moves the lift to a different rep range at the weight that gives the same estimated
    /// one-rep max: heavy sets of 6 or fewer go to 8-10, anything lighter goes to 4-6.
    private static func repRangeShift(
        lift: LiftHistory, reference: OneRepMax.Estimate, source: Routine?, step: Double
    ) -> RoutineChange? {
        guard let source else { return nil }
        let (reps, range) =
            reference.reps <= 6 ? (8, RepRange(start: 8, end: 10)) : (5, RepRange(start: 4, end: 6))
        // Epley, solved for the weight at the new reps.
        let weight = roundedDown(reference.value / (1 + Double(reps) / 30), to: step)
        guard weight > 0 else { return nil }

        let copy = RoutineDraft(copyOf: source, title: "\(source.title) (rep change)")
        var draft = copy
        for index in draft.exercises.indices where draft.exercises[index].exerciseTemplateID == lift.templateID {
            draft.exercises[index].sets = draft.exercises[index].sets.map { set in
                guard set.type != .warmup else { return set }
                var changed = set
                changed.reps = reps
                changed.repRange = range
                // A set with no weight is bodyweight work, which has no weight to change.
                if set.weightKg != nil { changed.weightKg = weight }
                return changed
            }
        }
        guard draft != copy else { return nil }

        return RoutineChange(
            kind: .staleStimulus, liftID: lift.templateID, liftName: lift.name, sourceRoutineID: source.id, sourceTitle: source.title, draft: draft,
            diffs: [
                RoutineChange.ExerciseDiff(
                    templateID: lift.templateID, name: lift.name,
                    before: lines(of: lift.templateID, in: copy), after: lines(of: lift.templateID, in: draft)
                )
            ]
        )
    }

    /// Adds the lift to a routine that is in use and does not have it yet, a little lighter
    /// than its latest top set. `home` is the routine the lift is in now, if any.
    private static func secondSession(
        lift: LiftHistory, reference: OneRepMax.Estimate, home: Routine?, performed: [RoutineUse],
        step: Double, now: Date
    ) -> RoutineChange? {
        let windowStart = now.addingTimeInterval(-Double(recentDays) * 86_400)
        let inUse = performed.first { use in
            use.lastPerformed > windowStart && !contains(use.routine, lift.templateID)
        }
        guard let target = inUse?.routine else { return nil }

        let rest = home?.exercises.first { $0.exerciseTemplateID == lift.templateID }?.restSeconds
        let weight = roundedDown(reference.weightKg * secondSessionShare, to: step)
        guard weight > 0 else { return nil }
        let set = RoutineDraft.Set(type: .normal, weightKg: weight, reps: reference.reps)
        let added = RoutineDraft.Exercise(
            exerciseTemplateID: lift.templateID, restSeconds: rest,
            sets: Array(repeating: set, count: secondSessionSets)
        )
        var draft = RoutineDraft(copyOf: target, title: "\(target.title) + \(lift.name)")
        draft.exercises.append(added)

        return RoutineChange(
            kind: .frequency, liftID: lift.templateID, liftName: lift.name, sourceRoutineID: target.id,
            sourceTitle: target.title, draft: draft,
            diffs: [
                RoutineChange.ExerciseDiff(
                    templateID: lift.templateID, name: lift.name, before: [], after: added.sets.map(line)
                )
            ]
        )
    }

    /// About half the work at the same weights, for a week: the first half of every exercise's
    /// working sets, rounded up. Warm-ups stay.
    private static func lighterWeek(lift: LiftHistory, source: Routine?) -> RoutineChange? {
        guard let source else { return nil }
        let copy = RoutineDraft(copyOf: source, title: "\(source.title) (lighter week)")
        var draft = copy
        for index in draft.exercises.indices {
            let working = draft.exercises[index].sets.count { $0.type != .warmup }
            var left = (working + 1) / 2
            draft.exercises[index].sets.removeAll { set in
                guard set.type != .warmup else { return false }
                left -= 1
                return left < 0
            }
        }
        guard draft != copy else { return nil }

        let titles = Dictionary(source.exercises.map { ($0.exerciseTemplateID, $0.title) }) { first, _ in first }
        // Once each, even when an exercise is in the routine twice: its sets are listed together.
        var seen = Set<String>()
        let diffs = copy.exercises.map(\.exerciseTemplateID).filter { seen.insert($0).inserted }.compactMap { id in
            let (before, after) = (lines(of: id, in: copy), lines(of: id, in: draft))
            return before == after
                ? nil : RoutineChange.ExerciseDiff(templateID: id, name: titles[id] ?? "", before: before, after: after)
        }
        return RoutineChange(
            kind: .fatigue, liftID: lift.templateID, liftName: lift.name, sourceRoutineID: source.id,
            sourceTitle: source.title, draft: draft, diffs: diffs
        )
    }

    /// Puts the lift at the front of its routine, along with anything it is supersetted with.
    private static func liftFirst(lift: LiftHistory, source: Routine?) -> RoutineChange? {
        guard let source else { return nil }
        let copy = RoutineDraft(copyOf: source, title: "\(source.title) (\(lift.name) first)")
        guard let place = copy.exercises.firstIndex(where: { $0.exerciseTemplateID == lift.templateID }) else { return nil }
        let superset = copy.exercises[place].supersetID
        func moves(_ index: Int) -> Bool {
            index == place || (superset != nil && copy.exercises[index].supersetID == superset)
        }
        var draft = copy
        draft.exercises = copy.exercises.indices.filter(moves).map { copy.exercises[$0] }
            + copy.exercises.indices.filter { !moves($0) }.map { copy.exercises[$0] }
        guard draft != copy else { return nil }

        let sets = lines(of: lift.templateID, in: draft)
        return RoutineChange(
            kind: .order, liftID: lift.templateID, liftName: lift.name, sourceRoutineID: source.id,
            sourceTitle: source.title, draft: draft,
            diffs: [
                RoutineChange.ExerciseDiff(
                    templateID: lift.templateID, name: lift.name, before: sets, after: sets, movedFrom: place + 1
                )
            ]
        )
    }

    /// The routine with this exercise that was performed last. When none of them was ever
    /// performed, the one updated last.
    private static func routine(
        containing templateID: String, in routines: [Routine], performed: [RoutineUse]
    ) -> Routine? {
        if let use = performed.first(where: { contains($0.routine, templateID) }) { return use.routine }
        return routines
            .filter { contains($0, templateID) }
            .max { (a: Routine, b: Routine) -> Bool in
                a.updatedAt != b.updatedAt ? a.updatedAt < b.updatedAt : a.id > b.id
            }
    }

    private static func contains(_ routine: Routine, _ templateID: String) -> Bool {
        routine.exercises.contains { $0.exerciseTemplateID == templateID }
    }

    /// Rounds down to a step, so a suggestion is never heavier than the rule asked for.
    static func roundedDown(_ weightKg: Double, to step: Double = weightStep) -> Double {
        // The small allowance keeps 90 kg that was computed as 89.999... at 90.
        (weightKg / step + 1e-9).rounded(.down) * step
    }

    private static func lines(of templateID: String, in draft: RoutineDraft) -> [RoutineChange.SetLine] {
        draft.exercises.filter { $0.exerciseTemplateID == templateID }.flatMap(\.sets).map(line)
    }

    private static func line(_ set: RoutineDraft.Set) -> RoutineChange.SetLine {
        RoutineChange.SetLine(type: set.type, weightKg: set.weightKg, reps: set.reps, repRange: set.repRange)
    }
}
