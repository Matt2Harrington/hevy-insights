import Engine
import InsightsData
import SwiftUI

/// A saved routine change and how its lift has done since.
struct TrialReport: Identifiable, Equatable {
    let trial: RoutineTrial
    let review: ChangeReview

    var id: String { trial.id }
}

@MainActor
struct TrialPresentation {
    let status: StatusStyle
    let headline: LocalizedStringResource
    let detail: LocalizedStringResource

    init(_ report: TrialReport) {
        let review = report.review
        let lift = report.trial.liftName
        let tried = review.start.map(Format.day) ?? ""
        switch review.status {
        case .notStarted:
            status = .unknown
            headline = "Not tried yet"
            detail = "Start a workout from this routine in Hevy and it will be followed from there."
        case .tooEarly(let sessions, let needed, let daysLeft):
            status = .unknown
            headline = "Too early to tell"
            detail =
                daysLeft > 0
                ? "Started \(tried). ^[\(sessions) session](inflect: true) of \(lift) so far. Check back in ^[\(daysLeft) day](inflect: true)."
                : "Started \(tried). ^[\(sessions) session](inflect: true) of \(lift) so far, and \(needed) are needed."
        case .nothingToCompare:
            status = .unknown
            headline = "Nothing to compare with"
            detail = "\(lift) has no sessions in the 5 weeks before \(tried)."
        case .improved, .unchanged, .lower:
            let before = review.before.map { Format.weight($0.value) } ?? "–"
            let after = review.after.map { Format.weight($0.value) } ?? "–"
            // "Up" and "down" say which way, so no sign.
            let change = abs(review.change ?? 0).formatted(.percent.precision(.fractionLength(1)))
            switch review.status {
            case .improved:
                status = .good
                headline = "\(lift) is up \(change)"
            case .lower:
                status = .caution
                headline = "\(lift) is down \(change)"
            default:
                status = .steady
                headline = "\(lift) is about the same"
            }
            detail = "Best estimated 1RM \(after) since \(tried), against \(before) in the 5 weeks before."
        }
    }
}
