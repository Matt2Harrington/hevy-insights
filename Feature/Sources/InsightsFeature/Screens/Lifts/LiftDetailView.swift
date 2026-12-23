import Engine
import HevyKit
import InsightsData
import SwiftUI

enum LiftTab: Hashable {
    case summary, analysis, history
}

/// One lift, laid out like Hevy's exercise page: its charts and records, why it may have
/// stalled, and every session.
struct LiftDetailView: View {
    let lift: LiftReport
    let model: InsightsModel

    @State private var tab: LiftTab
    @State private var previewed: RoutineChange?

    private static let tabs = [
        Option(value: LiftTab.summary, title: "Summary"),
        Option(value: LiftTab.analysis, title: "Analysis"),
        Option(value: LiftTab.history, title: "History"),
    ]

    /// - Parameter tab: The tab to open on. Afterwards the person's own choice is kept.
    init(lift: LiftReport, model: InsightsModel, tab: LiftTab = .summary) {
        self.lift = lift
        self.model = model
        _tab = State(initialValue: tab)
    }

    var body: some View {
        let presentation = LiftPresentation(lift.assessment, windowDays: lift.windowDays, baselineDays: lift.baselineDays)
        Page {
            switch tab {
            case .summary:
                BalancedColumns {
                    LiftChartSection(lift: lift, presentation: presentation) { tab = .analysis }
                    if let next = lift.nextMedal {
                        NextMedalTargetsSection(
                            medal: next, isBackingOff: model.content?.isBackingOff ?? false,
                            isDemo: model.showsDemo, namesLift: false
                        )
                    }
                    PersonalRecordsSection(records: lift.records)
                    SetRecordsSection(records: lift.records.byReps)
                }
            case .analysis:
                BalancedColumns {
                    LiftStatusSection(presentation: presentation, confidence: lift.assessment.confidence)
                    LiftFindingsSection(
                        isStalled: lift.assessment.status == .stalled, likely: lift.likelyFindings, other: lift.otherFindings
                    ) { previewed = $0 }
                    if !lift.trials.isEmpty {
                        TrialsSection(
                            trials: lift.trials,
                            stopFollowing: model.showsDemo ? nil : { id in Task { await model.stopFollowing(id) } }
                        )
                    }
                }
            case .history:
                LiftHistorySections(name: lift.name, log: lift.log)
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            FloatingTabs(options: Self.tabs, selection: $tab)
        }
        .navigationTitle(lift.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewed) { change in
            RoutineChangeView(change: change, model: model)
        }
    }
}

// MARK: Records

private struct PersonalRecordsSection: View {
    let records: LiftRecords

    var body: some View {
        PageSection(
            title: "Personal Records", symbol: "medal.fill",
            help: "Your best working sets and sessions in the history synced from Hevy. Best 1RM is an estimate from sets of 12 reps or fewer."
        ) {
            VStack(spacing: 0) {
                DividedRows(data: rows) { row in
                    ValueRow(title: row.title, value: row.value, note: row.date.map(Format.day))
                }
            }
            .padding(.vertical, -10)
        }
    }

    private struct Row: Identifiable {
        let id: Int
        let title: LocalizedStringResource
        let value: String
        let date: Date?
    }

    private var rows: [Row] {
        [
            Row(
                id: 0, title: "Heaviest Weight", value: records.heaviest.map { Format.weight($0.weightKg) } ?? "–",
                date: records.heaviest?.date
            ),
            Row(
                id: 1, title: "Best 1RM", value: records.bestEstimate.map { Format.weight($0.estimate.value) } ?? "–",
                date: records.bestEstimate?.date
            ),
            Row(
                id: 2, title: "Best Set Volume",
                value: records.bestSetVolume.map { "\(Format.weight($0.weightKg)) × \($0.reps)" } ?? "–",
                date: records.bestSetVolume?.date
            ),
            Row(
                id: 3, title: "Best Session Volume",
                value: records.bestSessionVolume.map { Format.tonnage($0.tonnageKg) } ?? "–",
                date: records.bestSessionVolume?.date
            ),
        ]
    }
}

/// The heaviest weight for each number of reps.
private struct SetRecordsSection: View {
    let records: [LiftRecords.SetRecord]

    @ScaledMetric(relativeTo: .callout) private var repsWidth: CGFloat = 72

    var body: some View {
        if !records.isEmpty {
            PageSection(title: "Set Records", spacing: 10) {
                HStack(spacing: 0) {
                    Text("Reps").frame(width: repsWidth, alignment: .leading)
                    Text("Personal Best")
                }
                .text(.bodyStrong)
                .accessibilityHidden(true)
                VStack(spacing: 0) {
                    ForEach(records, id: \.reps) { record in
                        HStack(spacing: 0) {
                            Text("\(record.reps)")
                                .frame(width: repsWidth, alignment: .leading)
                                .accessibilityLabel(Text("^[\(record.reps) rep](inflect: true)"))
                            Text(Format.weight(record.weightKg))
                            Spacer(minLength: 0)
                        }
                        .text(.body)
                        .padding(.vertical, 11)
                        .overlay(alignment: .bottom) {
                            if record.reps != records.last?.reps { Theme.hairline.frame(height: 1) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
