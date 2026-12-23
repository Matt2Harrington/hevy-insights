import Engine
import InsightsData
import Medals3D
import SwiftUI

extension Milestone.Kind {
    /// What is counted: "Weeks in a row". A lift goes by its own name instead.
    var name: LocalizedStringResource {
        switch self {
        case .workouts: "Workouts"
        case .weeksInARow: "Weeks in a row"
        case .totalWeight: "Total lifted"
        case .lift: "Weight on the bar"
        }
    }

    /// How it is counted, for the milestone's own page.
    var rule: LocalizedStringResource {
        switch self {
        case .workouts: "Every workout in your Hevy history counts."
        case .weeksInARow: "Calendar weeks in a row with at least one workout. A week missed starts the count again."
        case .totalWeight: "Weight times reps, added up over every working set you have logged. Warm-ups do not count."
        case .lift: "Reached when a working set has this weight on the bar for at least one rep. Weights go up a pair of plates at a time."
        }
    }

    /// "82" workouts, "118,250 kg".
    @MainActor
    func formatted(_ value: Double) -> String {
        switch self {
        case .workouts, .weeksInARow: value.formatted(.number.precision(.fractionLength(0)))
        case .totalWeight: Format.displayWeight(value.rounded())
        case .lift: Format.displayWeight(value)
        }
    }
}

@MainActor
struct MilestonePresentation {
    let medal: MilestoneMedal

    init(_ medal: MilestoneMedal) {
        self.medal = medal
    }

    private var milestone: Milestone { medal.milestone }

    /// "100 workouts", "100 kg Bench Press".
    var title: String {
        let value = milestone.kind.formatted(milestone.mark)
        return switch milestone.kind {
        case .workouts: String(localized: "\(value) workouts")
        case .weeksInARow: String(localized: "\(value) weeks in a row")
        case .totalWeight: String(localized: "\(value) lifted")
        case .lift: "\(value) \(MedalPresentation.shortName(medal.exercise ?? ""))".trimmingCharacters(in: .whitespaces)
        }
    }

    var design: MedalDesign {
        let kind = milestone.kind
        let (emblem, unit): (MedalDesign.Emblem, String) =
            switch kind {
            case .workouts: (.barbell, String(localized: "Done"))
            case .weeksInARow: (.flame, String(localized: "Weeks"))
            case .totalWeight: (.stack, String(localized: Format.weightUnitName))
            case .lift: (.plate, String(localized: Format.weightUnitName))
            }
        let name = if case .lift = kind { MedalPresentation.shortName(medal.exercise ?? "") } else { String(localized: kind.name) }
        // 100,000 does not fit a medal at a size that can be read.
        let value = milestone.mark >= 10_000
            ? milestone.mark.formatted(.number.notation(.compactName)) : milestone.mark.formatted(.number.precision(.fractionLength(0)))
        return MedalDesign(
            finish: .steel, emblem: emblem, title: name.localizedUppercase,
            caption: String(localized: "Milestone").localizedUppercase, value: value, unit: unit.localizedUppercase,
            backTitle: String(localized: "Reached").localizedUppercase,
            backDetail: Format.day(milestone.date).localizedUppercase
        )
    }

    var spoken: Text { Text("Milestone medal. \(title). Reached \(Format.day(milestone.date)).") }
    var spokenBack: Text { Text("Back of the medal. Reached \(Format.day(milestone.date)).") }

    static let glow = Color(light: 0xFBDFDF, dark: 0x381216)
}

/// Any medal that has been earned, as the drop and the shared picture show it.
@MainActor
struct EarnedMedal: Identifiable {
    enum ID: Hashable {
        case record(Medal.ID)
        case milestone(Milestone.ID)
    }

    let id: ID
    let date: Date
    /// Over the name: "New record".
    let kicker: LocalizedStringResource
    let name: String
    /// "Best 1RM, 169.2 kg".
    let detail: String
    let note: String?
    /// The short form, under a small picture.
    let value: String
    let kind: LocalizedStringResource
    let design: MedalDesign
    let glow: Color
    let spoken: Text
    let spokenBack: Text
    /// Lower is shown first of the medals from one workout.
    let rank: Int

    init(_ medal: Medal) {
        let shown = MedalPresentation(medal)
        // A one-rep max or a heaviest weight means more to people than a volume.
        let order: [RecordKind] = [.bestOneRepMax, .heaviestWeight, .longestDistance, .longestTime, .mostReps]
        id = .record(medal.id)
        date = medal.mark.date
        kicker = "New record"
        name = medal.exercise
        detail = "\(String(localized: medal.mark.kind.name)), \(shown.value)"
        note = String(localized: "\(shown.gain) on \(medal.mark.kind.formatted(medal.mark.previous))")
        value = shown.value
        kind = medal.mark.kind.name
        design = shown.design
        glow = medal.mark.standing.glow
        spoken = shown.spoken
        spokenBack = shown.spokenBack
        rank = 1 + (order.firstIndex(of: medal.id.kind) ?? order.count)
    }

    init(_ medal: MilestoneMedal) {
        let shown = MilestonePresentation(medal)
        id = .milestone(medal.id)
        date = medal.milestone.date
        kicker = "New milestone"
        name = shown.title
        detail = medal.workoutTitle
        note = nil
        value = medal.milestone.kind.formatted(medal.milestone.mark)
        kind = "Milestone"
        design = shown.design
        glow = MilestonePresentation.glow
        spoken = shown.spoken
        spokenBack = shown.spokenBack
        // There are few of these, and each comes only once.
        rank = 0
    }
}
