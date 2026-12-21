import DemoData
import Engine
import Foundation
import Testing

@Suite struct TrainingVolumeTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func session(daysAgo: Double, sets: [LiftSet]) -> LiftSession {
        LiftSession(date: now.addingTimeInterval(-daysAgo * 86_400), sets: sets)
    }

    /// Three working sets of 100 kg for 5: 1,500 kg.
    func standardSession(daysAgo: Double) -> LiftSession {
        session(daysAgo: daysAgo, sets: [LiftSet](repeating: LiftSet(weightKg: 100, reps: 5), count: 3))
    }

    @Test func sessionVolumeLeavesOutWarmupsAndEmptySets() {
        let volume = TrainingVolume.volume(
            of: session(
                daysAgo: 1,
                sets: [
                    LiftSet(kind: .warmup, weightKg: 60, reps: 10),  // not work
                    LiftSet(weightKg: 100, reps: 5),                 // 500
                    LiftSet(kind: .failure, weightKg: 100, reps: 4), // 400
                    LiftSet(kind: .dropset, weightKg: 80, reps: 6),  // 480
                    LiftSet(weightKg: 100, reps: 0),                 // nothing was lifted
                ]
            )
        )

        #expect(volume.sets == 3)
        #expect(volume.reps == 15)
        #expect(volume.tonnageKg == 1_380)
    }

    @Test func bodyweightSetsCountAsSetsWithNoTonnage() {
        let volume = TrainingVolume.volume(of: session(daysAgo: 1, sets: [LiftSet(weightKg: 0, reps: 12)]))

        #expect(volume.sets == 1)
        #expect(volume.tonnageKg == 0)
    }

    @Test func perSessionIsOldestFirstAndSkipsWarmupOnlySessions() {
        let volumes = TrainingVolume.perSession(
            of: [
                standardSession(daysAgo: 2),
                session(daysAgo: 5, sets: [LiftSet(kind: .warmup, weightKg: 60, reps: 10)]),
                standardSession(daysAgo: 9),
            ]
        )

        #expect(volumes.map(\.date) == [now.addingTimeInterval(-9 * 86_400), now.addingTimeInterval(-2 * 86_400)])
    }

    @Test func weeksCountBackFromNowAndIncludeEmptyOnes() {
        let weeks = TrainingVolume.weekly(
            of: [
                standardSession(daysAgo: 0),     // last 7 days
                standardSession(daysAgo: 6.9),   // last 7 days
                standardSession(daysAgo: 7),     // exactly a week old: the week before
                standardSession(daysAgo: 20),    // two weeks before that
                standardSession(daysAgo: 28),    // older than the 4 weeks asked for
                standardSession(daysAgo: -1),    // in the future
            ],
            now: now, weeks: 4
        )

        #expect(weeks.count == 4)
        #expect(weeks.map(\.sessions) == [0, 1, 1, 2])
        #expect(weeks.map(\.sets) == [0, 3, 3, 6])
        #expect(weeks.map(\.tonnageKg) == [0, 1_500, 1_500, 3_000])
        #expect(weeks.last?.end == now)
        #expect(weeks.last?.start == now.addingTimeInterval(-7 * 86_400))
        #expect(weeks.first?.end == now.addingTimeInterval(-21 * 86_400))
    }

    @Test func askingForNoWeeksGivesNone() {
        #expect(TrainingVolume.weekly(of: [standardSession(daysAgo: 1)], now: now, weeks: 0).isEmpty)
    }

    @Test func usualWeekAveragesEarlierWeeksAndIgnoresTimeBeforeTheFirstSession() throws {
        // Oldest first: nothing, nothing, 3 sets, nothing, 6 sets, then the last 7 days.
        let weeks = TrainingVolume.weekly(
            of: [
                standardSession(daysAgo: 22), standardSession(daysAgo: 8), standardSession(daysAgo: 9),
                standardSession(daysAgo: 1), standardSession(daysAgo: 2), standardSession(daysAgo: 3),
            ],
            now: now, weeks: 6
        )
        #expect(weeks.map(\.sets) == [0, 0, 3, 0, 6, 9])

        let usual = try #require(TrainingVolume.usualWeek(before: weeks))

        // Three weeks count: 3, 0 and 6. The two empty weeks before the first session do not,
        // and neither does the last 7 days.
        #expect(usual.weeks == 3)
        #expect(usual.sets == 3)
        #expect(usual.tonnageKg == 1_500)
    }

    @Test func nothingIsUsualWithFewerThanTwoEarlierWeeks() {
        let weeks = TrainingVolume.weekly(
            of: [standardSession(daysAgo: 8), standardSession(daysAgo: 1)], now: now, weeks: 6
        )

        #expect(TrainingVolume.usualWeek(before: weeks) == nil)
        #expect(TrainingVolume.load(from: weeks) == nil)
    }

    @Test func loadComparesTheLastSevenDaysWithAUsualWeek() throws {
        let weeks = TrainingVolume.weekly(
            of: [
                standardSession(daysAgo: 15), standardSession(daysAgo: 8),
                standardSession(daysAgo: 1), standardSession(daysAgo: 2),
            ],
            now: now, weeks: 3
        )

        let load = try #require(TrainingVolume.load(from: weeks))

        #expect(load.recentSets == 6)
        #expect(load.typicalWeeklySets == 3)
    }

    @Test func theDemoLoadIsAboveAUsualWeek() throws {
        let load = try #require(DemoDay.load(now: now))

        // Bench and overhead press in the last 7 days, against weeks that were mostly bench alone.
        #expect(load.recentSets == 6)
        #expect(load.typicalWeeklySets > 3 && load.typicalWeeklySets < 4)
    }
}
