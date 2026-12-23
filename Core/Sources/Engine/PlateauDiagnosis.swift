import Foundation

/// One explanation tested against a stalled lift's data.
///
/// A finding that holds is a pattern consistent with the stall. It is never proof of a cause,
/// and the app must word it as "most likely".
public struct Finding: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable, Equatable, CaseIterable, Codable {
        /// The lift is trained once a week or less, or with long gaps.
        case frequency
        /// The same top set has been repeated without change.
        case staleStimulus
        /// Shorter sleep or lower heart rate variability during the stall than before it.
        case recovery
        /// More sets a week than before the stall, with weaker sessions.
        case fatigue
        /// Done after other exercises for the same muscles.
        case order
        /// Less was eaten during the stall than before it, or protein was low for body weight.
        case nutrition
        /// Body weight came down during the stall.
        case bodyWeight
    }

    public enum Verdict: Sendable, Equatable { case holds, doesNotHold, notEnoughData }

    public enum Evidence: Sendable, Equatable {
        /// `earlierPerWeek` is the same rate for the weeks before the window. Nil when there were
        /// too few sessions then.
        case frequency(sessions: Int, sessionsPerWeek: Double, longestGapDays: Int, earlierPerWeek: Double?)
        case staleStimulus(weightKg: Double, sessionsAtWeight: Int, sessions: Int, lowestReps: Int, highestReps: Int)
        /// Daily averages over the counted days of the stall window. `earlierEnergyKcal` is the
        /// same average for the weeks before it. A value is nil when it could not be worked out.
        case nutrition(
            daysLogged: Int, energyKcal: Double?, earlierEnergyKcal: Double?, energyIsLower: Bool,
            proteinPerKg: Double?, proteinIsLow: Bool
        )
        /// Averages over all nights of the stall window and of the weeks before it. A pair is nil
        /// when either side has too few nights.
        case recovery(sleep: Comparison?, sleepIsLower: Bool, hrv: Comparison?, hrvIsLower: Bool)
        /// Working sets of the lift a week, and the average session's estimated one-rep max.
        case fatigue(weeklySets: Comparison, estimateKg: Comparison)
        /// How many of the window's sessions had the same muscles trained first, and the share
        /// of sessions before the window that did. Nil when there were too few of those.
        case order(sessionsAfterOthers: Int, sessions: Int, earlierShare: Double?)
        case bodyWeight(Comparison)
    }

    /// The same measurement during the stall and before it.
    public struct Comparison: Sendable, Equatable {
        public let during: Double
        public let before: Double

        public init(during: Double, before: Double) {
            self.during = during
            self.before = before
        }

        /// -0.1 is 10% lower than before.
        public var change: Double { before == 0 ? 0 : during / before - 1 }
    }

    public let kind: Kind
    public let verdict: Verdict
    /// Nil when there was not enough data to test the explanation.
    public let evidence: Evidence?
    public let confidence: Confidence?

    public var id: Kind { kind }
}

/// Where a lift came in one workout.
public struct LiftPlacement: Sendable, Equatable {
    public let date: Date
    /// Working sets done earlier in the workout that train the same muscles.
    public let sameMuscleSetsBefore: Int

    public init(date: Date, sameMuscleSetsBefore: Int) {
        self.date = date
        self.sameMuscleSetsBefore = sameMuscleSetsBefore
    }
}

/// One day's body weight.
public struct DailyBodyWeight: Sendable, Equatable {
    public let date: Date
    public let weightKg: Double

    public init(date: Date, weightKg: Double) {
        self.date = date
        self.weightKg = weightKg
    }
}

/// Tests a fixed list of explanations against a stalled lift and ranks the ones that hold.
///
/// Frequency, repetition and fatigue need only the lift's own history. The others also need
/// sleep and heart rate variability, the rest of each workout, a food log or body weights, and
/// say there is not enough data when those are missing.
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
        /// Trained less often than before the window by at least this share counts as a change.
        public var lessOften = 0.25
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
        /// How far back, before the window, frequency, recovery and exercise order are compared
        /// with. In days.
        public var earlierDays = 55
        /// Nights needed in the window, and in the period before it.
        public var minimumNights = 14
        /// This many hours less sleep a night is notable.
        public var shorterSleepHours = 0.5
        /// So is a drop of this share in heart rate variability.
        public var lowerVariability = 0.1
        /// A difference must also be this many times its standard error, so that ordinary
        /// night-to-night swings do not count.
        public var clearDifference = 2.0
        /// Weekly sets up by this share count as more work.
        public var moreWork = 0.2
        /// Average sessions weaker by this share count as falling.
        public var weakerSessions = 0.01
        /// Share of sessions that must come after the same muscles for order to hold.
        public var lateShare = 0.75
        /// Body weight is averaged over this many days at each end of the window.
        public var weighInDays = 14
        /// Weigh-ins needed at each end.
        public var minimumWeighIns = 3
        /// A drop of this share in body weight is notable.
        public var weightLoss = 0.015

        public init() {}
    }

    public var settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// Findings ranked for display: those that hold first, most confident first. A repeated top
    /// set comes after everything else that holds, however confident.
    ///
    /// - Parameters:
    ///   - nutrition: The food log, one entry per day. Empty when there is none.
    ///   - bodyWeightKg: Used only to express protein per kg of body weight.
    ///   - health: Sleep and heart rate variability, one entry per day.
    ///   - placements: Where the lift came in each workout.
    ///   - bodyWeights: One entry per day weighed.
    public func diagnose(
        sessions: [LiftSession], now: Date, nutrition: [DailyNutrition] = [], bodyWeightKg: Double? = nil,
        health: [DailyHealth] = [], placements: [LiftPlacement] = [], bodyWeights: [DailyBodyWeight] = [],
        calendar: Calendar = .current
    ) -> [Finding] {
        let windowStart = now.addingTimeInterval(-Double(settings.windowDays) * 86_400)
        let trend = OneRepMax.trend(of: sessions)
        let window = trend.filter { $0.date > windowStart && $0.date <= now }

        let findings = [
            frequency(window, before: trend.filter { $0.date <= windowStart }, windowStart: windowStart), staleStimulus(window),
            recovery(health, windowStart: windowStart, now: now),
            fatigue(sessions, windowStart: windowStart, now: now),
            order(placements, windowStart: windowStart, now: now),
            self.nutrition(nutrition, bodyWeightKg: bodyWeightKg, now: now, calendar: calendar),
            bodyWeight(bodyWeights, windowStart: windowStart, now: now),
        ]
        func rank(_ finding: Finding) -> Int {
            switch finding.verdict {
            // A repeated top set describes most stalls, so anything else that holds says more.
            case .holds: finding.kind == .staleStimulus ? 1 : 0
            case .doesNotHold: 2
            case .notEnoughData: 3
            }
        }
        return findings.enumerated().sorted { a, b in
            if rank(a.element) != rank(b.element) { return rank(a.element) < rank(b.element) }
            let (ca, cb) = (a.element.confidence ?? .low, b.element.confidence ?? .low)
            if ca != cb { return ca > cb }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// Holds when the lift is trained rarely, or with a long gap. If it was trained just as rarely
    /// before the stall, that alone explains less, so confidence is low.
    ///
    /// - Parameter before: Everything up to the start of the window, oldest first.
    private func frequency(_ window: [TrendPoint], before: [TrendPoint], windowStart: Date) -> Finding {
        guard window.count >= 2 else {
            return Finding(kind: .frequency, verdict: .notEnoughData, evidence: nil, confidence: nil)
        }
        let perWeek = Double(window.count) / (Double(settings.windowDays) / 7)
        func longestGap(_ points: [TrendPoint]) -> Int {
            zip(points, points.dropFirst())
                .map { Int(($1.date.timeIntervalSince($0.date) / 86_400).rounded()) }
                .max() ?? 0
        }
        let gap = longestGap(window)
        let holds = perWeek <= settings.lowFrequencyPerWeek || gap >= settings.longGapDays

        let earlierStart = windowStart.addingTimeInterval(-Double(settings.earlierDays) * 86_400)
        let earlier = before.filter { $0.date > earlierStart }
        let earlierPerWeek: Double? =
            if earlier.count < 3 {
                nil
            } else if earlier.count < before.count {
                Double(earlier.count) / (Double(settings.earlierDays) / 7)
            } else {
                // The lift was new then: counted from its first session, which only starts the clock.
                Double(earlier.count - 1) / (windowStart.timeIntervalSince(earlier[0].date) / (7 * 86_400))
            }
        let isNew = earlierPerWeek.map { rate in
            perWeek <= rate * (1 - settings.lessOften)
                || (gap >= settings.longGapDays && longestGap(earlier) < settings.longGapDays)
        } ?? false
        return Finding(
            kind: .frequency,
            verdict: holds ? .holds : .doesNotHold,
            evidence: .frequency(
                sessions: window.count, sessionsPerWeek: perWeek, longestGapDays: gap, earlierPerWeek: earlierPerWeek
            ),
            // How often a lift is trained is a plain fact; that it explains the stall is not.
            confidence: window.count >= 4 && isNew ? .medium : .low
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

        return Finding(
            kind: .staleStimulus,
            verdict: holds ? .holds : .doesNotHold,
            evidence: .staleStimulus(
                weightKg: repeated[0].estimate.weightKg, sessionsAtWeight: repeated.count, sessions: window.count,
                lowestReps: lowest, highestReps: highest
            ),
            // Never high: a lift that is stuck nearly always repeats its top weight, so this can
            // be the result of the stall as easily as the reason for it.
            confidence: window.count >= 5 ? .medium : .low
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

    private func untested(_ kind: Finding.Kind) -> Finding {
        Finding(kind: kind, verdict: .notEnoughData, evidence: nil, confidence: nil)
    }

    /// Holds when nights during the stall were clearly shorter, or heart rate variability clearly
    /// lower, than in the weeks before it. Every night counts, not only those before the lift:
    /// recovery between sessions happens on the nights in between.
    private func recovery(_ health: [DailyHealth], windowStart: Date, now: Date) -> Finding {
        let earlierStart = windowStart.addingTimeInterval(-Double(settings.earlierDays) * 86_400)
        let window = health.filter { $0.date > windowStart && $0.date <= now }
        let earlier = health.filter { $0.date > earlierStart && $0.date <= windowStart }

        func compare(_ value: KeyPath<DailyHealth, Double?>) -> (values: Finding.Comparison, isClear: Bool, nights: Int)? {
            let (during, before) = (window.compactMap { $0[keyPath: value] }, earlier.compactMap { $0[keyPath: value] })
            guard
                during.count >= settings.minimumNights, before.count >= settings.minimumNights,
                let a = Baseline(of: during), let b = Baseline(of: before)
            else { return nil }
            let error = (a.spread * a.spread / Double(a.count) + b.spread * b.spread / Double(b.count)).squareRoot()
            return (
                Finding.Comparison(during: a.mean, before: b.mean), b.mean - a.mean >= error * settings.clearDifference,
                min(a.count, b.count)
            )
        }
        let sleep = compare(\.sleepHours), hrv = compare(\.hrvSDNN)
        let nights = [sleep?.nights, hrv?.nights].compactMap(\.self)
        guard let fewest = nights.min() else { return untested(.recovery) }

        let sleepIsLower = sleep.map { $0.isClear && $0.values.before - $0.values.during >= settings.shorterSleepHours } ?? false
        let hrvIsLower = hrv.map { $0.isClear && $0.values.change <= -settings.lowerVariability } ?? false
        return Finding(
            kind: .recovery,
            verdict: sleepIsLower || hrvIsLower ? .holds : .doesNotHold,
            evidence: .recovery(sleep: sleep?.values, sleepIsLower: sleepIsLower, hrv: hrv?.values, hrvIsLower: hrvIsLower),
            confidence: fewest >= settings.minimumNights * 2 ? .medium : .low
        )
    }

    /// Holds when the lift got more sets a week than in the same length of time before the stall
    /// and the average session was weaker for it. One without the other is not fatigue: more work
    /// with steady sessions is being handled, and weaker sessions on less work are something else.
    private func fatigue(_ sessions: [LiftSession], windowStart: Date, now: Date) -> Finding {
        let earlierStart = windowStart.addingTimeInterval(-Double(settings.windowDays) * 86_400)
        let window = sessions.filter { $0.date > windowStart && $0.date <= now }
        let earlier = sessions.filter { $0.date > earlierStart && $0.date <= windowStart }
        let weeks = Double(settings.windowDays) / 7

        func weeklySets(_ sessions: [LiftSession]) -> Double {
            Double(TrainingVolume.perSession(of: sessions).reduce(0) { $0 + $1.sets }) / weeks
        }
        let during = OneRepMax.trend(of: window).map(\.estimate.value)
        let before = OneRepMax.trend(of: earlier).map(\.estimate.value)
        guard during.count >= 4, before.count >= 3, let a = Baseline(of: during), let b = Baseline(of: before) else {
            return untested(.fatigue)
        }
        let sets = Finding.Comparison(during: weeklySets(window), before: weeklySets(earlier))
        let estimate = Finding.Comparison(during: a.mean, before: b.mean)
        return Finding(
            kind: .fatigue,
            verdict: sets.change >= settings.moreWork && estimate.change <= -settings.weakerSessions ? .holds : .doesNotHold,
            evidence: .fatigue(weeklySets: sets, estimateKg: estimate),
            confidence: during.count >= 8 && before.count >= 5 ? .medium : .low
        )
    }

    /// Holds when the lift nearly always came after other work for the same muscles. If it already
    /// did while the lift was improving, the order alone explains less, so confidence is low.
    private func order(_ placements: [LiftPlacement], windowStart: Date, now: Date) -> Finding {
        let earlierStart = windowStart.addingTimeInterval(-Double(settings.earlierDays) * 86_400)
        let window = placements.filter { $0.date > windowStart && $0.date <= now }
        let earlier = placements.filter { $0.date > earlierStart && $0.date <= windowStart }
        guard window.count >= 4 else { return untested(.order) }

        func share(_ placements: [LiftPlacement]) -> Double {
            Double(placements.count { $0.sameMuscleSetsBefore > 0 }) / Double(placements.count)
        }
        let earlierShare = earlier.count >= 3 ? share(earlier) : nil
        return Finding(
            kind: .order,
            verdict: share(window) >= settings.lateShare ? .holds : .doesNotHold,
            evidence: .order(
                sessionsAfterOthers: window.count { $0.sameMuscleSetsBefore > 0 }, sessions: window.count, earlierShare: earlierShare
            ),
            confidence: earlierShare.map { $0 < 0.5 } == true ? .medium : .low
        )
    }

    /// Holds when body weight at the end of the stall was clearly below where it started.
    private func bodyWeight(_ weights: [DailyBodyWeight], windowStart: Date, now: Date) -> Finding {
        let length = Double(settings.weighInDays) * 86_400
        let latest = weights.filter { $0.date > now.addingTimeInterval(-length) && $0.date <= now }.map(\.weightKg)
        let start = weights.filter { $0.date > windowStart.addingTimeInterval(-length) && $0.date <= windowStart }.map(\.weightKg)
        guard
            latest.count >= settings.minimumWeighIns, start.count >= settings.minimumWeighIns,
            let a = Baseline(of: latest), let b = Baseline(of: start)
        else { return untested(.bodyWeight) }
        let weight = Finding.Comparison(during: a.mean, before: b.mean)
        return Finding(
            kind: .bodyWeight,
            verdict: weight.change <= -settings.weightLoss ? .holds : .doesNotHold,
            evidence: .bodyWeight(weight),
            confidence: min(latest.count, start.count) >= settings.minimumWeighIns * 2 ? .medium : .low
        )
    }
}
