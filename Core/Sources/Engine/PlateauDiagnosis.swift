import Foundation

/// One explanation tested against a stalled lift's data.
///
/// A finding that holds is a pattern consistent with the stall. It is never proof of a cause,
/// and the app must word it as "most likely".
public struct Finding: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable, CaseIterable {
        /// The lift is trained once a week or less, or with long gaps.
        case frequency
        /// The same top set has been repeated without change.
        case staleStimulus
        /// Less was eaten during the stall than before it, or protein was low for body weight.
        case nutrition
    }

    public enum Verdict: Sendable, Equatable { case holds, doesNotHold, notEnoughData }

    public enum Evidence: Sendable, Equatable {
        case frequency(sessions: Int, sessionsPerWeek: Double, longestGapDays: Int)
        case staleStimulus(weightKg: Double, sessionsAtWeight: Int, sessions: Int, lowestReps: Int, highestReps: Int)
        /// Daily averages over the counted days of the stall window. `earlierEnergyKcal` is the
        /// same average for the weeks before it. A value is nil when it could not be worked out.
        case nutrition(
            daysLogged: Int, energyKcal: Double?, earlierEnergyKcal: Double?, energyIsLower: Bool,
            proteinPerKg: Double?, proteinIsLow: Bool
        )
    }

    public let kind: Kind
    public let verdict: Verdict
    /// Nil when there was not enough data to test the explanation.
    public let evidence: Evidence?
    public let confidence: Confidence?

    public var id: Kind { kind }
}

/// Tests a fixed list of explanations against a stalled lift and ranks the ones that hold.
///
/// Two checks need only the lift's own history. The nutrition check also needs a food log.
/// Recovery, fatigue, exercise order and body weight are not built yet.
///
/// All thresholds are starting defaults to tune against real data.
public struct PlateauDiagnosis: Sendable {
    public struct Settings: Sendable, Equatable {
        /// The stall window, in days. Should match the plateau detector's window.
        public var windowDays = 35
        /// At or below this many sessions a week, frequency holds.
        public var lowFrequencyPerWeek = 1.0
        /// A gap this long between sessions also makes frequency hold.
        public var longGapDays = 14
        /// Share of sessions that must repeat the same top-set weight for a stale stimulus.
        public var repeatedShare = 0.75
        /// The repeated sets may differ by at most this many reps.
        public var repsTolerance = 1
        /// How far back, before the window, eating is compared with. In days.
        public var earlierNutritionDays = 35
        /// Counted food-log days needed in the window, and in the period before it.
        public var minimumNutritionDays = 14
        /// Counted days in the window from which the nutrition check is given medium confidence.
        public var wellLoggedNutritionDays = 28

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// Findings ranked for display: those that hold first, most confident first.
    ///
    /// - Parameters:
    ///   - nutrition: The food log, one entry per day. Empty when there is none.
    ///   - bodyWeightKg: Used only to express protein per kg of body weight.
    public func diagnose(
        sessions: [LiftSession], now: Date, nutrition: [DailyNutrition] = [], bodyWeightKg: Double? = nil,
        calendar: Calendar = .current
    ) -> [Finding] {
        let windowStart = now.addingTimeInterval(-Double(settings.windowDays) * 86_400)
        let window = OneRepMax.trend(of: sessions).filter { $0.date > windowStart && $0.date <= now }

        let findings = [
            frequency(window), staleStimulus(window),
            self.nutrition(nutrition, bodyWeightKg: bodyWeightKg, now: now, calendar: calendar),
        ]
        func rank(_ finding: Finding) -> Int {
            switch finding.verdict {
            case .holds: 0
            case .doesNotHold: 1
            case .notEnoughData: 2
            }
        }
        return findings.enumerated().sorted { a, b in
            if rank(a.element) != rank(b.element) { return rank(a.element) < rank(b.element) }
            let (ca, cb) = (a.element.confidence ?? .low, b.element.confidence ?? .low)
            if ca != cb { return ca > cb }
            return a.offset < b.offset
        }.map(\.element)
    }

    private func frequency(_ window: [TrendPoint]) -> Finding {
        guard window.count >= 2 else {
            return Finding(kind: .frequency, verdict: .notEnoughData, evidence: nil, confidence: nil)
        }
        let perWeek = Double(window.count) / (Double(settings.windowDays) / 7)
        let longestGap = zip(window, window.dropFirst())
            .map { Int(($1.date.timeIntervalSince($0.date) / 86_400).rounded()) }
            .max() ?? 0
        let holds = perWeek <= settings.lowFrequencyPerWeek || longestGap >= settings.longGapDays
        return Finding(
            kind: .frequency,
            verdict: holds ? .holds : .doesNotHold,
            evidence: .frequency(sessions: window.count, sessionsPerWeek: perWeek, longestGapDays: longestGap),
            // How often a lift is trained is a plain fact; that it explains the stall is not.
            confidence: window.count >= 4 ? .medium : .low
        )
    }

    private func staleStimulus(_ window: [TrendPoint]) -> Finding {
        guard window.count >= 4 else {
            return Finding(kind: .staleStimulus, verdict: .notEnoughData, evidence: nil, confidence: nil)
        }
        // The top-set weight used most often, to the nearest 10 g.
        let byWeight = Dictionary(grouping: window) { ($0.estimate.weightKg * 100).rounded() }
        let repeated = byWeight.values.max { a, b in
            a.count != b.count ? a.count < b.count : a[0].estimate.weightKg < b[0].estimate.weightKg
        }!
        let reps = repeated.map(\.estimate.reps)
        let (lowest, highest) = (reps.min()!, reps.max()!)
        let share = Double(repeated.count) / Double(window.count)
        let holds = share >= settings.repeatedShare && highest - lowest <= settings.repsTolerance

        let confidence: Confidence =
            if window.count >= 5 && repeated.count == window.count { .high } else if window.count >= 5 { .medium } else { .low }
        return Finding(
            kind: .staleStimulus,
            verdict: holds ? .holds : .doesNotHold,
            evidence: .staleStimulus(
                weightKg: repeated[0].estimate.weightKg, sessionsAtWeight: repeated.count, sessions: window.count,
                lowestReps: lowest, highestReps: highest
            ),
            confidence: confidence
        )
    }

    /// Holds when less was eaten over the stall window than in the weeks before it, or when
    /// protein over the window was low for the person's body weight. A food log is an estimate
    /// and this is a correlation, so confidence never goes above medium.
    private func nutrition(_ log: [DailyNutrition], bodyWeightKg: Double?, now: Date, calendar: Calendar) -> Finding {
        let rules = NutritionAnalysis()
        // Today is left out: the day is not over, so its log is not complete.
        let today = calendar.startOfDay(for: now)
        let windowStart = today.addingTimeInterval(-Double(settings.windowDays) * 86_400)
        let earlierStart = windowStart.addingTimeInterval(-Double(settings.earlierNutritionDays) * 86_400)
        let counted = rules.countedDays(log)
        let window = counted.filter { $0.date >= windowStart && $0.date < today }
        let earlier = counted.filter { $0.date >= earlierStart && $0.date < windowStart }

        func mean(_ days: [DailyNutrition], _ value: KeyPath<DailyNutrition, Double?>) -> Double? {
            let values = days.compactMap { $0[keyPath: value] }
            return values.count >= settings.minimumNutritionDays ? Baseline(of: values)?.mean : nil
        }
        let energy = mean(window, \.energyKcal)
        let earlierEnergy = mean(earlier, \.energyKcal)
        let proteinPerKg: Double? =
            if let grams = mean(window, \.proteinG), let weight = bodyWeightKg, weight > 0 { grams / weight } else { nil }

        let energyChange: Double? =
            if let energy, let earlierEnergy, earlierEnergy > 0 { energy / earlierEnergy - 1 } else { nil }
        // Neither comparison can be made: nothing was tested.
        guard energyChange != nil || proteinPerKg != nil else {
            return Finding(kind: .nutrition, verdict: .notEnoughData, evidence: nil, confidence: nil)
        }
        let energyIsLower = energyChange.map { rules.lean(for: $0) == .below } ?? false
        let proteinIsLow = proteinPerKg.map { rules.proteinLevel(perKg: $0) == .low } ?? false
        return Finding(
            kind: .nutrition,
            verdict: energyIsLower || proteinIsLow ? .holds : .doesNotHold,
            evidence: .nutrition(
                daysLogged: window.count, energyKcal: energy, earlierEnergyKcal: energyChange == nil ? nil : earlierEnergy,
                energyIsLower: energyIsLower, proteinPerKg: proteinPerKg, proteinIsLow: proteinIsLow
            ),
            confidence: window.count >= settings.wellLoggedNutritionDays ? .medium : .low
        )
    }
}
