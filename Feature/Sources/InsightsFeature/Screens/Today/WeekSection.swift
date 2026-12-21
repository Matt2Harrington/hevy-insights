import InsightsData
import SwiftUI

/// Which of the last seven days had a workout, and what they add up to.
struct WeekSection: View {
    let week: TrainingWeek

    var body: some View {
        PageSection(title: "Last 7 days") {
            DayStrip(days: week.days.map { DayStrip.Day(date: $0.date, isMarked: $0.didTrain) })
            HStack(alignment: .top) {
                StatColumn(title: "Workouts", value: "\(week.workouts)")
                Spacer(minLength: 8)
                StatColumn(title: "Time", value: Format.duration(week.duration))
                Spacer(minLength: 8)
                StatColumn(title: "Volume", value: Format.tonnage(week.tonnageKg))
                Spacer(minLength: 8)
                StatColumn(title: "Sets", value: "\(week.sets)")
            }
        }
    }
}
