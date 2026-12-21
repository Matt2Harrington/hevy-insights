import SwiftUI

/// An icon and its colour. Status is never shown by colour alone: a label always sits beside it.
struct StatusStyle: Equatable {
    let symbol: String
    let tint: Color

    static let good = StatusStyle(symbol: "arrow.up.circle.fill", tint: Theme.good)
    static let caution = StatusStyle(symbol: "exclamationmark.circle.fill", tint: Theme.warning)
    static let steady = StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.label)
    static let unknown = StatusStyle(symbol: "questionmark.circle.fill", tint: Theme.label)
}
