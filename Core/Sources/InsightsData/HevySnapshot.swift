import Foundation
import HevyKit

/// Everything fetched from Hevy for one account, as of `syncedAt`.
public struct HevySnapshot: Codable, Sendable, Equatable {
    /// Newest first by start time.
    public var workouts: [Workout]
    public var routines: [Routine]
    public var templates: [ExerciseTemplate]
    public var syncedAt: Date
    /// When the exercise templates were last fetched. They change rarely, so they are
    /// refreshed less often than the rest.
    public var templatesSyncedAt: Date

    /// `templatesSyncedAt` defaults to `syncedAt`.
    public init(
        workouts: [Workout], routines: [Routine], templates: [ExerciseTemplate], syncedAt: Date,
        templatesSyncedAt: Date? = nil
    ) {
        self.workouts = workouts
        self.routines = routines
        self.templates = templates
        self.syncedAt = syncedAt
        self.templatesSyncedAt = templatesSyncedAt ?? syncedAt
    }

    /// Applies change-feed events: `updated` inserts or replaces by id, `deleted` removes.
    /// Keeps newest-first order.
    ///
    /// The result does not depend on the order of `events`: a delete is final, and of several
    /// updates to one workout the one with the latest `updatedAt` wins.
    public func applying(_ events: [WorkoutEvent]) -> HevySnapshot {
        var deleted = Set<String>()
        var updated: [String: Workout] = [:]
        for event in events {
            switch event {
            case .deleted(let id, _):
                deleted.insert(id)
            case .updated(let workout):
                if let seen = updated[workout.id], seen.updatedAt >= workout.updatedAt { continue }
                updated[workout.id] = workout
            }
        }

        var byID: [String: Workout] = [:]
        for workout in workouts { byID[workout.id] = workout }
        byID.merge(updated) { _, new in new }
        for id in deleted { byID[id] = nil }

        var result = self
        result.workouts = HevySnapshot.newestFirst(Array(byID.values))
        return result
    }

    /// Newest first by start time. Workouts that start at the same instant are ordered by id,
    /// so the order never depends on how they arrived.
    static func newestFirst(_ workouts: [Workout]) -> [Workout] {
        workouts.sorted { a, b in
            a.startTime != b.startTime ? a.startTime > b.startTime : a.id < b.id
        }
    }
}
