import Foundation

/// What was eaten on one day, as logged. A value is nil when that nutrient was not logged.
public struct DailyNutrition: Sendable, Equatable {
    public let date: Date
    public var energyKcal: Double?
    public var proteinG: Double?
    public var carbsG: Double?
    public var fatG: Double?

    public init(date: Date, energyKcal: Double? = nil, proteinG: Double? = nil, carbsG: Double? = nil, fatG: Double? = nil) {
        self.date = date
        self.energyKcal = energyKcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
    }
}

public enum Nutrient: Sendable, Equatable, Hashable, CaseIterable {
    case energy, protein, carbs, fat

    var value: KeyPath<DailyNutrition, Double?> & Sendable {
        switch self {
        case .energy: \.energyKcal
        case .protein: \.proteinG
        case .carbs: \.carbsG
        case .fat: \.fatG
        }
    }
}

/// The last week of eating against the person's own usual, and protein against body weight.
///
/// A food log is an estimate, and a day is only as complete as the person made it. Nothing here
/// is a prescription: the comparisons are with the person's own earlier intake, and the protein
/// levels are the range commonly suggested for strength training, shown for context.
public struct NutritionSummary: Sendable, Equatable {
    public enum Lean: Sendable, Equatable { case below, inLine, above }

    public struct Point: Sendable, Equatable {
        public let date: Date
        public let value: Double
    }

    /// One nutrient over the days shown, with the recent average set against the usual.
    public struct Trend: Sendable, Equatable, Identifiable {
        public let nutrient: Nutrient
        /// Every counted day in the recent and usual periods, oldest first.
        public let days: [Point]
        /// Average of the counted days in the recent period. Nil when too few were logged.
        public let recent: Double?
        /// The counted days of the period before. Nil when too few were logged.
        public let usual: Baseline?
        /// Relative change of the recent average on the usual. -0.1 is 10% less.
        public let change: Double?
        public let lean: Lean?

        public var id: Nutrient { nutrient }
    }

    public enum ProteinLevel: Sendable, Equatable {
        /// Below the level where strength-training research starts to report it as low.
        case low
        /// Between low and the commonly suggested amount.
        case moderate
        /// At or above the commonly suggested amount.
        case suggested
    }

    public struct Protein: Sendable, Equatable {
        public let gramsPerDay: Double
        public let bodyWeightKg: Double
        public let gramsPerKg: Double
        public let level: ProteinLevel
        /// The commonly suggested amount the level was judged against, in grams per kg.
        public let suggestedPerKg: Double
    }

    /// Each macro's share of the energy the three of them supply. The shares sum to 1.
    public struct Split: Sendable, Equatable {
        public let protein: Double
        public let carbs: Double
        public let fat: Double
    }

    /// Only nutrients with at least one counted day.
    public let trends: [Trend]
    /// The first moment of the recent period. Days from here on are the recent ones.
    public let recentStart: Date
    /// Counted days in the recent period, and how many the period has.
    public let recentDaysLogged: Int
    public let recentDays: Int
    /// How many counted recent days are needed before an average is given.
    public let recentDaysNeeded: Int
    public let usualDays: Int
    /// Nil without a body weight, or with too few recent days of protein.
    public let protein: Protein?
    /// Nil unless all three macros have a recent average.
    public let split: Split?

    public var hasEnoughRecentDays: Bool { recentDaysLogged >= recentDaysNeeded }

    public func trend(for nutrient: Nutrient) -> Trend? {
        trends.first { $0.nutrient == nutrient }
    }
}

/// Turns a food log into a summary. Fixed rules; every threshold is a starting default.
public struct NutritionAnalysis: Sendable {
    public struct Settings: Sendable, Equatable {
        /// The recent period: this many complete days before today.
        public var recentDays = 7
        /// The usual: this many days before the recent period.
        public var usualDays = 28
        /// Counted days needed in the recent period before an average is given.
        public var minimumRecentDays = 4
        /// Counted days needed in the usual period before a usual is given.
        public var minimumUsualDays = 10
        /// A day with less energy than this is taken to be partly logged and is left out.
        public var incompleteDayKcal = 800.0
        /// A recent average this far from the usual, relatively, is called below or above it.
        public var notableChange = 0.10
        /// Protein below this, in grams per kg of body weight a day, is called low.
        public var lowProteinPerKg = 1.2
        /// The amount commonly suggested for strength training. A 2018 meta-analysis of
        /// resistance-training trials (Morton et al., Br J Sports Med) found no further gain
        /// from protein above about 1.6 g per kg a day.
        public var suggestedProteinPerKg = 1.6

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// The days that count: something was logged, and the day does not look partly logged.
    public func countedDays(_ days: [DailyNutrition]) -> [DailyNutrition] {
        days.filter { day in
            if let energy = day.energyKcal { return energy >= settings.incompleteDayKcal }
            return Nutrient.allCases.contains { (day[keyPath: $0.value] ?? 0) > 0 }
        }
    }

    /// Nil when nothing counted was logged in the recent or usual period.
    ///
    /// Today is left out: the day is not over, so its log is not complete.
    public func summarize(
        days: [DailyNutrition], bodyWeightKg: Double?, now: Date, calendar: Calendar = .current
    ) -> NutritionSummary? {
        let today = calendar.startOfDay(for: now)
        guard
            let recentStart = calendar.date(byAdding: .day, value: -settings.recentDays, to: today),
            let usualStart = calendar.date(byAdding: .day, value: -settings.usualDays, to: recentStart)
        else { return nil }

        let counted = countedDays(days).filter { $0.date >= usualStart && $0.date < today }.sorted { $0.date < $1.date }
        guard !counted.isEmpty else { return nil }
        let recent = counted.filter { $0.date >= recentStart }
        let usual = counted.filter { $0.date < recentStart }

        let trends = Nutrient.allCases.compactMap { nutrient -> NutritionSummary.Trend? in
            let points = counted.compactMap { day in
                day[keyPath: nutrient.value].map { NutritionSummary.Point(date: day.date, value: $0) }
            }
            guard !points.isEmpty else { return nil }
            let recentValues = recent.compactMap { $0[keyPath: nutrient.value] }
            let usualValues = usual.compactMap { $0[keyPath: nutrient.value] }
            let average = recentValues.count >= settings.minimumRecentDays ? Baseline(of: recentValues)?.mean : nil
            let baseline = usualValues.count >= settings.minimumUsualDays ? Baseline(of: usualValues) : nil
            let change: Double? =
                if let average, let baseline, baseline.mean > 0 { average / baseline.mean - 1 } else { nil }
            return NutritionSummary.Trend(
                nutrient: nutrient, days: points, recent: average, usual: baseline, change: change,
                lean: change.map(lean(for:))
            )
        }

        func average(_ nutrient: Nutrient) -> Double? { trends.first { $0.nutrient == nutrient }?.recent }

        let protein: NutritionSummary.Protein? =
            if let grams = average(.protein), let weight = bodyWeightKg, weight > 0 {
                NutritionSummary.Protein(
                    gramsPerDay: grams, bodyWeightKg: weight, gramsPerKg: grams / weight,
                    level: proteinLevel(perKg: grams / weight), suggestedPerKg: settings.suggestedProteinPerKg
                )
            } else {
                nil
            }

        // Energy per gram: 4 kcal for protein and carbohydrate, 9 for fat.
        let split: NutritionSummary.Split? =
            if let p = average(.protein), let c = average(.carbs), let f = average(.fat), p * 4 + c * 4 + f * 9 > 0 {
                NutritionSummary.Split(
                    protein: p * 4 / (p * 4 + c * 4 + f * 9),
                    carbs: c * 4 / (p * 4 + c * 4 + f * 9),
                    fat: f * 9 / (p * 4 + c * 4 + f * 9)
                )
            } else {
                nil
            }

        return NutritionSummary(
            trends: trends,
            recentStart: recentStart,
            recentDaysLogged: recent.count,
            recentDays: settings.recentDays,
            recentDaysNeeded: settings.minimumRecentDays,
            usualDays: settings.usualDays,
            protein: protein,
            split: split
        )
    }

    func lean(for change: Double) -> NutritionSummary.Lean {
        if change <= -settings.notableChange { .below } else if change >= settings.notableChange { .above } else { .inLine }
    }

    func proteinLevel(perKg: Double) -> NutritionSummary.ProteinLevel {
        if perKg < settings.lowProteinPerKg { .low } else if perKg < settings.suggestedProteinPerKg { .moderate } else { .suggested }
    }
}
