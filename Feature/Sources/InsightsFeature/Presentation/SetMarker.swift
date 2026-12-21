import Engine
import HevyKit
import SwiftUI

/// What stands in the first column of a table of sets: a number for an ordinary set, and a
/// letter for the rest, as Hevy marks them.
struct SetMarker {
    let text: String
    let name: LocalizedStringResource
    let tint: Color

    /// One marker per set. Only ordinary sets are counted, so warmups do not shift the numbers.
    static func markers(for kinds: [SetKind]) -> [SetMarker] {
        var number = 0
        return kinds.map { kind in
            switch kind {
            case .warmup: return SetMarker(text: "W", name: "Warm-up set", tint: Theme.warning)
            case .dropset: return SetMarker(text: "D", name: "Drop set", tint: Theme.accent)
            case .failure: return SetMarker(text: "F", name: "Failure set", tint: Theme.destructive)
            case .normal:
                number += 1
                return SetMarker(text: "\(number)", name: "Set \(number)", tint: Theme.ink)
            }
        }
    }

    static func kind(of type: SetType) -> SetKind {
        switch type {
        case .warmup: .warmup
        case .dropset: .dropset
        case .failure: .failure
        case .normal, .unknown: .normal
        }
    }
}
