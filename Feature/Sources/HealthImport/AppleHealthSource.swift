import Engine
import HealthKit
import InsightsFeature
import Observation

/// Reads recovery (sleep, heart rate variability, resting heart rate) and food (energy,
/// protein, carbohydrate, fat) from Apple Health and rolls each up into one summary per day.
/// Food reaches Apple Health from whichever app the person logs meals in. Read-only, on
/// device, and nothing leaves this type except the values the local rules consume.
@MainActor
@Observable
public final class AppleHealthSource: RecoverySource, NutritionSource {
    public private(set) var access: RecoveryAccess

    private let store: HKHealthStore?
    private let calendar: Calendar

    private static let sleep = HKCategoryType(.sleepAnalysis)
    private static let variability = HKQuantityType(.heartRateVariabilitySDNN)
    private static let restingHeartRate = HKQuantityType(.restingHeartRate)
    private static let energy = HKQuantityType(.dietaryEnergyConsumed)
    private static let protein = HKQuantityType(.dietaryProtein)
    private static let carbohydrate = HKQuantityType(.dietaryCarbohydrates)
    private static let fat = HKQuantityType(.dietaryFatTotal)
    private static let bodyMass = HKQuantityType(.bodyMass)
    private static let readTypes: Set<HKObjectType> = [
        sleep, variability, restingHeartRate, energy, protein, carbohydrate, fat, bodyMass,
    ]

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
        if HKHealthStore.isHealthDataAvailable() {
            store = HKHealthStore()
            access = .notRequested
        } else {
            store = nil
            access = .unavailable
        }
    }

    /// Works out whether the person has already been asked, without asking again.
    public func restore() async {
        guard let store else { return }
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: Self.readTypes)
        if status == .unnecessary { access = .requested }
    }

    public func requestAccess() async {
        guard let store else { return }
        // Throws only when the request itself is malformed. Declining is not an error, and
        // the system never says whether reading was allowed.
        try? await store.requestAuthorization(toShare: [], read: Self.readTypes)
        access = .requested
    }

    public func dailyHealth(days: Int, endingAt now: Date) async -> [DailyHealth] {
        guard let store, access == .requested, days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }

        async let sleepHours = sleepHours(from: start, to: now, in: store)
        async let variability = dailyAverage(of: Self.variability, unit: .secondUnit(with: .milli), from: start, to: now, in: store)
        async let heartRate = dailyAverage(
            of: Self.restingHeartRate, unit: .count().unitDivided(by: .minute()), from: start, to: now, in: store
        )
        let (sleep, hrv, resting) = await (sleepHours, variability, heartRate)

        return Set(sleep.keys).union(hrv.keys).union(resting.keys).sorted().map { day in
            // Dated at midday so a summary always falls inside its own calendar day.
            DailyHealth(
                date: day.addingTimeInterval(12 * 3_600),
                sleepHours: sleep[day], hrvSDNN: hrv[day], restingHR: resting[day]
            )
        }
    }

    public func dailyNutrition(days: Int, endingAt now: Date) async -> [DailyNutrition] {
        guard let store, access == .requested, days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }

        async let energy = dailyTotal(of: Self.energy, unit: .kilocalorie(), from: start, to: now, in: store)
        async let protein = dailyTotal(of: Self.protein, unit: .gram(), from: start, to: now, in: store)
        async let carbohydrate = dailyTotal(of: Self.carbohydrate, unit: .gram(), from: start, to: now, in: store)
        async let fat = dailyTotal(of: Self.fat, unit: .gram(), from: start, to: now, in: store)
        let (kcal, proteinG, carbsG, fatG) = await (energy, protein, carbohydrate, fat)

        return Set(kcal.keys).union(proteinG.keys).union(carbsG.keys).union(fatG.keys).sorted().map { day in
            DailyNutrition(
                date: day.addingTimeInterval(12 * 3_600),
                energyKcal: kcal[day], proteinG: proteinG[day], carbsG: carbsG[day], fatG: fatG[day]
            )
        }
    }

    /// The most recent body weight in Apple Health, however old.
    public func bodyWeightKg() async -> Double? {
        guard let store, access == .requested else { return nil }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: Self.bodyMass)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        return try? await descriptor.result(for: store).first?.quantity.doubleValue(for: .gramUnit(with: .kilo))
    }

    public func dailyBodyWeight(days: Int, endingAt now: Date) async -> [DailyBodyWeight] {
        guard let store, access == .requested, days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }
        let weights = await dailyAverage(of: Self.bodyMass, unit: .gramUnit(with: .kilo), from: start, to: now, in: store)
        return weights.keys.sorted().map { day in
            DailyBodyWeight(date: day.addingTimeInterval(12 * 3_600), weightKg: weights[day] ?? 0)
        }
    }

    /// Hours asleep, credited to the day the sleep ended on: last night's sleep belongs to today.
    private func sleepHours(from start: Date, to end: Date, in store: HKHealthStore) async -> [Date: Double] {
        // Sleep that ends on the first day may have started the evening before.
        let queryStart = start.addingTimeInterval(-12 * 3_600)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: Self.sleep, predicate: HKQuery.predicateForSamples(withStart: queryStart, end: end))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: store) else { return [:] }

        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        var intervalsByDay: [Date: [DateInterval]] = [:]
        for sample in samples where asleep.contains(sample.value) {
            let day = calendar.startOfDay(for: sample.endDate)
            guard day >= start else { continue }
            intervalsByDay[day, default: []].append(DateInterval(start: sample.startDate, end: sample.endDate))
        }
        // A watch and a phone can both record the same night. Overlapping stretches are
        // merged so the same minutes are not counted twice.
        return intervalsByDay.mapValues { Self.mergedDuration(of: $0) / 3_600 }
    }

    static func mergedDuration(of intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let open = current, interval.start <= open.end {
                current = DateInterval(start: open.start, end: max(open.end, interval.end))
            } else {
                total += current?.duration ?? 0
                current = interval
            }
        }
        return total + (current?.duration ?? 0)
    }

    /// The average of a measurement for each calendar day that has any samples.
    private func dailyAverage(
        of type: HKQuantityType, unit: HKUnit, from start: Date, to end: Date, in store: HKHealthStore
    ) async -> [Date: Double] {
        await daily(of: type, options: .discreteAverage, from: start, to: end, in: store) {
            $0.averageQuantity()?.doubleValue(for: unit)
        }
    }

    /// The total of something eaten for each calendar day that has any entries. Where two
    /// apps logged the same meal, Apple Health counts it once.
    private func dailyTotal(
        of type: HKQuantityType, unit: HKUnit, from start: Date, to end: Date, in store: HKHealthStore
    ) async -> [Date: Double] {
        await daily(of: type, options: .cumulativeSum, from: start, to: end, in: store) {
            $0.sumQuantity()?.doubleValue(for: unit)
        }
    }

    private func daily(
        of type: HKQuantityType, options: HKStatisticsOptions, from start: Date, to end: Date, in store: HKHealthStore,
        value: @escaping (HKStatistics) -> Double?
    ) async -> [Date: Double] {
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
            options: options,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var values: [Date: Double] = [:]
        collection.enumerateStatistics(from: start, to: end) { statistics, _ in
            if let amount = value(statistics) { values[statistics.startDate] = amount }
        }
        return values
    }
}
