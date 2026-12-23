import Engine
import Foundation

/// Made-up recovery data and a made-up plan for today, for demo mode and tests.
public enum DemoDay {
    /// Thirteen weeks of ordinary nights, then one short night with a lower HRV. Nights
    /// before a stronger session run longer, and HRV follows sleep a little, so there are
    /// patterns for the app to find.
    public static func health(now: Date) -> (lastNight: DailyHealth, history: [DailyHealth]) {
        let calendar = Calendar.current
        let strength = Dictionary(
            uniqueKeysWithValues: TrainingDay.all(from: DemoLifts.all(now: now).map(\.sessions), calendar: calendar)
                .compactMap { day in day.strength.map { (day.date, $0) } }
        )
        // Repeating offsets give a believable spread without any randomness.
        let sleepOffsets = [0.5, -0.8, 0.2, 1.0, -0.4, -0.9, 0.7, 0.0, -0.6, 0.9]
        let hrvOffsets = [4.0, -6, 2, 7, -3, -5, 6, 0, -4, 3, 5, -2]
        let heartOffsets = [1.0, -2, 0, 2, -1, 1, -1]
        let history = (1...90).map { daysAgo in
            let date = now.addingTimeInterval(-Double(daysAgo) * 86_400)
            var sleep = 7.4 + sleepOffsets[daysAgo % sleepOffsets.count]
            if let strength = strength[calendar.startOfDay(for: date)] {
                // Up to an hour either way between a weak session and a strong one.
                sleep = 7.4 + sleepOffsets[daysAgo % sleepOffsets.count] * 0.65 + min(max((strength - 0.014) * 28, -1), 1)
            }
            return DailyHealth(
                date: date,
                sleepHours: sleep,
                hrvSDNN: 62 + hrvOffsets[daysAgo % hrvOffsets.count] + (sleep - 7.4) * 2,
                restingHR: 54 + heartOffsets[daysAgo % heartOffsets.count]
            )
        }
        let lastNight = DailyHealth(date: now, sleepHours: 5.9, hrvSDNN: 55, restingHR: 55)
        return (lastNight, history)
    }

    /// A made-up body weight, used to express protein per kg.
    public static let bodyWeightKg = 82.0

    /// Weighed twice a week or so, and about steady: 82.6 kg ten weeks ago and 82 kg now.
    public static func bodyWeights(now: Date) -> [DailyBodyWeight] {
        let offsets = [0.3, -0.2, 0.1, -0.3, 0.2]
        return stride(from: 0, through: 70, by: 3).enumerated().map { number, daysAgo in
            DailyBodyWeight(
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                weightKg: bodyWeightKg + Double(daysAgo) / 70 * 0.6 + offsets[number % offsets.count]
            )
        }
    }

    /// Ten weeks of a food log that tails off: full meals while the lifts were improving,
    /// less through the five weeks of the stall, and less again in the last week. About one
    /// day in nine was not logged. Today is partly logged, as a real day would be by midday.
    public static func nutrition(now: Date) -> [DailyNutrition] {
        // Repeating offsets give a believable spread without any randomness.
        let energyOffsets = [120.0, -180, 60, 210, -90, -150, 170, 0, -110, 140, -40]
        let proteinOffsets = [8.0, -12, 4, 10, -6, -9, 11, 0, -5, 7]
        let earlier = (36...70).map { (daysAgo: $0, energy: 2_750.0, protein: 150.0) }
        let stall = (8...35).map { (daysAgo: $0, energy: 2_500.0, protein: 120.0) }
        let lastWeek = (1...7).map { (daysAgo: $0, energy: 2_150.0, protein: 95.0) }
        let logged = (earlier + stall + lastWeek).filter { $0.daysAgo % 9 != 4 }.map { day in
            let energy = day.energy + energyOffsets[day.daysAgo % energyOffsets.count]
            let protein = day.protein + proteinOffsets[day.daysAgo % proteinOffsets.count]
            // Fat supplies about 30% of the energy; carbohydrate makes up the rest.
            let fat = (energy * 0.30 / 9).rounded()
            let carbs = ((energy - protein * 4 - fat * 9) / 4).rounded()
            return DailyNutrition(
                date: now.addingTimeInterval(-Double(day.daysAgo) * 86_400),
                energyKcal: energy, proteinG: protein, carbsG: carbs, fatG: fat
            )
        }
        return logged + [DailyNutrition(date: now, energyKcal: 640, proteinG: 32, carbsG: 78, fatG: 21)]
    }

    /// How many weeks of training the load is judged over.
    public static let loadWeeks = 12

    /// Every logged session of the lifts in today's plan.
    public static func plannedLiftSessions(now: Date) -> [LiftSession] {
        let planned = Set(plan.exercises.map(\.name))
        return DemoLifts.all(now: now).filter { planned.contains($0.name) }.flatMap(\.sessions)
    }

    /// Weekly working sets for the lifts in today's plan, oldest first, ending with the last 7 days.
    public static func loadHistory(now: Date) -> [WeekVolume] {
        TrainingVolume.weekly(of: plannedLiftSessions(now: now), now: now, weeks: loadWeeks)
    }

    /// The last 7 days of those lifts against a usual week.
    public static func load(now: Date) -> TrainingLoad? {
        TrainingVolume.load(from: loadHistory(now: now))
    }

    public struct PlannedExercise: Sendable, Identifiable {
        public let name: String
        public let sets: Int
        public let reps: Int
        public let weightKg: Double

        public var id: String { name }
    }

    public struct Plan: Sendable {
        public let title: String
        public let exercises: [PlannedExercise]
    }

    public static let plan = Plan(
        title: "Push Day",
        exercises: [
            PlannedExercise(name: "Bench Press (Barbell)", sets: 3, reps: 5, weightKg: 100),
            PlannedExercise(name: "Overhead Press (Barbell)", sets: 3, reps: 6, weightKg: 52.5),
            PlannedExercise(name: "Incline Bench Press (Dumbbell)", sets: 3, reps: 10, weightKg: 30),
            PlannedExercise(name: "Triceps Pushdown", sets: 3, reps: 12, weightKg: 32.5),
        ]
    )
}
