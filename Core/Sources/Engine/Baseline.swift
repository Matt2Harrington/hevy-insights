import Foundation

/// A person's own usual for one measurement: the mean and spread of a run of values.
public struct Baseline: Sendable, Equatable {
    public let mean: Double
    /// Sample standard deviation. Zero when there is one value or every value is the same.
    public let spread: Double
    /// How many values it was drawn from.
    public let count: Int

    /// Nil when there are no values.
    public init?(of values: [Double]) {
        guard !values.isEmpty else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance =
            values.count > 1
            ? values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count - 1)
            : 0
        self.mean = mean
        self.spread = variance.squareRoot()
        self.count = values.count
    }

    /// How many spreads `value` sits from the mean. Zero when there is no spread to measure against.
    public func deviation(of value: Double) -> Double {
        spread > 1e-9 ? (value - mean) / spread : 0
    }
}
