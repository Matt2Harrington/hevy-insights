import Foundation

enum WeightUnit: String {
    case kilograms, pounds

    /// Hevy reports the account's unit as "kg" or "lbs".
    init(hevy: String?) {
        self = hevy?.lowercased().hasPrefix("lb") == true ? .pounds : .kilograms
    }
}

enum DistanceUnit: String {
    case kilometers, miles

    /// Hevy reports the account's unit as "kilometers" or "miles".
    init(hevy: String?) {
        self = hevy?.lowercased().hasPrefix("mi") == true ? .miles : .kilometers
    }
}

@MainActor
enum Format {
    /// The unit weights are shown in. Everything is stored and computed in kilograms.
    static var weightUnit = WeightUnit.kilograms
    /// The unit distances are shown in. Everything is stored and computed in metres.
    static var distanceUnit = DistanceUnit.kilometers

    /// A weight in kilograms, as a number in the display unit. For chart axes.
    static func weightValue(_ kilograms: Double) -> Double {
        weightUnit == .pounds ? kilograms * 2.204_622_6 : kilograms
    }

    /// The smallest step weights usually go up by, in kilograms: 2.5 kg or 5 lb.
    static var weightStepKg: Double { weightUnit == .pounds ? 5 / 2.204_622_6 : 2.5 }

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

    /// Weight times reps without its unit.
    static func tonnageNumber(_ kilograms: Double) -> String {
        weightValue(kilograms).formatted(.number.precision(.fractionLength(0)))
    }

    /// Minutes and seconds, or hours and minutes from an hour up, and the unit of the first part.
    static func clock(_ seconds: Double) -> (number: String, unit: String) {
        let whole = Duration.seconds(seconds.rounded())
        return seconds < 3_600
            ? (whole.formatted(.time(pattern: .minuteSecond)), String(localized: "min"))
            : (whole.formatted(.time(pattern: .hourMinuteSecond)), String(localized: "hr"))
    }

    /// Short distances, such as a loaded carry, are in metres or yards.
    static func distance(_ meters: Double) -> (number: String, unit: String) {
        let inMiles = distanceUnit == .miles
        let isShort = meters < 1_000
        let value: Double = switch (inMiles, isShort) {
        case (false, true): meters
        case (false, false): meters / 1_000
        case (true, true): meters * 1.093_613_3
        case (true, false): meters / 1_609.344
        }
        let unit = switch (inMiles, isShort) {
        case (false, true): String(localized: "m")
        case (false, false): String(localized: "km")
        case (true, true): String(localized: "yd")
        case (true, false): String(localized: "mi")
        }
        return (value.formatted(.number.precision(.fractionLength(0...(isShort ? 0 : 2)))), unit)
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
