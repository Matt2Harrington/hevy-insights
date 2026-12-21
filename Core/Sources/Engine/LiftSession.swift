import Foundation

// Engine takes plain values in and returns findings out.
// It must not import anything beyond Foundation.

public enum SetKind: Sendable, Equatable {
    case normal, warmup, dropset, failure
}

/// One logged set of a weighted lift.
public struct LiftSet: Sendable, Equatable {
    public var kind: SetKind
    public var weightKg: Double
    public var reps: Int

    public init(kind: SetKind = .normal, weightKg: Double, reps: Int) {
        self.kind = kind
        self.weightKg = weightKg
        self.reps = reps
    }
}

/// Every set of one lift within one workout.
public struct LiftSession: Sendable, Equatable {
    public var date: Date
    public var sets: [LiftSet]

    public init(date: Date, sets: [LiftSet]) {
        self.date = date
        self.sets = sets
    }
}

/// How much weight a finding can bear. Derived from sample size and distance from the threshold.
public enum Confidence: Int, Sendable, Comparable, CaseIterable {
    case low, medium, high

    public static func < (lhs: Confidence, rhs: Confidence) -> Bool { lhs.rawValue < rhs.rawValue }

    /// One level down, stopping at low.
    public var lowered: Confidence { Confidence(rawValue: rawValue - 1) ?? .low }
}
