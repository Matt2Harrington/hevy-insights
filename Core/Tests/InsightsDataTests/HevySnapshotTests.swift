import Foundation
import HevyKit
import InsightsData
import Testing

@Suite struct HevySnapshotTests {
    private let snapshot = HevySnapshot(
        workouts: [workout("recent", daysAgo: 1), workout("middle", daysAgo: 3), workout("old", daysAgo: 5)],
        routines: [], templates: [], syncedAt: daysAgo(1)
    )

    @Test func anUpdateInsertsANewWorkoutInDateOrder() {
        let result = snapshot.applying([.updated(workout("new", daysAgo: 2))])

        #expect(result.workouts.map(\.id) == ["recent", "new", "middle", "old"])
    }

    @Test func anUpdateReplacesTheWorkoutWithTheSameID() {
        let edited = workout("middle", daysAgo: 3, [exercise("bench", "Bench", [set(0, 100, 5)])])

        let result = snapshot.applying([.updated(edited)])

        #expect(result.workouts.map(\.id) == ["recent", "middle", "old"])
        #expect(result.workouts[1] == edited)
    }

    @Test func aDeleteRemovesTheWorkout() {
        let result = snapshot.applying([.deleted(id: "middle", deletedAt: now), .deleted(id: "never-seen", deletedAt: nil)])

        #expect(result.workouts.map(\.id) == ["recent", "old"])
    }

    @Test func aDeleteIsFinalWhicheverWayRoundTheFeedIsRead() {
        let created = WorkoutEvent.updated(workout("brief", daysAgo: 0.5))
        let removed = WorkoutEvent.deleted(id: "brief", deletedAt: now)

        #expect(snapshot.applying([removed, created]) == snapshot)
        #expect(snapshot.applying([created, removed]) == snapshot)
    }

    @Test func theLatestOfSeveralUpdatesWins() {
        let first = Workout(
            id: "middle", title: "First edit", startTime: daysAgo(3), endTime: daysAgo(3), updatedAt: daysAgo(0.6),
            createdAt: daysAgo(3)
        )
        let second = Workout(
            id: "middle", title: "Second edit", startTime: daysAgo(3), endTime: daysAgo(3), updatedAt: daysAgo(0.2),
            createdAt: daysAgo(3)
        )

        #expect(snapshot.applying([.updated(second), .updated(first)]).workouts[1].title == "Second edit")
        #expect(snapshot.applying([.updated(first), .updated(second)]).workouts[1].title == "Second edit")
    }

    @Test func applyingLeavesEverythingElseAlone() {
        let result = snapshot.applying([.updated(workout("new", daysAgo: 2))])

        #expect(result.syncedAt == snapshot.syncedAt)
        #expect(result.templatesSyncedAt == snapshot.templatesSyncedAt)
        #expect(snapshot.applying([]) == snapshot)
    }

    @Test func templatesAreAsOldAsTheSnapshotUnlessToldOtherwise() {
        #expect(snapshot.templatesSyncedAt == snapshot.syncedAt)
        let older = HevySnapshot(workouts: [], routines: [], templates: [], syncedAt: now, templatesSyncedAt: daysAgo(3))
        #expect(older.templatesSyncedAt == daysAgo(3))
    }
}
