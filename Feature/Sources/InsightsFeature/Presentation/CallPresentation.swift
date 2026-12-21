import Engine
import SwiftUI

// Rules decide; this only phrases.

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

extension DailyCallResult.Input {
    var name: LocalizedStringResource {
        switch self {
        case .sleep: "Sleep"
        case .hrv: "HRV"
        case .restingHeartRate: "Resting HR"
        case .trainingLoad: "Sets, 7 days"
        }
    }

    /// The name read aloud, with nothing shortened.
    var spokenName: LocalizedStringResource {
        switch self {
        case .sleep: "Sleep"
        case .hrv: "Heart rate variability"
        case .restingHeartRate: "Resting heart rate"
        case .trainingLoad: "Working sets in the last 7 days"
        }
    }

    /// A value with its unit, to the precision the measurement deserves.
    @MainActor
    func formatted(_ value: Double) -> String {
        switch self {
        case .sleep: "\(Format.decimal(value)) h"
        case .hrv: "\(Format.decimal(value, places: 0)) ms"
        case .restingHeartRate: "\(Format.decimal(value, places: 0)) bpm"
        case .trainingLoad: Format.decimal(value, places: 0)
        }
    }

    /// A value on a chart axis: no more decimals than the gridline needs.
    func axisLabel(_ value: Double) -> String {
        let number = ChartAxis.plain(value)
        return switch self {
        case .sleep: "\(number) h"
        case .hrv: "\(number) ms"
        case .restingHeartRate: "\(number) bpm"
        case .trainingLoad: number
        }
    }
}

struct DriverPresentation: Identifiable {
    let id: DailyCallResult.Input
    let value: String
    /// How far last night sits from the usual, and which way.
    let change: StatChange
    /// The same in words: "1.5 h below your usual".
    let comparison: LocalizedStringResource
    let lean: StatusStyle
    let leanLabel: LocalizedStringResource

    @MainActor
    init(_ driver: DailyCallResult.Driver) {
        id = driver.input
        value = driver.input.formatted(driver.value)
        switch driver.lean {
        case .push:
            lean = StatusStyle(symbol: "plus.circle.fill", tint: Theme.good)
            leanLabel = "Leans towards pushing"
        case .neutral:
            lean = StatusStyle(symbol: "minus.circle.fill", tint: Theme.label)
            leanLabel = "Close to your usual"
        case .backOff:
            lean = StatusStyle(symbol: "exclamationmark.circle.fill", tint: Theme.warning)
            leanLabel = "Leans towards backing off"
        }

        let difference = driver.value - driver.baseline
        // Rounded to what is shown, so "0.0 h below" never appears.
        let hasDecimals = driver.input == .sleep || driver.input == .trainingLoad
        let shown = hasDecimals ? (difference * 10).rounded() / 10 : difference.rounded()
        let amount =
            driver.input == .trainingLoad
            ? Format.decimal(abs(difference)) : driver.input.formatted(abs(difference))
        if shown == 0 {
            change = StatChange(symbol: "equal", amount: String(localized: "Usual"), tint: Theme.label)
            comparison = "In line with your usual"
        } else {
            change = StatChange(symbol: shown < 0 ? "arrow.down" : "arrow.up", amount: amount, tint: lean.tint)
            comparison = shown < 0 ? "\(amount) below your usual" : "\(amount) above your usual"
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
