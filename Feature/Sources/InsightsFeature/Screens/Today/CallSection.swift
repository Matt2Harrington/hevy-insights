import Engine
import SwiftUI

/// The daily call, and every number it was made from.
struct CallSection: View {
    let result: DailyCallResult

    var body: some View {
        let call = CallPresentation(result.call)
        PageSection(title: "Today's call", help: "Fixed rules compare last night and your last 7 days with your own last few weeks. An amber mark leans towards backing off, a green one towards pushing.") {
            HStack(spacing: 10) {
                Image(systemName: call.status.symbol)
                    .foregroundStyle(call.status.tint)
                    .accessibilityHidden(true)
                Text(call.title)
            }
            .text(.hero)
            Note(call.detail)
            if !result.drivers.isEmpty {
                DriverTiles(drivers: result.drivers.map { DriverPresentation($0) })
            }
            if let confidence = result.confidence {
                ConfidenceBadge(confidence: confidence)
            }
            ForEach(result.limitations, id: \.self) { limitation in
                Note(limitation.note)
            }
        }
    }
}

private struct DriverTiles: View {
    let drivers: [DriverPresentation]

    var body: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: drivers.count, by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(drivers[start..<min(start + 2, drivers.count)]) { driver in
                        StatTile(title: driver.id.name, value: driver.value, status: driver.lean, change: driver.change)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(
                                Text("\(Text(driver.id.spokenName)): \(driver.value), \(Text(driver.comparison)). \(Text(driver.leanLabel))")
                            )
                    }
                }
            }
        }
    }
}
