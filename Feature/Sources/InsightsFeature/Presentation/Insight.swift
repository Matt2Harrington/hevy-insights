import Engine
import SwiftUI

/// One plain-language observation for the Today screen, drawn from results the rules already produced.
struct Insight: Identifiable {
    let id: String
    let status: StatusStyle
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    /// The lift this is about, when it is about one.
    var liftID: LiftReport.ID?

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
                    title: "\(lift.name) has not improved in \(weeks) weeks", detail: detail, liftID: lift.id
                ))
            case .progressing:
                guard let change = lift.assessment.evidence?.change else { continue }
                insights.append(Insight(
                    id: "lift-\(lift.id)", status: .good,
                    title: "\(lift.name) is progressing",
                    detail: "Best estimated 1RM \(Format.percentChange(change)) on the \(lift.baselineDays / 7) weeks before.",
                    liftID: lift.id
                ))
            case .notEnoughData:
                continue
            }
        }
        return insights
    }
}
