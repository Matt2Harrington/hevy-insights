import HevyKit
import SwiftUI

extension MuscleGroup {
    var name: LocalizedStringResource {
        switch self {
        case .abdominals: "Abdominals"
        case .shoulders: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .quadriceps: "Quadriceps"
        case .hamstrings: "Hamstrings"
        case .calves: "Calves"
        case .glutes: "Glutes"
        case .abductors: "Abductors"
        case .adductors: "Adductors"
        case .lats: "Lats"
        case .upperBack: "Upper Back"
        case .traps: "Traps"
        case .lowerBack: "Lower Back"
        case .chest: "Chest"
        case .cardio: "Cardio"
        case .neck: "Neck"
        case .fullBody: "Full Body"
        case .other: "Other"
        }
    }
}
