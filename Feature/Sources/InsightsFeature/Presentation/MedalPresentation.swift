import Engine
import Foundation
import InsightsData
import Medals3D
import SwiftUI

extension RecordKind {
    /// Hevy's names for its records.
    var name: LocalizedStringResource {
        switch self {
        case .heaviestWeight: "Heaviest Weight"
        case .bestOneRepMax: "Best 1RM"
        case .bestSetVolume: "Best Set Volume"
        case .bestSessionVolume: "Best Session Volume"
        case .mostReps: "Most Reps"
        case .mostSessionReps: "Most Session Reps"
        case .longestTime: "Longest Time"
        case .longestDistance: "Longest Distance"
        }
    }

    fileprivate var emblem: MedalDesign.Emblem {
        switch self {
        case .heaviestWeight: .barbell
        case .bestOneRepMax: .star
        case .bestSetVolume: .plate
        case .bestSessionVolume: .stack
        case .mostReps, .mostSessionReps: .chevrons
        case .longestTime: .stopwatch
        case .longestDistance: .route
        }
    }

    /// A value of this record in the units people read, split so a medal can set the unit below.
    @MainActor
    func parts(_ value: Double) -> (number: String, unit: String) {
        switch self {
        case .heaviestWeight, .bestOneRepMax, .bestSetVolume:
            (Format.weightNumber(value), String(localized: Format.weightUnitName))
        case .bestSessionVolume:
            (Format.tonnageNumber(value), String(localized: Format.weightUnitName))
        case .mostReps, .mostSessionReps:
            (value.formatted(.number.precision(.fractionLength(0))), String(localized: "reps"))
        case .longestTime: Format.clock(value)
        case .longestDistance: Format.distance(value)
        }
    }

    @MainActor
    func formatted(_ value: Double) -> String {
        let parts = parts(value)
        // A clock reading is clear without its unit.
        return self == .longestTime ? parts.number : "\(parts.number) \(parts.unit)"
    }

    /// The value as a plain number in the unit the chart axis is labelled in.
    @MainActor
    func charted(_ value: Double) -> Double {
        switch self {
        case .heaviestWeight, .bestOneRepMax, .bestSetVolume, .bestSessionVolume: Format.weightValue(value)
        case .mostReps, .mostSessionReps, .longestTime, .longestDistance: value
        }
    }

    @MainActor
    func axisLabel(_ value: Double) -> String {
        switch self {
        case .heaviestWeight, .bestOneRepMax, .bestSetVolume, .bestSessionVolume: Format.displayWeight(value)
        case .mostReps, .mostSessionReps, .longestTime, .longestDistance: formatted(value)
        }
    }
}

extension RecordMark.Standing {
    /// The light the metal throws on the page behind it.
    var glow: Color {
        switch self {
        case .current: Color(light: 0xFFEFC9, dark: 0x3A2709)
        case .bestOfYear: Color(light: 0xDFE5EE, dark: 0x262D3A)
        case .beaten: Color(light: 0xF7DDCB, dark: 0x382012)
        }
    }

    var name: LocalizedStringResource {
        switch self {
        case .current: "Current record"
        case .bestOfYear: "Best of its year"
        case .beaten: "Since beaten"
        }
    }

    /// The metal alone, for the short row of filters.
    var metal: LocalizedStringResource {
        switch self {
        case .current: "Gold"
        case .bestOfYear: "Silver"
        case .beaten: "Bronze"
        }
    }

    fileprivate var finish: MedalDesign.Finish {
        switch self {
        case .current: .gold
        case .bestOfYear: .silver
        case .beaten: .bronze
        }
    }
}

/// How one medal looks and what is said about it.
@MainActor
struct MedalPresentation {
    let medal: Medal

    init(_ medal: Medal) {
        self.medal = medal
    }

    private var mark: RecordMark { medal.mark }

    var value: String { mark.kind.formatted(mark.value) }

    /// How far it beat the mark before it. A share, because the difference of two rounded numbers
    /// often is not the rounded difference.
    var gain: String { Format.percentChange(mark.value / mark.previous - 1) }

    /// The set that did it: "100 kg × 5". Nil for records of a whole session, and where it would
    /// only repeat the value.
    var set: String? {
        guard let set = mark.set else { return nil }
        switch mark.kind {
        case .heaviestWeight, .bestOneRepMax, .bestSetVolume:
            guard set.reps > 0 else { return nil }
            return "\(Format.weight(set.weightKg)) × \(set.reps)"
        case .bestSessionVolume, .mostReps, .mostSessionReps, .longestTime, .longestDistance: return nil
        }
    }

    var standing: LocalizedStringResource {
        guard let beatenOn = mark.beatenOn else { return "Still your record" }
        return "Beaten on \(Format.day(beatenOn))"
    }

    var design: MedalDesign {
        let parts = mark.kind.parts(mark.value)
        return MedalDesign(
            finish: mark.standing.finish,
            emblem: mark.kind.emblem,
            title: Self.shortName(medal.exercise).localizedUppercase,
            caption: String(localized: mark.kind.name).localizedUppercase,
            value: parts.number,
            unit: parts.unit.localizedUppercase,
            backTitle: String(localized: "Earned").localizedUppercase,
            backDetail: Format.day(mark.date).localizedUppercase
        )
    }

    /// Read out in place of the picture.
    var spoken: Text {
        Text("\(String(localized: mark.standing.metal)) medal. \(medal.exercise), \(String(localized: mark.kind.name)), \(value). \(String(localized: standing)).")
    }

    var spokenBack: Text { Text("Back of the medal. Earned \(Format.day(mark.date)).") }

    /// "Bench Press (Barbell)" without the equipment, which does not fit round a medal.
    static func shortName(_ exercise: String) -> String {
        guard let bracket = exercise.firstIndex(of: "("), bracket != exercise.startIndex else { return exercise }
        return exercise[..<bracket].trimmingCharacters(in: .whitespaces)
    }
}
