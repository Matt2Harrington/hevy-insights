import Foundation

/// How closely two measurements rise and fall together.
public struct Correlation: Sendable, Equatable {
    /// Spearman's rank correlation, -1 to 1. Ranks are compared instead of the values, so one
    /// extreme day cannot make a pattern by itself.
    public let coefficient: Double
    /// How often a coefficient at least this far from zero would turn up if the two were unrelated.
    public let chance: Double
    public let count: Int

    /// Nil with fewer than 4 pairs, or when either side never changes.
    public init?(_ x: [Double], _ y: [Double]) {
        guard x.count == y.count, x.count >= 4,
            let coefficient = Correlation.pearson(Correlation.ranks(of: x), Correlation.ranks(of: y))
        else { return nil }
        self.coefficient = coefficient
        self.count = x.count
        // Fisher's transformation, with the usual 1.06 allowance for ranks.
        let score = abs(atanh(coefficient)) * (Double(x.count - 3) / 1.06).squareRoot()
        self.chance = erfc(score / 2.0.squareRoot())
    }

    /// Position of each value from smallest to largest. Equal values share their average position.
    static func ranks(of values: [Double]) -> [Double] {
        let order = values.indices.sorted { values[$0] < values[$1] }
        var ranks = [Double](repeating: 0, count: values.count)
        var start = 0
        while start < order.count {
            var end = start
            while end + 1 < order.count, values[order[end + 1]] == values[order[start]] { end += 1 }
            for position in start...end { ranks[order[position]] = Double(start + end) / 2 }
            start = end + 1
        }
        return ranks
    }

    private static func pearson(_ x: [Double], _ y: [Double]) -> Double? {
        guard let a = Baseline(of: x), let b = Baseline(of: y), a.spread > 1e-9, b.spread > 1e-9 else { return nil }
        let products = zip(x, y).reduce(0) { $0 + ($1.0 - a.mean) * ($1.1 - b.mean) }
        return min(max(products / (Double(x.count - 1) * a.spread * b.spread), -1), 1)
    }

    /// What is left of each value once a straight line through time is taken out.
    static func removingDrift(from values: [Double], over dates: [Date]) -> [Double] {
        let times = dates.map { $0.timeIntervalSince(dates[0]) / 86_400 }
        guard let time = Baseline(of: times), let value = Baseline(of: values), time.spread > 1e-9 else { return values }
        let products = zip(times, values).reduce(0) { $0 + ($1.0 - time.mean) * ($1.1 - value.mean) }
        let slope = products / (Double(values.count - 1) * time.spread * time.spread)
        return zip(times, values).map { $1 - value.mean - slope * ($0 - time.mean) }
    }
}

/// One thing a person does or recovers with, set against one result, day by day.
public struct CorrelationFinding: Sendable, Equatable, Identifiable {
    /// The result. Strength and volume are a training day's; sleep and HRV are the night and day after.
    public enum Outcome: Sendable, Hashable, CaseIterable {
        case strength, volume, sleep, hrv
    }

    /// What came before it. Each is taken from the day or night that comes before the result.
    public enum Factor: Sendable, Hashable, CaseIterable {
        case sleep, hrv, restingHeartRate, energy, protein, carbs, sets
    }

    public struct ID: Sendable, Hashable {
        public let outcome: Outcome
        public let factor: Factor

        public init(outcome: Outcome, factor: Factor) {
            self.outcome = outcome
            self.factor = factor
        }
    }

    public enum Verdict: Sendable, Equatable {
        case notEnoughData(needed: Int)
        case noClearPattern
        /// The two move together, or in opposite directions, by more than chance explains.
        case pattern(Confidence)
    }

    public struct Point: Sendable, Equatable, Identifiable {
        /// The day of the result.
        public let date: Date
        public let factor: Double
        public let outcome: Double

        public var id: Date { date }
    }

    /// The average result on days with more of the factor than the middle day, and on the rest.
    public struct Split: Sendable, Equatable {
        /// The middle value of the factor.
        public let middle: Double
        public let above: Double
        public let daysAbove: Int
        public let rest: Double
        public let daysRest: Int
    }

    public let id: ID
    /// Days that have both measurements, oldest first.
    public let points: [Point]
    /// Nil with too few days, or when one side never changes.
    public let coefficient: Double?
    public let split: Split?
    public let verdict: Verdict

    public var outcome: Outcome { id.outcome }
    public var factor: Factor { id.factor }

    public var confidence: Confidence? {
        if case .pattern(let confidence) = verdict { confidence } else { nil }
    }
}

/// Looks for patterns between training, recovery and food.
///
/// Comparing many pairs turns up some by luck, so the pairs are fixed in advance, a pattern has to
/// survive having slow drift removed, and one that would not stand out among all the pairs tested
/// is given low confidence. These are correlations, so confidence never goes above medium.
/// All thresholds are starting defaults to tune against real data.
public struct CorrelationAnalysis: Sendable {
    public struct Settings: Sendable, Equatable {
        /// Days looked back over.
        public var windowDays = 90
        /// Days with both measurements needed before a pair is tested.
        public var minimumDays = 14
        /// A pair whose coefficient would turn up by chance more often than this is not a pattern.
        public var allowedChance = 0.05
        /// The share of medium-confidence patterns that may be flukes, across every pair tested
        /// (the Benjamini-Hochberg procedure).
        public var allowedFlukes = 0.10

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// The pairs that are compared, and no others.
    static let pairs: [(outcome: CorrelationFinding.Outcome, factors: [CorrelationFinding.Factor])] = [
        (.strength, [.sleep, .hrv, .restingHeartRate, .energy, .protein, .carbs]),
        (.volume, [.sleep, .hrv, .restingHeartRate, .energy, .protein, .carbs]),
        (.sleep, [.sets, .energy, .protein, .carbs]),
        (.hrv, [.sleep, .sets, .energy, .protein]),
    ]

    /// One finding for each pair that shares at least one day. For each outcome, patterns come
    /// first, strongest first, then pairs with no clear pattern, then those with too few days.
    ///
    /// - Parameters:
    ///   - health: One entry per day, each holding the night that ended that morning.
    ///   - nutrition: The food log. Today's is not used, since the day is not over.
    public func analyze(
        training: [TrainingDay], health: [DailyHealth], nutrition: [DailyNutrition], now: Date,
        calendar: Calendar = .current
    ) -> [CorrelationFinding] {
        let days = Days(
            training: training, health: health, nutrition: NutritionAnalysis().countedDays(nutrition),
            now: now, windowDays: settings.windowDays, calendar: calendar
        )
        let tested = CorrelationAnalysis.pairs.flatMap { pair in
            pair.factors.map { factor in
                test(.init(outcome: pair.outcome, factor: factor), points: days.points(of: factor, before: pair.outcome))
            }
        }
        let bar = flukeBar(for: tested.compactMap(\.chance))

        let findings = tested.filter { !$0.points.isEmpty }.map { test in
            CorrelationFinding(
                id: test.id, points: test.points, coefficient: test.coefficient, split: test.split,
                verdict: verdict(for: test, bar: bar)
            )
        }
        func rank(_ finding: CorrelationFinding) -> Int {
            switch finding.verdict {
            case .pattern: 0
            case .noClearPattern: 1
            case .notEnoughData: 2
            }
        }
        return CorrelationFinding.Outcome.allCases.flatMap { outcome in
            findings.enumerated().filter { $0.element.outcome == outcome }.sorted { a, b in
                if rank(a.element) != rank(b.element) { return rank(a.element) < rank(b.element) }
                let (sizeA, sizeB) = (abs(a.element.coefficient ?? 0), abs(b.element.coefficient ?? 0))
                return sizeA != sizeB ? sizeA > sizeB : a.offset < b.offset
            }.map(\.element)
        }
    }

    private struct Test {
        let id: CorrelationFinding.ID
        let points: [CorrelationFinding.Point]
        var coefficient: Double?
        /// The larger of the chance as measured and with slow drift removed. Nil when not tested.
        var chance: Double?
        var split: CorrelationFinding.Split?
        /// False when the coefficient, the split and the drift-free coefficient point different ways.
        var agrees = false
    }

    private func test(_ id: CorrelationFinding.ID, points: [CorrelationFinding.Point]) -> Test {
        var test = Test(id: id, points: points)
        guard points.count >= settings.minimumDays else { return test }
        let (factors, outcomes, dates) = (points.map(\.factor), points.map(\.outcome), points.map(\.date))
        guard let measured = Correlation(factors, outcomes) else { return test }
        test.coefficient = measured.coefficient
        test.split = split(points)
        // Two things that both creep up over three months match without being related day to day.
        guard
            let steady = Correlation(
                Correlation.removingDrift(from: factors, over: dates), Correlation.removingDrift(from: outcomes, over: dates)
            )
        else { return test }
        test.chance = max(measured.chance, steady.chance)
        let isPositive = measured.coefficient > 0
        test.agrees =
            (steady.coefficient > 0) == isPositive && test.split.map { ($0.above > $0.rest) == isPositive } == true
        return test
    }

    private func split(_ points: [CorrelationFinding.Point]) -> CorrelationFinding.Split? {
        let sorted = points.map(\.factor).sorted()
        let half = sorted.count / 2
        let middle = sorted.count.isMultiple(of: 2) ? (sorted[half - 1] + sorted[half]) / 2 : sorted[half]
        let above = points.filter { $0.factor > middle }.map(\.outcome)
        let rest = points.filter { $0.factor <= middle }.map(\.outcome)
        guard let high = Baseline(of: above), let low = Baseline(of: rest) else { return nil }
        return .init(middle: middle, above: high.mean, daysAbove: high.count, rest: low.mean, daysRest: low.count)
    }

    private func verdict(for test: Test, bar: Double) -> CorrelationFinding.Verdict {
        guard test.points.count >= settings.minimumDays else { return .notEnoughData(needed: settings.minimumDays) }
        guard let chance = test.chance, test.agrees, chance <= settings.allowedChance else { return .noClearPattern }
        return .pattern(chance <= bar ? .medium : .low)
    }

    /// The chance at or below which a pair still stands out given how many were tested.
    private func flukeBar(for chances: [Double]) -> Double {
        let sorted = chances.sorted()
        return sorted.indices.last { index in
            sorted[index] <= Double(index + 1) / Double(sorted.count) * settings.allowedFlukes
        }.map { sorted[$0] } ?? 0
    }
}

/// Every measurement by calendar day, with the lookups that line a factor up with a later result.
private struct Days {
    private let training: [Date: TrainingDay]
    private let health: [Date: DailyHealth]
    private let nutrition: [Date: DailyNutrition]
    private let window: [Date]
    /// Days before the first logged workout are unknown, not rest days.
    private let firstTraining: Date?
    private let calendar: Calendar

    init(
        training: [TrainingDay], health: [DailyHealth], nutrition: [DailyNutrition], now: Date, windowDays: Int,
        calendar: Calendar
    ) {
        func byDay<Value>(_ values: [Value], _ date: (Value) -> Date) -> [Date: Value] {
            Dictionary(values.map { (calendar.startOfDay(for: date($0)), $0) }) { _, latest in latest }
        }
        let today = calendar.startOfDay(for: now)
        self.training = byDay(training, \.date)
        self.health = byDay(health, \.date)
        self.nutrition = byDay(nutrition, \.date)
        self.window = (0..<max(windowDays, 0)).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        self.firstTraining = self.training.keys.min()
        self.calendar = calendar
    }

    func points(
        of factor: CorrelationFinding.Factor, before outcome: CorrelationFinding.Outcome
    ) -> [CorrelationFinding.Point] {
        window.compactMap { day in
            guard let result = value(of: outcome, on: day), let cause = value(of: factor, before: day) else { return nil }
            return .init(date: day, factor: cause, outcome: result)
        }
    }

    private func value(of outcome: CorrelationFinding.Outcome, on day: Date) -> Double? {
        switch outcome {
        case .strength: training[day]?.strength
        case .volume: training[day]?.volume
        case .sleep: health[day]?.sleepHours
        case .hrv: health[day]?.hrvSDNN
        }
    }

    /// Recovery is that morning's. Food and sets are the day before's, the last full day.
    private func value(of factor: CorrelationFinding.Factor, before day: Date) -> Double? {
        guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
        switch factor {
        case .sleep: return health[day]?.sleepHours
        case .hrv: return health[day]?.hrvSDNN
        case .restingHeartRate: return health[day]?.restingHR
        case .energy: return nutrition[dayBefore]?.energyKcal
        case .protein: return nutrition[dayBefore]?.proteinG
        case .carbs: return nutrition[dayBefore]?.carbsG
        case .sets:
            guard let firstTraining, dayBefore >= firstTraining else { return nil }
            return Double(training[dayBefore]?.sets ?? 0)
        }
    }
}
