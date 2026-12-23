import Engine
import Foundation
import HevyKit
import InsightsData

// Everything the screens show, computed in one pass from a Hevy snapshot and the health days.
// Demo mode feeds a made-up snapshot through this same function.

/// One explanation that holds for a stalled lift, with the routine change that goes with it.
struct FindingReport: Identifiable, Equatable {
    let finding: Finding
    /// Nil when no routine can be copied for this change.
    let change: RoutineChange?

    var id: Finding.Kind { finding.kind }
}

struct LiftReport: Identifiable, Equatable {
    let id: String
    let name: String
    let assessment: PlateauAssessment
    /// Nil when the exercise's template has not been synced.
    let primaryMuscle: MuscleGroup?
    let secondaryMuscles: [MuscleGroup]
    let trend: [TrendPoint]
    let records: LiftRecords
    /// Every session with its workout and sets, newest first.
    let log: [SessionLog]
    let sessionVolumes: [SessionVolume]
    let weeks: [WeekVolume]
    /// Explanations consistent with the stall, most confident first. Empty unless stalled.
    let likelyFindings: [FindingReport]
    /// Explanations that were tested and did not hold, or could not be tested.
    let otherFindings: [Finding]
    let windowDays: Int
    let baselineDays: Int
    let assessedAt: Date
    /// What would beat its best. Nil when nothing sensible would.
    let nextMedal: NextMedal?
    /// Changes saved for this lift, newest first.
    let trials: [TrialReport]
}

struct LiftVolume: Identifiable, Equatable {
    let id: String
    let name: String
    let tonnageKg: Double
}

struct RoutineChoice: Identifiable, Equatable {
    let id: String
    let title: String
}

struct TodayBriefing: Equatable {
    let date: Date
    let result: DailyCallResult
    let recovery: [RecoveryTrend]
    /// The last 7 calendar days across all training.
    let week: TrainingWeek
    /// Working sets per week, oldest first, ending with the last 7 days.
    let loadWeeks: [WeekVolume]
    let usualWeek: UsualWeek?
    /// True when the load covers only the muscle groups in today's session.
    let loadIsForPlannedMuscles: Bool
    let plan: PlannedSession?
    /// False when the session shown is the app's guess at what comes next.
    let planWasPicked: Bool
    /// Nil when no food was logged in the last five weeks.
    let nutrition: NutritionSummary?
    /// Work per lift over the last `volumeDays`, largest first.
    let liftVolumes: [LiftVolume]
    let volumeDays: Int
    /// Training, recovery and food compared day by day. Empty when no two share a day.
    let correlations: [CorrelationFinding]
}

struct InsightsContent: Equatable {
    let isDemo: Bool
    let syncedAt: Date?
    let today: TodayBriefing
    let lifts: [LiftReport]
    /// Every personal record ever set, newest first.
    let medals: [Medal]
    /// One for each main lift that has a record to beat, nearest first.
    let nextMedals: [NextMedal]
    /// Round numbers reached, newest first.
    let milestones: [MilestoneMedal]
    let milestoneProgress: [MilestoneProgress]
    /// Saved routine changes, newest first.
    let trials: [TrialReport]
    let routines: [RoutineChoice]

    /// True when today's call is to do less than planned, so nothing should urge a record attempt.
    var isBackingOff: Bool { today.result.call == .backOff }
}

enum InsightsAnalysis {
    static let loadWeeks = 12
    static let volumeWeeks = 4
    static let chartWeeks = 12

    static func make(
        snapshot: HevySnapshot, lastNight: DailyHealth?, history: [DailyHealth],
        nutrition: [DailyNutrition] = [], bodyWeightKg: Double? = nil, bodyWeights: [DailyBodyWeight] = [],
        trials: [RoutineTrial] = [], weightStepKg: Double = RoutineChangeBuilder.weightStep,
        milestoneRules: MilestoneRules = .kilograms,
        plannedRoutineID: String?, isDemo: Bool, now: Date
    ) -> InsightsContent {
        let detector = PlateauDetector()
        let diagnosis = PlateauDiagnosis()
        let histories = TrainingHistory.liftHistories(from: snapshot.workouts)
        let mainLifts = TrainingHistory.mainLifts(from: histories, now: now)

        let health = history + (lastNight.map { [$0] } ?? [])
        let trialReports = trials.sorted { $0.savedAt > $1.savedAt }.map { trial in
            TrialReport(trial: trial, review: trial.review(in: snapshot.workouts, histories: histories, now: now))
        }
        let templates = Dictionary(snapshot.templates.map { ($0.id, $0) }) { first, _ in first }
        let reports = mainLifts.map { lift in
            let assessment = detector.assess(sessions: lift.sessions, now: now)
            // Explanations are only looked for once a lift has actually stalled.
            let findings =
                assessment.status == .stalled
                ? diagnosis.diagnose(
                    sessions: lift.sessions, now: now, nutrition: nutrition, bodyWeightKg: bodyWeightKg, health: health,
                    placements: TrainingHistory.placements(of: lift.id, in: snapshot.workouts, templates: snapshot.templates),
                    bodyWeights: bodyWeights
                )
                : []
            let trend = OneRepMax.trend(of: lift.sessions)
            let next = RecordPlanner().next(
                sessions: lift.sessions, status: assessment.status, weightStepKg: weightStepKg, now: now
            )
            return LiftReport(
                id: lift.id,
                name: lift.name,
                assessment: assessment,
                primaryMuscle: templates[lift.id]?.primaryMuscleGroup,
                secondaryMuscles: templates[lift.id]?.secondaryMuscleGroups ?? [],
                trend: trend,
                records: LiftRecords(sessions: lift.sessions),
                log: TrainingHistory.log(of: lift.id, in: snapshot.workouts),
                sessionVolumes: TrainingVolume.perSession(of: lift.sessions),
                weeks: TrainingVolume.weekly(of: lift.sessions, now: now, weeks: chartWeeks),
                likelyFindings: findings.filter { $0.verdict == .holds }.map { finding in
                    FindingReport(
                        finding: finding,
                        change: RoutineChangeBuilder.change(
                            for: finding.kind, lift: lift, snapshot: snapshot, weightStep: weightStepKg, now: now
                        )
                    )
                },
                otherFindings: findings.filter { $0.verdict != .holds },
                windowDays: detector.settings.windowDays,
                baselineDays: detector.settings.baselineDays,
                assessedAt: now,
                nextMedal: next.map { NextMedal(id: lift.id, exercise: lift.name, next: $0, trend: trend) },
                trials: trialReports.filter { $0.trial.liftID == lift.id }
            )
        }

        // Today's session: the one the person picked, else the likeliest next in their rotation.
        let picked = plannedRoutineID.flatMap { id in snapshot.routines.first { $0.id == id } }
        let plan =
            picked.map { SessionPlanner.session(for: $0, templates: snapshot.templates) }
            ?? SessionPlanner.nextSession(
                routines: snapshot.routines, workouts: snapshot.workouts, templates: snapshot.templates, now: now
            )

        // Load is judged on the muscle groups about to be trained when they are known.
        let muscles = plan.map(\.muscles).flatMap { $0.isEmpty ? nil : $0 }
        let loadWeeks = TrainingVolume.weekly(
            of: TrainingHistory.sessions(from: snapshot.workouts, training: muscles, templates: snapshot.templates),
            now: now, weeks: Self.loadWeeks
        )

        let call = DailyCall()
        let volumes = mainLifts.map { lift in
            let weeks = TrainingVolume.weekly(of: lift.sessions, now: now, weeks: volumeWeeks)
            return LiftVolume(
                id: lift.id, name: lift.name,
                tonnageKg: weeks.reduce(0) { $0 + $1.tonnageKg }
            )
        }

        return InsightsContent(
            isDemo: isDemo,
            syncedAt: isDemo ? nil : snapshot.syncedAt,
            today: TodayBriefing(
                date: now,
                result: call.decide(lastNight: lastNight, history: history, load: TrainingVolume.load(from: loadWeeks)),
                recovery: call.recoveryTrends(lastNight: lastNight, history: history),
                week: TrainingHistory.week(from: snapshot.workouts, now: now),
                loadWeeks: loadWeeks,
                usualWeek: TrainingVolume.usualWeek(before: loadWeeks),
                loadIsForPlannedMuscles: muscles != nil,
                plan: plan,
                planWasPicked: picked != nil,
                nutrition: NutritionAnalysis().summarize(days: nutrition, bodyWeightKg: bodyWeightKg, now: now),
                liftVolumes: volumes.filter { $0.tonnageKg > 0 }.sorted { $0.tonnageKg > $1.tonnageKg },
                volumeDays: volumeWeeks * 7,
                correlations: CorrelationAnalysis().analyze(
                    training: TrainingDay.all(from: histories.map(\.sessions)),
                    health: health, nutrition: nutrition, now: now
                )
            ),
            lifts: byAttention(reports),
            medals: MedalCase.medals(from: snapshot.workouts, templates: snapshot.templates),
            nextMedals: nearestFirst(reports.compactMap(\.nextMedal)),
            milestones: MedalCase.milestones(from: snapshot.workouts, templates: snapshot.templates, rules: milestoneRules),
            milestoneProgress: MedalCase.milestoneProgress(from: snapshot.workouts, rules: milestoneRules, now: now),
            trials: trialReports,
            routines: snapshot.routines
                .map { RoutineChoice(id: $0.id, title: $0.title) }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        )
    }

    /// Medals with a forecast first, soonest first, then those within reach, then the rest.
    private static func nearestFirst(_ medals: [NextMedal]) -> [NextMedal] {
        func rank(_ medal: NextMedal) -> Int {
            if case .weeks(let weeks, _) = medal.next.forecast { return weeks.upperBound }
            return medal.next.isWithinReach ? 1_000 : 2_000
        }
        return medals.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    /// Stalled lifts first, then progressing ones, then those with too little data.
    /// Within each group the most-trained lift stays first.
    private static func byAttention(_ reports: [LiftReport]) -> [LiftReport] {
        func rank(_ report: LiftReport) -> Int {
            switch report.assessment.status {
            case .stalled: 0
            case .progressing: 1
            case .notEnoughData: 2
            }
        }
        return reports.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }
}
