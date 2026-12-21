import DemoData
import Engine
import Foundation
import Testing

@Suite struct NutritionTests {
    // Midday UTC, so "days ago" entries fall inside their own calendar day.
    let now = Date(timeIntervalSince1970: 1_800_014_400)
    let rules = NutritionAnalysis()
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func day(_ daysAgo: Int, kcal: Double? = nil, protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil) -> DailyNutrition {
        DailyNutrition(
            date: now.addingTimeInterval(-Double(daysAgo) * 86_400), energyKcal: kcal, proteinG: protein, carbsG: carbs,
            fatG: fat
        )
    }

    /// The same day repeated over a run of days ago.
    func days(_ range: ClosedRange<Int>, kcal: Double, protein: Double, carbs: Double = 300, fat: Double = 80) -> [DailyNutrition] {
        range.map { day($0, kcal: kcal, protein: protein, carbs: carbs, fat: fat) }
    }

    func summary(_ log: [DailyNutrition], bodyWeightKg: Double? = 80) throws -> NutritionSummary {
        try #require(rules.summarize(days: log, bodyWeightKg: bodyWeightKg, now: now, calendar: calendar))
    }

    @Test func recentAverageIsSetAgainstTheFourWeeksBefore() throws {
        let result = try summary(days(1...7, kcal: 2_000, protein: 100) + days(8...35, kcal: 2_500, protein: 140))
        let energy = try #require(result.trend(for: .energy))

        #expect(energy.recent == 2_000)
        #expect(energy.usual?.mean == 2_500)
        #expect(energy.usual?.count == 28)
        #expect(abs(try #require(energy.change) + 0.2) < 1e-9)
        #expect(energy.lean == .below)
        #expect(energy.days.count == 35)
        #expect(result.recentDaysLogged == 7)
        #expect(result.hasEnoughRecentDays)
        // Seven whole days before the start of today.
        #expect(result.recentStart == calendar.startOfDay(for: now).addingTimeInterval(-7 * 86_400))
    }

    @Test func aChangeUnderTenPercentIsInLineAndOverIsAbove() throws {
        let steady = try summary(days(1...7, kcal: 2_600, protein: 140) + days(8...35, kcal: 2_500, protein: 140))
        #expect(steady.trend(for: .energy)?.lean == .inLine)
        #expect(steady.trend(for: .protein)?.lean == .inLine)

        let more = try summary(days(1...7, kcal: 2_800, protein: 140) + days(8...35, kcal: 2_500, protein: 140))
        #expect(more.trend(for: .energy)?.lean == .above)
    }

    @Test func todayIsLeftOutBecauseTheDayIsNotOver() throws {
        let result = try summary([day(0, kcal: 3_900, protein: 300)] + days(1...7, kcal: 2_000, protein: 100))

        #expect(result.trend(for: .energy)?.recent == 2_000)
        #expect(result.trend(for: .energy)?.days.count == 7)
    }

    @Test func aPartlyLoggedDayIsLeftOut() throws {
        // 400 kcal is a breakfast, not a day.
        let result = try summary(days(1...6, kcal: 2_000, protein: 100) + [day(7, kcal: 400, protein: 20)])

        #expect(result.recentDaysLogged == 6)
        #expect(result.trend(for: .energy)?.recent == 2_000)
        #expect(result.trend(for: .protein)?.recent == 100)
    }

    @Test func aDayWithOnlyProteinLoggedStillCounts() throws {
        let result = try summary((1...7).map { day($0, protein: 120) })

        #expect(result.trend(for: .protein)?.recent == 120)
        #expect(result.trend(for: .energy) == nil)
        #expect(result.split == nil)
    }

    @Test func tooFewRecentDaysGivesNoAverage() throws {
        let result = try summary(days(1...3, kcal: 2_000, protein: 100) + days(8...35, kcal: 2_500, protein: 140))
        let energy = try #require(result.trend(for: .energy))

        #expect(!result.hasEnoughRecentDays)
        #expect(result.recentDaysLogged == 3)
        #expect(result.recentDaysNeeded == 4)
        #expect(energy.recent == nil)
        #expect(energy.change == nil)
        #expect(energy.lean == nil)
        #expect(result.protein == nil)
        // The usual is still known, and the days are still there to chart.
        #expect(energy.usual?.mean == 2_500)
        #expect(energy.days.count == 31)
    }

    @Test func tooFewEarlierDaysGivesNoUsual() throws {
        let result = try summary(days(1...7, kcal: 2_000, protein: 100) + days(8...16, kcal: 2_500, protein: 140))
        let energy = try #require(result.trend(for: .energy))

        #expect(energy.recent == 2_000)
        #expect(energy.usual == nil)
        #expect(energy.lean == nil)
    }

    @Test func nothingLoggedMeansNoSummary() {
        #expect(rules.summarize(days: [], bodyWeightKg: 80, now: now, calendar: calendar) == nil)
        // Everything logged is older than the periods looked at.
        #expect(rules.summarize(days: days(40...60, kcal: 2_500, protein: 140), bodyWeightKg: 80, now: now, calendar: calendar) == nil)
    }

    @Test func proteinIsJudgedPerKilogramOfBodyWeight() throws {
        // 80 kg: 88 g is 1.1 g/kg, 112 g is 1.4, 128 g is 1.6.
        let low = try #require(try summary(days(1...7, kcal: 2_400, protein: 88)).protein)
        #expect(abs(low.gramsPerKg - 1.1) < 1e-9)
        #expect(low.level == .low)
        #expect(low.suggestedPerKg == 1.6)

        #expect(try summary(days(1...7, kcal: 2_400, protein: 112)).protein?.level == .moderate)
        #expect(try summary(days(1...7, kcal: 2_400, protein: 128)).protein?.level == .suggested)
    }

    @Test func withoutABodyWeightProteinIsNotJudged() throws {
        #expect(try summary(days(1...7, kcal: 2_400, protein: 88), bodyWeightKg: nil).protein == nil)
    }

    @Test func theSplitIsEachMacrosShareOfEnergy() throws {
        // 100 g protein and 300 g carbs at 4 kcal, 80 g fat at 9: 400 + 1,200 + 720 = 2,320.
        let split = try #require(try summary(days(1...7, kcal: 2_320, protein: 100, carbs: 300, fat: 80)).split)

        #expect(abs(split.protein - 400.0 / 2_320) < 1e-9)
        #expect(abs(split.carbs - 1_200.0 / 2_320) < 1e-9)
        #expect(abs(split.fat - 720.0 / 2_320) < 1e-9)
        #expect(abs(split.protein + split.carbs + split.fat - 1) < 1e-9)
    }

    @Test func theDemoWeekIsLessFoodAndLowProtein() throws {
        let result = try #require(
            rules.summarize(days: DemoDay.nutrition(now: now), bodyWeightKg: DemoDay.bodyWeightKg, now: now, calendar: calendar)
        )

        #expect(result.hasEnoughRecentDays)
        #expect(result.trend(for: .energy)?.lean == .below)
        #expect(result.protein?.level == .low)
        #expect(result.split != nil)
    }
}

@Suite struct NutritionPlateauCheckTests {
    let now = Date(timeIntervalSince1970: 1_800_014_400)
    let diagnosis = PlateauDiagnosis()
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func days(_ range: ClosedRange<Int>, kcal: Double, protein: Double) -> [DailyNutrition] {
        range.map {
            DailyNutrition(date: now.addingTimeInterval(-Double($0) * 86_400), energyKcal: kcal, proteinG: protein)
        }
    }

    func check(_ log: [DailyNutrition], bodyWeightKg: Double? = 80) throws -> Finding {
        let findings = diagnosis.diagnose(sessions: [], now: now, nutrition: log, bodyWeightKg: bodyWeightKg, calendar: calendar)
        return try #require(findings.first { $0.kind == .nutrition })
    }

    @Test func eatingLessThanBeforeTheStallHolds() throws {
        let finding = try check(days(1...35, kcal: 2_200, protein: 140) + days(36...70, kcal: 2_600, protein: 140))

        #expect(finding.verdict == .holds)
        #expect(
            finding.evidence
                == .nutrition(
                    daysLogged: 35, energyKcal: 2_200, earlierEnergyKcal: 2_600, energyIsLower: true, proteinPerKg: 1.75,
                    proteinIsLow: false
                ))
        #expect(finding.confidence == .medium)
    }

    @Test func lowProteinHoldsEvenWhenEnergyIsUnchanged() throws {
        // 80 kg at 88 g a day is 1.1 g/kg.
        let finding = try check(days(1...70, kcal: 2_600, protein: 88))

        #expect(finding.verdict == .holds)
        guard case .nutrition(_, _, _, let energyIsLower, let perKg, let proteinIsLow) = finding.evidence else {
            Issue.record("Expected nutrition evidence")
            return
        }
        #expect(!energyIsLower)
        #expect(proteinIsLow)
        #expect(abs(try #require(perKg) - 1.1) < 1e-9)
    }

    @Test func steadyEatingWithEnoughProteinDoesNotHold() throws {
        let finding = try check(days(1...70, kcal: 2_600, protein: 140))

        #expect(finding.verdict == .doesNotHold)
        #expect(finding.confidence == .medium)
    }

    @Test func aThinLogLowersConfidence() throws {
        // 20 of the 35 days in the window.
        let finding = try check(days(1...20, kcal: 2_200, protein: 140) + days(36...70, kcal: 2_600, protein: 140))

        #expect(finding.verdict == .holds)
        #expect(finding.confidence == .low)
    }

    @Test func tooFewLoggedDaysIsNotEnoughData() throws {
        let finding = try check(days(1...10, kcal: 2_200, protein: 60) + days(36...70, kcal: 2_600, protein: 140))

        #expect(finding.verdict == .notEnoughData)
        #expect(finding.evidence == nil)
        #expect(finding.confidence == nil)
    }

    @Test func withNoEarlierLogAndNoBodyWeightNothingCanBeTested() throws {
        #expect(try check(days(1...35, kcal: 2_200, protein: 60), bodyWeightKg: nil).verdict == .notEnoughData)
        // With a body weight, protein alone can still be tested.
        #expect(try check(days(1...35, kcal: 2_200, protein: 60)).verdict == .holds)
    }

    @Test func todayIsLeftOut() throws {
        let today = DailyNutrition(date: now, energyKcal: 9_000, proteinG: 500)
        let finding = try check([today] + days(1...35, kcal: 2_200, protein: 140) + days(36...70, kcal: 2_600, protein: 140))

        guard case .nutrition(let logged, let energy, _, _, _, _) = finding.evidence else {
            Issue.record("Expected nutrition evidence")
            return
        }
        #expect(logged == 35)
        #expect(energy == 2_200)
    }

    @Test func theDemoLogHoldsForAStalledLift() throws {
        let finding = try check(DemoDay.nutrition(now: now), bodyWeightKg: DemoDay.bodyWeightKg)

        #expect(finding.verdict == .holds)
        #expect(finding.confidence == .medium)
    }
}
