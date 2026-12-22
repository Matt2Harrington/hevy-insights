import Engine
import Foundation

/// A made-up lift history. Demo mode and the tests run the real Engine over these.
public struct DemoLift: Sendable, Identifiable {
    public let name: String
    public let sessions: [LiftSession]

    public var id: String { name }
}

public enum DemoLifts {
    /// Every demo lift, with dates laid out backwards from `now`.
    public static func all(now: Date) -> [DemoLift] {
        [stalledBench(now: now), progressingSquat(now: now), thinBaselineDeadlift(now: now), newOverheadPress(now: now)]
    }

    /// Climbed for three months, then five weeks at the same top set.
    public static func stalledBench(now: Date) -> DemoLift {
        let climbing: [(Int, Double, Int)] = [
            (119, 90, 5), (112, 90, 6), (105, 92.5, 5), (98, 92.5, 6), (91, 95, 5), (84, 95, 6),
            (77, 97.5, 5), (70, 97.5, 5), (63, 97.5, 6), (56, 100, 4), (49, 100, 5), (42, 100, 5),
        ]
        let flat: [(Int, Double, Int)] = [(33, 100, 5), (26, 100, 5), (19, 100, 4), (12, 100, 5), (5, 100, 5)]
        return lift("Bench Press (Barbell)", now: now, topSets: climbing + flat, warmupKg: 60)
    }

    /// Adding weight or reps most weeks, twice a week lately.
    public static func progressingSquat(now: Date) -> DemoLift {
        let topSets: [(Int, Double, Int)] = [
            (110, 120, 5), (96, 122.5, 5), (82, 125, 5), (68, 127.5, 5), (54, 130, 5), (40, 132.5, 5),
            (32, 135, 5), (29, 135, 5), (25, 137.5, 4), (22, 137.5, 5), (18, 140, 4), (15, 140, 5),
            (11, 142.5, 4), (8, 142.5, 5), (4, 145, 4), (1, 145, 5),
        ]
        return lift("Squat (Barbell)", now: now, topSets: topSets, warmupKg: 80)
    }

    /// Flat lately, but with only two earlier sessions to compare against.
    public static func thinBaselineDeadlift(now: Date) -> DemoLift {
        let topSets: [(Int, Double, Int)] = [
            (60, 160, 5), (46, 160, 5),
            (30, 160, 5), (23, 160, 4), (16, 160, 5), (9, 160, 5),
        ]
        return lift("Deadlift (Barbell)", now: now, topSets: topSets, warmupKg: 100)
    }

    /// Started three weeks ago: too new to say anything.
    public static func newOverheadPress(now: Date) -> DemoLift {
        let topSets: [(Int, Double, Int)] = [(20, 50, 6), (13, 50, 7), (6, 52.5, 5)]
        return lift("Overhead Press (Barbell)", now: now, topSets: topSets, warmupKg: 30)
    }

    /// The same lifts from about a year and a half ago up to five months ago, before the stretch
    /// `all` covers. Old enough that no rule about recent training looks at them; they are there
    /// so the medal case has more than one year in it.
    public static func earlier(now: Date) -> [DemoLift] {
        [
            lift(
                "Bench Press (Barbell)", now: now,
                topSets: [
                    (520, 60, 5), (492, 65, 5), (464, 67.5, 6), (430, 72.5, 5), (395, 75, 5), (360, 77.5, 5),
                    (325, 80, 5), (290, 80, 6), (250, 82.5, 5), (215, 85, 5), (180, 87.5, 5),
                ],
                warmupKg: 40
            ),
            lift(
                "Squat (Barbell)", now: now,
                topSets: [
                    (515, 70, 5), (480, 80, 5), (445, 87.5, 5), (405, 95, 5), (370, 100, 4), (330, 102.5, 5),
                    (285, 107.5, 5), (240, 112.5, 5), (195, 117.5, 5),
                ],
                warmupKg: 50
            ),
            lift(
                "Deadlift (Barbell)", now: now,
                topSets: [
                    (510, 90, 5), (470, 100, 5), (420, 115, 5), (365, 125, 5), (310, 135, 5), (255, 145, 5), (200, 150, 5),
                ],
                warmupKg: 60
            ),
        ]
    }

    /// Each entry is (days before `now`, top-set weight, top-set reps). Every session gets a
    /// warmup and two lighter back-off sets around the top set.
    private static func lift(
        _ name: String, now: Date, topSets: [(daysAgo: Int, weightKg: Double, reps: Int)], warmupKg: Double
    ) -> DemoLift {
        DemoLift(
            name: name,
            sessions: topSets.map { top in
                LiftSession(
                    date: now.addingTimeInterval(-Double(top.daysAgo) * 86_400),
                    sets: [
                        LiftSet(kind: .warmup, weightKg: warmupKg, reps: 10),
                        LiftSet(weightKg: top.weightKg, reps: top.reps),
                        LiftSet(weightKg: top.weightKg * 0.9, reps: top.reps),
                        LiftSet(weightKg: top.weightKg * 0.9, reps: top.reps),
                    ]
                )
            }
        )
    }
}
