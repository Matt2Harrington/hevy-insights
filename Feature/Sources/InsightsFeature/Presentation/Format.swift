import Foundation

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

    /// A weight without its unit, for a table column that is headed by the unit.
    static func weightNumber(_ kilograms: Double) -> String {
        weightValue(kilograms).formatted(.number.precision(.fractionLength(0...1)))
    }

    /// The display unit as a column heading.
    static var weightUnitName: LocalizedStringResource {
        weightUnit == .pounds ? "lbs" : "kg"
    }

    /// Hours and minutes: "2h 35m".
    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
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
