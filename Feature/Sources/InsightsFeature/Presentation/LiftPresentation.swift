import Engine
import SwiftUI

// Rules decide; this only phrases. A stall is "most likely" explained by something, never
// caused by it.

struct LiftPresentation {
    let headline: LocalizedStringResource
    let evidence: LocalizedStringResource
    let status: StatusStyle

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
