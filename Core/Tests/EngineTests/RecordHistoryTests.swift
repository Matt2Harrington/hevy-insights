import Engine
import Foundation
import Testing

@Suite struct RecordHistoryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func session(_ date: Date, id: String? = nil, _ sets: PerformedSet...) -> PerformedSession {
        PerformedSession(id: id ?? date.ISO8601Format(), date: date, sets: sets)
    }

    private func marks(_ sessions: [PerformedSession], _ style: ExerciseStyle = .weightAndReps) -> [RecordMark] {
        RecordHistory.marks(of: sessions, style: style, calendar: calendar)
    }

    @Test func aFirstSessionSetsTheMarkToBeatAndEarnsNothing() {
        #expect(marks([session(date(2026, 1, 1), PerformedSet(weightKg: 100, reps: 5))]).isEmpty)
        #expect(marks([]).isEmpty)
    }

    @Test func aHeavierSetEarnsEveryRecordItBeats() {
        let found = marks([
            session(date(2026, 1, 1), PerformedSet(weightKg: 100, reps: 5)),
            session(date(2026, 1, 8), id: "second", PerformedSet(weightKg: 105, reps: 5)),
        ])

        #expect(found.map(\.kind) == [.heaviestWeight, .bestOneRepMax, .bestSetVolume, .bestSessionVolume])
        let after = OneRepMax.epley(weightKg: 105, reps: 5) ?? 0
        let before = OneRepMax.epley(weightKg: 100, reps: 5) ?? 0
        #expect(found.map(\.value) == [105, after, 525, 525])
        #expect(found.map(\.previous) == [100, before, 500, 500])
        for mark in found {
            #expect(mark.sessionID == "second")
            #expect(mark.standing == .current)
            #expect(mark.beatenOn == nil)
            // A session total belongs to no one set.
            #expect((mark.set == nil) == (mark.kind == .bestSessionVolume))
        }
    }

    @Test func matchingTheBestIsNotARecord() {
        let set = PerformedSet(weightKg: 100, reps: 5)
        #expect(marks([session(date(2026, 1, 1), set), session(date(2026, 1, 8), set)]).isEmpty)
    }

    @Test func theSameSetsInAnotherOrderAreNotARecord() {
        let sets = [0.1, 0.2, 0.3].map { PerformedSet(weightKg: $0, reps: 1) }
        let found = marks([
            PerformedSession(id: "a", date: date(2026, 1, 1), sets: sets.reversed()),
            PerformedSession(id: "b", date: date(2026, 1, 8), sets: sets),
        ])
        #expect(found.isEmpty)
    }

    @Test func aSessionEarnsEachKindOnceForItsBestSet() {
        let found = marks([
            session(date(2026, 1, 1), PerformedSet(weightKg: 100, reps: 5)),
            session(
                date(2026, 1, 8), PerformedSet(weightKg: 102.5, reps: 3), PerformedSet(weightKg: 107.5, reps: 1),
                PerformedSet(weightKg: 105, reps: 2)
            ),
        ])
        #expect(found.filter { $0.kind == .heaviestWeight }.map(\.value) == [107.5])
    }

    @Test func warmupsAndEmptySetsNeverCount() {
        let found = marks([
            session(date(2026, 1, 1), PerformedSet(weightKg: 100, reps: 5)),
            session(
                date(2026, 1, 8), PerformedSet(kind: .warmup, weightKg: 200, reps: 5), PerformedSet(weightKg: 300),
                PerformedSet(weightKg: 90, reps: 1)
            ),
        ])
        #expect(found.isEmpty)
    }

    @Test func dropSetsHoldEveryRecordButTheEstimate() {
        let found = marks([
            session(date(2026, 1, 1), PerformedSet(weightKg: 100, reps: 5)),
            session(date(2026, 1, 8), PerformedSet(kind: .dropset, weightKg: 110, reps: 5)),
        ])
        #expect(found.map(\.kind) == [.heaviestWeight, .bestSetVolume, .bestSessionVolume])
    }

    @Test func aBeatenRecordKnowsWhenAndWhetherItWasTheYearsBest() {
        let weights: [(Date, Double)] = [
            (date(2025, 3, 1), 100), (date(2025, 6, 1), 105), (date(2025, 9, 1), 110),
            (date(2026, 2, 1), 115), (date(2026, 5, 1), 120),
        ]
        let found = marks(weights.map { session($0.0, PerformedSet(weightKg: $0.1, reps: 1)) })
            .filter { $0.kind == .heaviestWeight }

        #expect(found.map(\.value) == [105, 110, 115, 120])
        #expect(found.map(\.standing) == [.beaten, .bestOfYear, .beaten, .current])
        #expect(found.map(\.beatenOn) == [date(2025, 9, 1), date(2026, 2, 1), date(2026, 5, 1), nil])
    }

    @Test func theOrderSessionsArriveInDoesNotMatter() {
        let weights: [Double] = [100, 105, 102.5, 110]
        let sessions = weights.indices.map { index in
            session(date(2026, 1, 1 + index), PerformedSet(weightKg: weights[index], reps: 5))
        }
        let found = marks(sessions)
        #expect(found == marks(sessions.reversed()))
        #expect(found.map(\.date) == found.map(\.date).sorted())
    }

    @Test func eachStyleEarnsItsOwnRecords() {
        func kinds(_ style: ExerciseStyle, _ first: PerformedSet, _ second: PerformedSet) -> [RecordKind] {
            marks([session(date(2026, 1, 1), first), session(date(2026, 1, 8), second)], style).map(\.kind)
        }

        #expect(kinds(.reps, PerformedSet(reps: 10), PerformedSet(reps: 12)) == [.mostReps, .mostSessionReps])
        // Less help on an assisted exercise is not a weight record, as Hevy points out.
        #expect(kinds(.reps, PerformedSet(weightKg: 20, reps: 10), PerformedSet(weightKg: 30, reps: 10)) == [])
        #expect(kinds(.duration, PerformedSet(seconds: 60), PerformedSet(seconds: 90)) == [.longestTime])

        let hold = (PerformedSet(weightKg: 10, seconds: 60), PerformedSet(weightKg: 20, seconds: 90))
        #expect(kinds(.weightAndDuration, hold.0, hold.1) == [.heaviestWeight, .longestTime])
        let run = (PerformedSet(distanceMeters: 5_000, seconds: 1_500), PerformedSet(distanceMeters: 6_000, seconds: 1_400))
        #expect(kinds(.distanceAndDuration, run.0, run.1) == [.longestDistance])
        let carry = (PerformedSet(weightKg: 40, distanceMeters: 20), PerformedSet(weightKg: 50, distanceMeters: 30))
        #expect(kinds(.weightAndDistance, carry.0, carry.1) == [.heaviestWeight, .longestDistance])
    }

    @Test func weightedBodyweightCountsRepsUntilWeightIsAdded() {
        let plain = [
            session(date(2026, 1, 1), PerformedSet(reps: 8)),
            session(date(2026, 1, 8), PerformedSet(reps: 10)),
        ]
        #expect(marks(plain, .weightedBodyweight).map(\.kind) == [.mostReps, .mostSessionReps])

        let weighted = plain + [
            session(date(2026, 1, 15), PerformedSet(weightKg: 10, reps: 5)),
            session(date(2026, 1, 22), PerformedSet(weightKg: 15, reps: 5)),
        ]
        #expect(marks(weighted, .weightedBodyweight).map(\.kind) == [.heaviestWeight, .bestSetVolume])
    }
}
