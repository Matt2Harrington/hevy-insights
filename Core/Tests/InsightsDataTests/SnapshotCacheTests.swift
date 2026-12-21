import Foundation
import HevyKit
import InsightsData
import Testing

@Suite struct SnapshotCacheTests {
    /// Uses every field the models have, with dates that are not on a whole second.
    private let snapshot = HevySnapshot(
        workouts: [
            Workout(
                id: "w1", title: "Push Day", routineID: "r1", description: "Felt strong",
                startTime: Date(timeIntervalSince1970: 1_799_990_000.123456),
                endTime: Date(timeIntervalSince1970: 1_799_993_600.987654),
                updatedAt: Date(timeIntervalSince1970: 1_799_993_700.5),
                createdAt: Date(timeIntervalSince1970: 1_799_993_700.25),
                exercises: [
                    WorkoutExercise(
                        index: 0, title: "Bench Press (Barbell)", exerciseTemplateID: "bench", supersetID: 1,
                        sets: [
                            WorkoutSet(index: 0, type: .warmup, weightKg: 60, reps: 10),
                            WorkoutSet(index: 1, type: .unknown, weightKg: 102.5, reps: 5, rpe: 9.5),
                            WorkoutSet(index: 2, type: .normal, distanceMeters: 400, durationSeconds: 92.5, customMetric: 3),
                        ]
                    )
                ]
            )
        ],
        routines: [
            Routine(
                id: "r1", title: "Push Day", folderID: 7, updatedAt: daysAgo(30.5), createdAt: daysAgo(60.25),
                exercises: [
                    RoutineExercise(
                        index: 0, title: "Bench Press (Barbell)", exerciseTemplateID: "bench", supersetID: 2,
                        restSeconds: 180, pinnedNotes: [ExerciseNote(content: "Pause on the chest.")],
                        sets: [
                            RoutineSet(index: 0, type: .failure, weightKg: 100, repRange: RepRange(start: 4, end: 6)),
                            RoutineSet(index: 1, type: .dropset, weightKg: 80, reps: 8, durationSeconds: 30),
                        ]
                    )
                ]
            )
        ],
        templates: [
            ExerciseTemplate(
                id: "bench", title: "Bench Press (Barbell)", type: "weight_reps", primaryMuscleGroup: .chest,
                secondaryMuscleGroups: [.triceps, .upperBack], equipment: "barbell", isCustom: true
            )
        ],
        syncedAt: Date(timeIntervalSince1970: 1_800_000_000.333),
        templatesSyncedAt: Date(timeIntervalSince1970: 1_799_500_000.777)
    )

    @Test func thereIsNothingToLoadBeforeTheFirstSave() async {
        let cache = SnapshotCache(directory: temporaryDirectory())

        #expect(await cache.load() == nil)
    }

    @Test func aSavedSnapshotLoadsBackUnchanged() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await SnapshotCache(directory: directory).save(snapshot)

        // A second cache on the same directory stands in for the next launch.
        #expect(await SnapshotCache(directory: directory).load() == snapshot)
    }

    @Test func savingCreatesTheDirectoryAndWritesOneFile() async throws {
        let root = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("nested/cache")

        try await SnapshotCache(directory: directory).save(snapshot)

        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["hevy-snapshot.json"])
    }

    @Test func aLaterSaveReplacesTheEarlierOne() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        var later = snapshot
        later.workouts = []

        try await cache.save(snapshot)
        try await cache.save(later)

        #expect(await cache.load() == later)
    }

    @Test func anUnreadableFileCountsAsNoCache() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: directory.appendingPathComponent("hevy-snapshot.json"))

        #expect(await SnapshotCache(directory: directory).load() == nil)
    }

    @Test func deleteAllLeavesNoHevyDataBehind() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        try await cache.save(snapshot)

        try await cache.deleteAll()

        #expect(await cache.load() == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test func deleteAllIsQuietWhenNothingWasCached() async throws {
        let cache = SnapshotCache(directory: temporaryDirectory())

        try await cache.deleteAll()
    }
}
