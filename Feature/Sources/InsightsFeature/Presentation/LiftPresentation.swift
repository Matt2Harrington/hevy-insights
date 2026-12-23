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
    /// False for sleep, food and body weight, which are not changed through a routine.
    var canChangeRoutine: Bool { ![.recovery, .nutrition, .bodyWeight].contains(id) }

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
        case .frequency(let sessions, let perWeek, let gap, let earlier):
            if let earlier {
                evidence = """
                    \(sessions) sessions in the last 5 weeks, about \(Format.decimal(perWeek)) a week, against about \
                    \(Format.decimal(earlier)) a week in the 8 weeks before. Longest gap: \(gap) days.
                    """
            } else {
                evidence = "\(sessions) sessions in the last 5 weeks, about \(Format.decimal(perWeek)) a week. Longest gap: \(gap) days."
            }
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
        case .recovery(let sleep, let sleepIsLower, let hrv, let hrvIsLower):
            let sleepText = sleep.map {
                String(localized: "Sleep \(Format.decimal($0.during)) h a night over the last 5 weeks, against \(Format.decimal($0.before)) h before.")
            }
            let hrvText = hrv.map {
                String(localized: "Heart rate variability \(Format.decimal($0.during, places: 0)) ms, against \(Format.decimal($0.before, places: 0)) ms before.")
            }
            // What stands out goes first.
            let parts = hrvIsLower && !sleepIsLower ? [hrvText, sleepText] : [sleepText, hrvText]
            evidence = "\(parts.compactMap(\.self).joined(separator: " "))"
        case .fatigue(let sets, let estimate):
            evidence = """
                \(Format.decimal(sets.during)) working sets a week over the last 5 weeks, against \(Format.decimal(sets.before)) \
                in the 5 weeks before. The average session's estimated 1RM went from \(Format.weight(estimate.before)) to \
                \(Format.weight(estimate.during)) (\(Format.percentChange(estimate.change))).
                """
        case .order(let late, let sessions, let earlierShare):
            if let earlierShare, late > 0 {
                evidence = """
                    After other work for the same muscles in \(late) of \(sessions) recent sessions, and in \
                    \(Format.percent(earlierShare)) of sessions in the 8 weeks before.
                    """
            } else {
                evidence = "After other work for the same muscles in \(late) of \(sessions) recent sessions."
            }
        case .bodyWeight(let weight):
            evidence = """
                About \(Format.weight(weight.during)) over the last 2 weeks, against \(Format.weight(weight.before)) around the start \
                of the stall (\(Format.percentChange(weight.change))).
                """
        case nil:
            evidence =
                switch finding.kind {
                case .nutrition: "Too little food logged to check this. About 2 weeks of logged days are needed."
                case .recovery: "Too few nights in Apple Health to check this. About 2 weeks are needed, both during and before the stall."
                case .bodyWeight: "Too few weigh-ins in Apple Health to check this. 3 are needed around the start of the stall and 3 in the last 2 weeks."
                case .frequency, .staleStimulus, .fatigue, .order: "Not enough sessions to check this."
                }
        }
    }

    /// True when the lift was trained often enough on average, and only a break makes frequency hold.
    private static func hasOnlyALongGap(_ finding: Finding) -> Bool {
        guard finding.verdict == .holds, case .frequency(_, let perWeek, _, _) = finding.evidence else { return false }
        return perWeek > PlateauDiagnosis.Settings().lowFrequencyPerWeek
    }

    static func title(_ finding: Finding) -> LocalizedStringResource {
        switch finding.kind {
        case .frequency: hasOnlyALongGap(finding) ? "A long gap between sessions" : "Trained once a week or less"
        case .staleStimulus: "The same top set, repeated"
        case .nutrition:
            switch finding.evidence {
            case .nutrition(_, _, _, true, _, _): "Eating less than before the stall"
            case .nutrition(_, _, _, false, _, true): "Protein on the low side"
            default: "Eating less, or low protein"
            }
        case .recovery:
            switch finding.evidence {
            case .recovery(_, true, _, true): "Sleeping less, with lower heart rate variability"
            case .recovery(_, true, _, false): "Sleeping less than before the stall"
            case .recovery(_, false, _, true): "Lower heart rate variability than before the stall"
            default: "Poorer recovery than before the stall"
            }
        case .fatigue: "More work, weaker sessions"
        case .order: "Done after the same muscles are tired"
        case .bodyWeight: "Losing body weight"
        }
    }

    static func suggestion(_ finding: Finding) -> LocalizedStringResource {
        switch finding.kind {
        case .frequency:
            hasOnlyALongGap(finding)
                ? "Keep this lift in every week. With a second weekly session, missing one matters less."
                : "Add a second weekly session for this lift."
        case .staleStimulus: "Shift the rep range."
        case .nutrition:
            if case .nutrition(_, _, _, true, _, _) = finding.evidence {
                "Consider eating closer to what you ate while this lift was improving."
            } else {
                "Consider more protein across the day."
            }
        case .recovery: "Consider protecting your sleep for a few weeks before changing the training."
        case .fatigue: "Take a lighter week, with about half the sets."
        case .order: "Put this lift first in the session."
        case .bodyWeight: "A stall is common while losing weight. Holding your numbers is a good result, so no change is needed."
        }
    }
}
