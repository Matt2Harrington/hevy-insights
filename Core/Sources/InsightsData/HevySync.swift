import Foundation
import HevyKit

/// Brings the cached snapshot up to date with Hevy.
public struct HevySync: Sendable {
    /// Exercise templates older than this are fetched again.
    public static let templateLifetime: TimeInterval = 7 * 86_400

    /// Share of a full fetch's progress given to workouts, which are nearly all of its requests.
    private static let workoutShare = 0.9

    private let client: HevyClient
    private let cache: SnapshotCache

    /// The change feed is read from this long before the last sync. The device clock and
    /// Hevy's can differ, and applying an event twice changes nothing.
    public static let feedOverlap: TimeInterval = 5 * 60

    public init(client: HevyClient, cache: SnapshotCache) {
        self.client = client
        self.cache = cache
    }

    /// Full fetch when there is no cache; otherwise the change feed since the cached `syncedAt`,
    /// plus fresh routines. Exercise templates are refetched when the cache has none or they are
    /// more than 7 days old. Saves the result to the cache before returning it.
    /// `progress` reports 0...1 for a full fetch.
    ///
    /// `now` becomes the new `syncedAt`, so pass the time the sync starts: a workout logged
    /// while it runs is then picked up by the next one.
    public func sync(now: Date, progress: (@Sendable (Double) -> Void)? = nil) async throws -> HevySnapshot {
        let snapshot: HevySnapshot
        if let cached = await cache.load() {
            snapshot = try await update(cached, now: now)
        } else {
            snapshot = try await fullFetch(now: now, progress: progress)
        }
        try await cache.save(snapshot)
        return snapshot
    }

    private func fullFetch(now: Date, progress: (@Sendable (Double) -> Void)?) async throws -> HevySnapshot {
        progress?(0)
        let workouts = try await client.allWorkouts { fetched, total in
            guard total > 0 else { return }
            progress?(HevySync.workoutShare * Double(fetched) / Double(total))
        }
        let routines = try await client.allRoutines()
        let templates = try await client.allExerciseTemplates()
        progress?(1)
        return HevySnapshot(
            workouts: HevySnapshot.newestFirst(workouts), routines: routines, templates: templates, syncedAt: now
        )
    }

    private func update(_ cached: HevySnapshot, now: Date) async throws -> HevySnapshot {
        var snapshot = cached.applying(try await client.allWorkoutEvents(since: cached.syncedAt.addingTimeInterval(-Self.feedOverlap)))
        snapshot.routines = try await client.allRoutines()
        let templatesAreStale = now.timeIntervalSince(cached.templatesSyncedAt) > HevySync.templateLifetime
        if cached.templates.isEmpty || templatesAreStale {
            snapshot.templates = try await client.allExerciseTemplates()
            snapshot.templatesSyncedAt = now
        }
        snapshot.syncedAt = now
        return snapshot
    }
}
