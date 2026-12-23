import Engine
import InsightsData
import Medals3D
import SwiftUI

/// A medal that has not been earned yet: what would beat a lift's best estimated one-rep max.
struct NextMedal: Identifiable, Hashable {
    /// The lift's template id, in a type of its own so it can be a destination beside others.
    struct ID: Hashable {
        let liftID: String
    }

    let id: ID
    let exercise: String
    let next: NextRecord
    let trend: [TrendPoint]

    init(id: String, exercise: String, next: NextRecord, trend: [TrendPoint]) {
        self.id = ID(liftID: id)
        self.exercise = exercise
        self.next = next
        self.trend = trend
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

@MainActor
struct NextMedalPresentation {
    let medal: NextMedal

    init(_ medal: NextMedal) {
        self.medal = medal
    }

    private var next: NextRecord { medal.next }

    /// "102.5 kg × 5 or 100 kg × 6".
    var targets: LocalizedStringResource {
        let sets = next.targets.map(Self.set)
        return sets.count > 1 ? "\(sets[0]) or \(sets[1])" : "\(sets.first ?? "")"
    }

    static func set(_ target: NextRecord.Target) -> String { "\(Format.weight(target.weightKg)) × \(target.reps)" }

    /// When it may happen, in a few words for a row.
    var timing: LocalizedStringResource {
        switch next.forecast {
        case .weeks(let weeks, _):
            if weeks.upperBound == 1 { return "Most likely within a week at this pace" }
            return weeks.lowerBound == weeks.upperBound
                ? "Most likely in about \(weeks.upperBound) weeks at this pace"
                : "Most likely in \(weeks.lowerBound)–\(weeks.upperBound) weeks at this pace"
        case .stalled: return "No forecast while this lift is not improving"
        case .tooFar: return "More than 12 weeks off at this pace"
        case .unclear: return "Sessions vary too much to forecast"
        case .notEnoughData: return "Not enough data to forecast"
        }
    }

    /// The same with the reason, for the medal's own page.
    var explanation: LocalizedStringResource {
        switch next.forecast {
        case .weeks:
            "Drawn from a straight line through your last 12 weeks of sessions. Progress slows as lifts get heavier, so treat it as a rough guide."
        case .stalled:
            "Your best estimate has not gone up in 5 weeks, so there is no pace to go by. The lift's Analysis tab shows what most likely explains it."
        case .tooFar:
            "The lift is improving, but slowly enough that the next record is further off than the 12 weeks this looks back over."
        case .unclear:
            "Your sessions go up and down more than they climb, so no pace stands out yet."
        case .notEnoughData(let sessions, let needed):
            sessions < needed
                ? "^[\(sessions) session](inflect: true) in the last 12 weeks. \(needed) are needed, spread over at least 4 weeks."
                : "These sessions are too close together, or there is too little before them to compare with."
        }
    }

    var confidence: Confidence? {
        if case .weeks(_, let confidence) = next.forecast { confidence } else { nil }
    }

    var design: MedalDesign {
        let kind = RecordKind.bestOneRepMax
        let parts = kind.parts(next.targets.first?.estimateKg ?? next.record.estimate.value)
        return MedalDesign(
            finish: .unstruck,
            emblem: .star,
            title: MedalPresentation.shortName(medal.exercise).localizedUppercase,
            caption: String(localized: kind.name).localizedUppercase,
            value: parts.number,
            unit: parts.unit.localizedUppercase,
            backTitle: String(localized: "Not yet").localizedUppercase,
            backDetail: String(localized: "Earned").localizedUppercase
        )
    }

    var spoken: Text {
        Text("Next medal, not earned yet. \(medal.exercise), best 1RM. \(String(localized: targets)) would earn it.")
    }

    var spokenBack: Text { Text("Back of the medal. Not earned yet.") }

    /// The light an unearned medal throws: next to none.
    static let glow = Color(light: 0xE6E9EE, dark: 0x1B1F27)
}
