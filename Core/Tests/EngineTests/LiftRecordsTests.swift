import Foundation
import Testing

@testable import Engine

struct LiftRecordsTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func session(day: Double, _ sets: [LiftSet]) -> LiftSession {
        LiftSession(date: start.addingTimeInterval(day * 86_400), sets: sets)
    }

    @Test func eachRecordComesFromItsOwnBestSet() {
        let records = LiftRecords(sessions: [
            session(day: 0, [LiftSet(weightKg: 100, reps: 5), LiftSet(weightKg: 60, reps: 20)]),
            session(day: 7, [LiftSet(weightKg: 110, reps: 1)]),
        ])
        #expect(records.heaviest?.weightKg == 110)
        #expect(records.bestEstimate?.estimate.weightKg == 100)
        #expect(records.bestSetVolume?.volumeKg == 1_200)
        #expect(records.bestSessionVolume?.tonnageKg == 1_700)
    }

    @Test func warmupsAndUnloadedSetsNeverSetARecord() {
        let records = LiftRecords(sessions: [
            session(day: 0, [LiftSet(kind: .warmup, weightKg: 200, reps: 5), LiftSet(weightKg: 0, reps: 30)])
        ])
        #expect(records.heaviest == nil)
        #expect(records.bestEstimate == nil)
        #expect(records.bestSetVolume == nil)
        #expect(records.bestSessionVolume == nil)
        #expect(records.byReps.isEmpty)
    }

    @Test func moreRepsWinAtTheSameWeight() {
        let records = LiftRecords(sessions: [
            session(day: 0, [LiftSet(weightKg: 100, reps: 3)]),
            session(day: 7, [LiftSet(weightKg: 100, reps: 5)]),
        ])
        #expect(records.heaviest?.reps == 5)
    }

    @Test func theEarliestSetKeepsATiedRecordWhateverOrderSessionsArriveIn() {
        let earlier = session(day: 0, [LiftSet(weightKg: 100, reps: 5)])
        let later = session(day: 7, [LiftSet(weightKg: 100, reps: 5)])
        let records = LiftRecords(sessions: [later, earlier])
        #expect(records.heaviest?.date == earlier.date)
        #expect(records.bestSetVolume?.date == earlier.date)
        #expect(records.bestSessionVolume?.date == earlier.date)
        #expect(records.byReps.map(\.date) == [earlier.date])
    }

    @Test func setRecordsKeepTheHeaviestWeightForEachRepCountFewestRepsFirst() {
        let records = LiftRecords(sessions: [
            session(day: 0, [LiftSet(weightKg: 80, reps: 8), LiftSet(weightKg: 100, reps: 5)]),
            session(day: 7, [LiftSet(weightKg: 85, reps: 8), LiftSet(kind: .failure, weightKg: 95, reps: 5)]),
        ])
        #expect(records.byReps.map(\.reps) == [5, 8])
        #expect(records.byReps.map(\.weightKg) == [100, 85])
    }

    @Test func aSessionsHeaviestAndBestSetIgnoreWarmups() {
        let volume = TrainingVolume.volume(of: session(day: 0, [
            LiftSet(kind: .warmup, weightKg: 120, reps: 10),
            LiftSet(weightKg: 100, reps: 3),
            LiftSet(weightKg: 80, reps: 8),
        ]))
        #expect(volume.heaviestKg == 100)
        #expect(volume.bestSetKg == 640)
    }
}
