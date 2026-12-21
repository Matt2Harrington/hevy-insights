import Engine
import SwiftUI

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
            return (StatusStyle(symbol: "arrow.down.circle.fill", tint: Theme.label), "\(amount) below your usual")
        case .inLine:
            return (StatusStyle(symbol: "minus.circle.fill", tint: Theme.label), "In line with your usual")
        case .above:
            return (StatusStyle(symbol: "arrow.up.circle.fill", tint: Theme.label), "\(amount) above your usual")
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
                status: lean == .below ? .caution : StatusStyle(symbol: "plus.circle.fill", tint: Theme.label),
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
                    id: "protein", status: StatusStyle(symbol: "minus.circle.fill", tint: Theme.label),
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
