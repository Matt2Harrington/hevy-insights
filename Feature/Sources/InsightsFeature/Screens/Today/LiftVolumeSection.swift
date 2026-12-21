import SwiftUI

/// Work per lift, most first.
struct LiftVolumeSection: View {
    let volumes: [LiftVolume]
    let days: Int

    var body: some View {
        let top = volumes.first?.tonnageKg ?? 1
        PageSection(
            title: "Volume by lift", help: "Weight × reps over the last \(days) days, for your main lifts. Warm-ups are left out."
        ) {
            ForEach(volumes) { volume in
                LabeledBar(
                    title: "\(volume.name)", fraction: volume.tonnageKg / top, value: Format.tonnage(volume.tonnageKg)
                )
            }
        }
    }
}
