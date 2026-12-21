import Engine
import HevyKit
import InsightsData
import SwiftUI

// Wording, icons and units for Engine results. Rules decide; this file only phrases.
// A stall is "most likely" explained by something, never caused by it.

enum WeightUnit: String {
    case kilograms, pounds

    /// Hevy reports the account's unit as "kg" or "lbs".
    init(hevy: String?) {
        self = hevy?.lowercased().hasPrefix("lb") == true ? .pounds : .kilograms
    }
}

@MainActor
enum Format {
    /// The unit weights are shown in. Everything is stored and computed in kilograms.
    static var weightUnit = WeightUnit.kilograms

    /// A weight in kilograms, as a number in the display unit. For chart axes.
    static func weightValue(_ kilograms: Double) -> Double {
        weightUnit == .pounds ? kilograms * 2.204_622_6 : kilograms
    }

    static func weight(_ kilograms: Double, places: ClosedRange<Int> = 0...1) -> String {
        Measurement(value: weightValue(kilograms), unit: weightUnit == .pounds ? UnitMass.pounds : UnitMass.kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(places))))
    }

    /// A number already in the display unit, with that unit. For chart axes.
    static func displayWeight(_ value: Double) -> String {
        Measurement(value: value, unit: weightUnit == .pounds ? UnitMass.pounds : UnitMass.kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }

    /// Weight times reps, which runs to thousands: no decimals.
    static func tonnage(_ kilograms: Double) -> String { weight(kilograms, places: 0...0) }

    static func percentChange(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
    }

    /// Text with `^[3 set](inflect: true)` markup, with the plural worked out. Plain
    /// `String(localized:)` leaves the markup in.
    static func inflected(_ value: String.LocalizationValue) -> String {
        String(AttributedString(localized: value).characters)
    }

    static func energy(_ kilocalories: Double) -> String {
        Measurement(value: kilocalories, unit: UnitEnergy.kilocalories)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    static func grams(_ grams: Double) -> String {
        Measurement(value: grams, unit: UnitMass.grams)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    static func decimal(_ value: Double, places: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(places)))
    }
}

/// An icon and its colour. Status is never shown by colour alone: a label always sits beside it.
struct StatusStyle: Equatable {
    let symbol: String
    let tint: Color

    static let good = StatusStyle(symbol: "arrow.up.circle.fill", tint: Theme.good)
    static let caution = StatusStyle(symbol: "exclamationmark.circle.fill", tint: Theme.warning)
    static let steady = StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.neutral)
    static let unknown = StatusStyle(symbol: "questionmark.circle.fill", tint: Theme.neutral)
}

// MARK: Daily call

struct CallPresentation {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let status: StatusStyle

    init(_ call: DailyCallResult.Call?) {
        switch call {
        case .push:
            title = "Push"
            detail = "Recovery looks better than your usual. If the session feels good, add a little."
            status = .good
        case .asPlanned:
            title = "Train as planned"
            detail = "Nothing stands out against your usual. Do the session as written."
            status = .steady
        case .backOff:
            title = "Back off"
            detail = "Your numbers point to doing less than usual. Consider fewer sets or lighter weights today."
            status = .caution
        case nil:
            title = "Not enough data"
            detail = "There is nothing to base a call on yet. Train as you normally would."
            status = .unknown
        }
    }
}

struct DriverPresentation: Identifiable {
    let id: DailyCallResult.Input
    let name: LocalizedStringResource
    let shortName: LocalizedStringResource
    let symbol: String
    let value: String
    let usual: LocalizedStringResource
    /// How last night compares, in words: "1.5 h below your usual".
    let comparison: LocalizedStringResource
    let lean: StatusStyle
    let leanLabel: LocalizedStringResource

    @MainActor
    init(_ driver: DailyCallResult.Driver) {
        id = driver.input
        let difference = driver.value - driver.baseline
        let amount: String
        switch driver.input {
        case .sleep:
            name = "Sleep"
            shortName = "Sleep"
            symbol = "bed.double.fill"
            value = "\(Format.decimal(driver.value)) h"
            usual = "Usual \(Format.decimal(driver.baseline)) h"
            amount = "\(Format.decimal(abs(difference))) h"
        case .hrv:
            name = "Heart rate variability"
            shortName = "HRV"
            symbol = "waveform.path.ecg"
            value = "\(Format.decimal(driver.value, places: 0)) ms"
            usual = "Usual \(Format.decimal(driver.baseline, places: 0)) ms"
            amount = "\(Format.decimal(abs(difference), places: 0)) ms"
        case .restingHeartRate:
            name = "Resting heart rate"
            shortName = "Resting HR"
            symbol = "heart.fill"
            value = "\(Format.decimal(driver.value, places: 0)) bpm"
            usual = "Usual \(Format.decimal(driver.baseline, places: 0)) bpm"
            amount = "\(Format.decimal(abs(difference), places: 0)) bpm"
        case .trainingLoad:
            name = "Training load"
            shortName = "Sets, 7 days"
            symbol = "dumbbell.fill"
            value = Format.decimal(driver.value, places: 0)
            usual = "Usual \(Format.decimal(driver.baseline)) a week"
            amount = "\(Format.decimal(abs(difference))) sets"
        }
        // Rounded to what is shown, so "0.0 h below" never appears.
        let shown = driver.input == .sleep || driver.input == .trainingLoad ? (difference * 10).rounded() / 10 : difference.rounded()
        comparison =
            shown == 0 ? "In line with your usual" : shown < 0 ? "\(amount) below your usual" : "\(amount) above your usual"
        switch driver.lean {
        case .push:
            lean = StatusStyle(symbol: "plus.circle.fill", tint: Theme.good)
            leanLabel = "Leans towards pushing"
        case .neutral:
            lean = StatusStyle(symbol: "minus.circle.fill", tint: Theme.neutral)
            leanLabel = "Close to your usual"
        case .backOff:
            lean = StatusStyle(symbol: "exclamationmark.circle.fill", tint: Theme.warning)
            leanLabel = "Leans towards backing off"
        }
    }
}

extension DailyCallResult.Limitation {
    var note: LocalizedStringResource {
        switch self {
        case .healthHistoryTooShort(let days, let needed):
            "Only \(days) days of health data so far. \(needed) are needed, so this call uses training load alone."
        case .noHealthForToday:
            "No health data for last night, so this call uses training load alone."
        case .noTrainingLoad:
            "Too little training history to know a usual week, so this call uses recovery alone."
        }
    }
}

extension Confidence {
    var label: LocalizedStringResource {
        switch self {
        case .low: "Low confidence"
        case .medium: "Medium confidence"
        case .high: "High confidence"
        }
    }
}

// MARK: Lifts

struct LiftPresentation {
    let headline: LocalizedStringResource
    let evidence: LocalizedStringResource
    let status: StatusStyle
    /// Change in best estimated one-rep max against the weeks before, when it can be measured.
    let change: String?

    @MainActor
    init(_ assessment: PlateauAssessment, windowDays: Int, baselineDays: Int) {
        let weeks = windowDays / 7
        switch assessment.status {
        case .progressing:
            headline = "Progressing"
            status = .good
        case .stalled:
            headline = "No improvement in \(weeks) weeks"
            status = .caution
        case .notEnoughData:
            headline = "Not enough data"
            status = .unknown
        }
        change = assessment.evidence.map { Format.percentChange($0.change) }

        switch assessment.status {
        case .notEnoughData(.tooFewRecentSessions(let found, let needed)):
            evidence = "^[\(found) session](inflect: true) in the last \(weeks) weeks. \(needed) are needed to make a call."
        case .notEnoughData(.noEarlierSessions):
            evidence = "No sessions before the last \(weeks) weeks to compare against."
        case .progressing, .stalled:
            if let numbers = assessment.evidence {
                evidence = """
                    Best estimated 1RM \(Format.weight(numbers.windowBest.value)) over \(numbers.sessionsInWindow) recent sessions, \
                    against \(Format.weight(numbers.baselineBest.value)) in the \(baselineDays / 7) weeks before \
                    (\(Format.percentChange(numbers.change))).
                    """
            } else {
                evidence = ""
            }
        }
    }
}

struct FindingPresentation: Identifiable {
    let id: Finding.Kind
    let title: LocalizedStringResource
    let evidence: LocalizedStringResource
    let suggestion: LocalizedStringResource
    let confidence: Confidence?

    @MainActor
    init(_ finding: Finding) {
        id = finding.kind
        confidence = finding.confidence
        title = Self.title(finding)
        suggestion = Self.suggestion(finding)
        switch finding.evidence {
        case .frequency(let sessions, let perWeek, let gap):
            evidence = "\(sessions) sessions in the last 5 weeks, about \(Format.decimal(perWeek)) a week. Longest gap: \(gap) days."
        case .staleStimulus(let weightKg, let atWeight, let sessions, let low, let high):
            evidence = low == high
                ? "Top set was \(Format.weight(weightKg)) for \(low) reps in \(atWeight) of \(sessions) recent sessions."
                : "Top set was \(Format.weight(weightKg)) for \(low) to \(high) reps in \(atWeight) of \(sessions) recent sessions."
        case .nutrition(let days, let energy, let earlier, _, let perKg, _):
            switch (energy, earlier, perKg) {
            case (let energy?, let earlier?, let perKg?):
                evidence = """
                    \(Format.energy(energy)) a day over \(days) logged days in the last 5 weeks, against \(Format.energy(earlier)) \
                    in the 5 weeks before (\(Format.percentChange(energy / earlier - 1))). Protein about \(Format.decimal(perKg)) g \
                    per kg of body weight a day.
                    """
            case (let energy?, let earlier?, nil):
                evidence = """
                    \(Format.energy(energy)) a day over \(days) logged days in the last 5 weeks, against \(Format.energy(earlier)) \
                    in the 5 weeks before (\(Format.percentChange(energy / earlier - 1))).
                    """
            case (_, _, let perKg?):
                evidence = """
                    Protein about \(Format.decimal(perKg)) g per kg of body weight a day over \(days) logged days in the last \
                    5 weeks. Around 1.6 g per kg is commonly suggested for strength training.
                    """
            default:
                evidence = "\(days) logged days in the last 5 weeks."
            }
        case nil:
            evidence =
                finding.kind == .nutrition
                ? "Too little food logged to check this. About 2 weeks of logged days are needed."
                : "Not enough sessions to check this."
        }
    }

    static func title(_ finding: Finding) -> LocalizedStringResource {
        switch finding.kind {
        case .frequency: "Trained once a week or less"
        case .staleStimulus: "The same top set, repeated"
        case .nutrition:
            switch finding.evidence {
            case .nutrition(_, _, _, true, _, _): "Eating less than before the stall"
            case .nutrition(_, _, _, false, _, true): "Protein on the low side"
            default: "Eating less, or low protein"
            }
        }
    }

    static func suggestion(_ finding: Finding) -> LocalizedStringResource {
        switch finding.kind {
        case .frequency: "Add a second weekly session for this lift."
        case .staleStimulus: "Shift the rep range."
        case .nutrition:
            if case .nutrition(_, _, _, true, _, _) = finding.evidence {
                "Consider eating closer to what you ate while this lift was improving."
            } else {
                "Consider more protein across the day."
            }
        }
    }
}

// MARK: Insights

/// One plain-language observation for the Today screen, drawn from results the rules already produced.
struct Insight: Identifiable {
    let id: String
    let status: StatusStyle
    let title: LocalizedStringResource
    let detail: LocalizedStringResource

    @MainActor
    static func all(today: TodayBriefing, lifts: [LiftReport]) -> [Insight] {
        var insights: [Insight] = []

        for driver in today.result.drivers where driver.lean != .neutral {
            let shown = DriverPresentation(driver)
            let better = driver.lean == .push
            switch driver.input {
            case .sleep:
                insights.append(Insight(
                    id: "sleep", status: shown.lean,
                    title: better ? "You slept more than usual" : "You slept less than usual",
                    detail: "\(shown.value) last night against a usual \(Format.decimal(driver.baseline)) h over the last 4 weeks."
                ))
            case .hrv:
                insights.append(Insight(
                    id: "hrv", status: shown.lean,
                    title: better ? "Heart rate variability is above your usual" : "Heart rate variability is below your usual",
                    detail: "\(shown.value) against a usual \(Format.decimal(driver.baseline, places: 0)) ms over the last 4 weeks."
                ))
            case .restingHeartRate:
                insights.append(Insight(
                    id: "restingHeartRate", status: shown.lean,
                    title: better ? "Resting heart rate is below your usual" : "Resting heart rate is above your usual",
                    detail: "\(shown.value) against a usual \(Format.decimal(driver.baseline, places: 0)) bpm over the last 4 weeks."
                ))
            case .trainingLoad:
                insights.append(Insight(
                    id: "load", status: shown.lean,
                    title: better ? "Less work than a usual week" : "More work than a usual week",
                    detail: "\(shown.value) working sets in the last 7 days against a usual \(Format.decimal(driver.baseline))."
                ))
            }
        }

        insights += NutritionPresentation.insights(today.nutrition)

        for lift in lifts {
            switch lift.assessment.status {
            case .stalled:
                let weeks = lift.windowDays / 7
                let detail: LocalizedStringResource =
                    if let likeliest = lift.likelyFindings.first {
                        "Most likely explanation: \(FindingPresentation.title(likeliest.finding))."
                    } else {
                        "Nothing checked so far explains it."
                    }
                insights.append(Insight(
                    id: "lift-\(lift.id)", status: .caution,
                    title: "\(lift.name) has not improved in \(weeks) weeks", detail: detail
                ))
            case .progressing:
                guard let change = lift.assessment.evidence?.change else { continue }
                insights.append(Insight(
                    id: "lift-\(lift.id)", status: .good,
                    title: "\(lift.name) is progressing",
                    detail: "Best estimated 1RM \(Format.percentChange(change)) on the \(lift.baselineDays / 7) weeks before."
                ))
            case .notEnoughData:
                continue
            }
        }
        return insights
    }
}

// MARK: Nutrition

/// Wording for the food log. Comparisons are with the person's own earlier intake; the protein
/// amount is the one commonly suggested for strength training, given for context, not as a target.
@MainActor
enum NutritionPresentation {
    static func name(_ nutrient: Nutrient) -> LocalizedStringResource {
        switch nutrient {
        case .energy: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }

    static func value(_ value: Double, for nutrient: Nutrient) -> String {
        nutrient == .energy ? Format.energy(value) : Format.grams(value)
    }

    /// Direction only. Whether more or less is better is not for a chart label to say.
    static func comparison(_ trend: NutritionSummary.Trend) -> (status: StatusStyle, text: LocalizedStringResource)? {
        guard let change = trend.change, let lean = trend.lean else { return nil }
        let amount = Format.percent(abs(change))
        switch lean {
        case .below:
            return (StatusStyle(symbol: "arrow.down.circle.fill", tint: Theme.neutral), "\(amount) below your usual")
        case .inLine:
            return (StatusStyle(symbol: "minus.circle.fill", tint: Theme.neutral), "In line with your usual")
        case .above:
            return (StatusStyle(symbol: "arrow.up.circle.fill", tint: Theme.neutral), "\(amount) above your usual")
        }
    }

    static func insights(_ summary: NutritionSummary?) -> [Insight] {
        guard let summary, summary.hasEnoughRecentDays else { return [] }
        var insights: [Insight] = []

        if let energy = summary.trend(for: .energy), let recent = energy.recent, let usual = energy.usual,
            let lean = energy.lean, lean != .inLine
        {
            insights.append(Insight(
                id: "energy",
                status: lean == .below ? .caution : StatusStyle(symbol: "plus.circle.fill", tint: Theme.neutral),
                title: lean == .below ? "You are eating less than your usual" : "You are eating more than your usual",
                detail: """
                    \(Format.energy(recent)) a day over the last \(summary.recentDays) days against a usual \
                    \(Format.energy(usual.mean)) over the \(summary.usualDays / 7) weeks before.
                    """
            ))
        }

        if let protein = summary.protein {
            let amount: LocalizedStringResource =
                "\(Format.grams(protein.gramsPerDay)) a day is about \(Format.decimal(protein.gramsPerKg)) g per kg of body weight."
            let suggested = Format.decimal(protein.suggestedPerKg)
            switch protein.level {
            case .low:
                insights.append(Insight(
                    id: "protein", status: .caution, title: "Protein is low for strength training",
                    detail: "\(amount) Around \(suggested) g per kg is commonly suggested for building strength."
                ))
            case .moderate:
                insights.append(Insight(
                    id: "protein", status: StatusStyle(symbol: "minus.circle.fill", tint: Theme.neutral),
                    title: "Protein is a little under the commonly suggested amount",
                    detail: "\(amount) Around \(suggested) g per kg is commonly suggested for building strength."
                ))
            case .suggested:
                insights.append(Insight(
                    id: "protein", status: StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.good),
                    title: "Protein is at the commonly suggested amount",
                    detail: "\(amount) That is at or above the \(suggested) g per kg commonly suggested for building strength."
                ))
            }
        }
        return insights
    }
}

// MARK: Routine changes

struct RoutineChangePresentation {
    let title: LocalizedStringResource
    let explanation: LocalizedStringResource

    init(_ change: RoutineChange) {
        switch change.kind {
        case .staleStimulus:
            title = "Shift the rep range"
            explanation = "A different rep range, at a weight worked out from your current estimated one-rep max, so the lift is trained in a range you have not been repeating."
        case .frequency:
            title = "Add a second weekly session"
            explanation = "The lift is added to the end of another routine you already do, a little lighter than your current top set."
        case .nutrition:
            // Never built: eating is not something a routine can change.
            title = "No routine change"
            explanation = "This explanation is about food, which a routine cannot change."
        }
    }

    /// Sets written the way Hevy lists them, with equal sets in a row folded together: "3 × 5 · 100 kg".
    @MainActor
    static func lines(_ sets: [RoutineChange.SetLine]) -> [String] {
        var groups: [(line: RoutineChange.SetLine, count: Int)] = []
        for set in sets {
            if let last = groups.last, last.line == set {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((set, 1))
            }
        }
        return groups.map { group in
            let reps: String =
                if let range = group.line.repRange, let low = range.start, let high = range.end, low != high {
                    "\(low)–\(high)"
                } else if let reps = group.line.reps {
                    "\(reps)"
                } else {
                    "–"
                }
            let weight = group.line.weightKg.map { " · \(Format.weight($0))" } ?? ""
            let prefix = group.line.type == .warmup ? String(localized: "Warm-up ") : ""
            return "\(prefix)\(group.count) × \(reps)\(weight)"
        }
    }
}
