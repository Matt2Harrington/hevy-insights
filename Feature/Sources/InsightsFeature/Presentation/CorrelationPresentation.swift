import Engine
import SwiftUI

/// Wording for what moves together. Always "after" or "with", never "because of".
@MainActor
struct CorrelationPresentation {
    let finding: CorrelationFinding

    init(_ finding: CorrelationFinding) {
        self.finding = finding
    }

    /// "Sleep and strength"
    var title: LocalizedStringResource {
        "\(String(localized: finding.factor.name)) and \(String(localized: finding.outcome.nameInText))"
    }

    var status: StatusStyle {
        switch finding.verdict {
        case .pattern: StatusStyle(symbol: "chart.dots.scatter", tint: Theme.accent)
        case .noClearPattern: StatusStyle(symbol: "minus.circle.fill", tint: Theme.label)
        case .notEnoughData: .unknown
        }
    }

    /// The finding in a few words, for a row.
    var summary: LocalizedStringResource {
        switch finding.verdict {
        case .pattern: isPositive ? "Higher \(more)" : "Lower \(more)"
        case .noClearPattern: "No clear pattern"
        case .notEnoughData(let needed): "\(finding.points.count) of \(needed) days needed"
        }
    }

    /// The finding as a sentence that names the result, for the top of its own screen.
    var headline: LocalizedStringResource {
        switch finding.verdict {
        case .pattern:
            let result = String(localized: finding.outcome.name)
            return isPositive ? "\(result) tends to be higher \(more)" : "\(result) tends to be lower \(more)"
        case .noClearPattern: return "No clear pattern"
        case .notEnoughData: return "Not enough data"
        }
    }

    var explanation: LocalizedStringResource {
        switch finding.verdict {
        case .pattern(.low):
            "This could still be chance. Many pairs are compared here, and one or two this strong can turn up by luck."
        case .pattern:
            "This stands out even after allowing for how many pairs are compared. It does not show that one causes the other."
        case .noClearPattern:
            "What there is could easily be chance, or the two only drifted the same way over the weeks."
        case .notEnoughData(let needed):
            "\(finding.points.count) days have both measurements so far. \(needed) are needed before they are compared."
        }
    }

    /// The coefficient with its sign: "+0.42".
    var coefficient: String? {
        finding.coefficient.map {
            $0.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
        }
    }

    /// The two groups of days the average is given for.
    func groups(_ split: CorrelationFinding.Split) -> (above: LocalizedStringResource, rest: LocalizedStringResource) {
        // Most days are rest days, so the middle day has no sets at all.
        if finding.factor == .sets, split.middle == 0 { return ("Training days", "Rest days") }
        let middle = finding.factor.formatted(split.middle)
        return ("Over \(middle)", "\(middle) or less")
    }

    private var isPositive: Bool { (finding.coefficient ?? 0) > 0 }

    private var more: String { String(localized: finding.factor.more) }
}

extension CorrelationFinding.Outcome {
    var name: LocalizedStringResource {
        switch self {
        case .strength: "Strength"
        case .volume: "Volume"
        case .sleep: "Sleep"
        case .hrv: "HRV"
        }
    }

    /// The name in the middle of a sentence.
    var nameInText: LocalizedStringResource {
        switch self {
        case .strength: "strength"
        case .volume: "volume"
        case .sleep: "sleep"
        case .hrv: "HRV"
        }
    }

    /// What the number is, under the list and over the chart.
    var description: LocalizedStringResource {
        switch self {
        case .strength: "Estimated 1RM on a training day, against each lift's 3 sessions before."
        case .volume: "Weight × reps on a training day, against each lift's 3 sessions before."
        case .sleep: "Hours asleep the night after."
        case .hrv: "Heart rate variability on the day."
        }
    }

    @MainActor
    func formatted(_ value: Double) -> String {
        switch self {
        case .strength, .volume: Format.percentChange(value)
        case .sleep: DailyCallResult.Input.sleep.formatted(value)
        case .hrv: DailyCallResult.Input.hrv.formatted(value)
        }
    }

    @MainActor
    func axisLabel(_ value: Double) -> String {
        switch self {
        case .strength, .volume:
            value.formatted(.percent.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)))
        case .sleep: DailyCallResult.Input.sleep.axisLabel(value)
        case .hrv: DailyCallResult.Input.hrv.axisLabel(value)
        }
    }
}

extension CorrelationFinding.Factor {
    var name: LocalizedStringResource {
        switch self {
        case .sleep: "Sleep"
        case .hrv: "HRV"
        case .restingHeartRate: "Resting HR"
        case .energy: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .sets: "Sets"
        }
    }

    /// The name in the middle of a sentence.
    var nameInText: LocalizedStringResource {
        switch self {
        case .sleep: "sleep"
        case .hrv: "HRV"
        case .restingHeartRate: "resting heart rate"
        case .energy: "calories"
        case .protein: "protein"
        case .carbs: "carbs"
        case .sets: "sets"
        }
    }

    /// Which day the measurement is from, next to its name.
    var timing: LocalizedStringResource {
        switch self {
        case .sleep: "night before"
        case .hrv, .restingHeartRate: "same day"
        case .energy, .protein, .carbs, .sets: "day before"
        }
    }

    /// Finishes "Higher ..." and "Lower ...".
    var more: LocalizedStringResource {
        switch self {
        case .sleep: "after more sleep"
        case .hrv: "on days with higher HRV"
        case .restingHeartRate: "on days with a higher resting heart rate"
        case .energy: "after eating more calories"
        case .protein: "after eating more protein"
        case .carbs: "after eating more carbs"
        case .sets: "after more sets"
        }
    }

    @MainActor
    func formatted(_ value: Double) -> String {
        switch self {
        case .sleep: DailyCallResult.Input.sleep.formatted(value)
        case .hrv: DailyCallResult.Input.hrv.formatted(value)
        case .restingHeartRate: DailyCallResult.Input.restingHeartRate.formatted(value)
        case .energy: Format.energy(value)
        case .protein, .carbs: Format.grams(value)
        case .sets: Format.inflected("^[\(Int(value.rounded())) set](inflect: true)")
        }
    }

    @MainActor
    func axisLabel(_ value: Double) -> String {
        switch self {
        case .sleep: DailyCallResult.Input.sleep.axisLabel(value)
        case .hrv: DailyCallResult.Input.hrv.axisLabel(value)
        case .restingHeartRate: DailyCallResult.Input.restingHeartRate.axisLabel(value)
        case .energy: Format.energy(value)
        case .protein, .carbs: Format.grams(value)
        case .sets: ChartAxis.plain(value)
        }
    }
}
