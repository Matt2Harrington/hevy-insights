import Engine
import Foundation
import Testing

@Suite struct ChangeReviewTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func ago(_ days: Int) -> Date { now.addingTimeInterval(-Double(days) * 86_400) }

    func sessions(_ entries: [(Int, Double)]) -> [LiftSession] {
        entries.map { LiftSession(date: ago($0.0), sets: [LiftSet(weightKg: $0.1, reps: 5)]) }
    }

    let before = [(56, 100.0), (49, 100), (42, 100), (35, 100)]

    func review(_ entries: [(Int, Double)], workouts: [Int]) -> ChangeReview {
        ChangeReviewer().review(sessions: sessions(entries), workouts: workouts.map(ago), now: now)
    }

    @Test func nothingIsSaidBeforeItIsTried() {
        #expect(review(before, workouts: []).status == .notStarted)
    }

    @Test func theFirstWeeksAreTooEarly() {
        let result = review(before + [(10, 105), (3, 105)], workouts: [10, 3])
        #expect(result.status == .tooEarly(sessions: 2, sessionsNeeded: 3, daysLeft: 11))
        #expect(result.start == ago(10))
        #expect(result.change == nil)
    }

    @Test func enoughTimeWithTooFewSessionsIsStillTooEarly() {
        #expect(review(before + [(25, 105)], workouts: [25]).status == .tooEarly(sessions: 1, sessionsNeeded: 3, daysLeft: 0))
    }

    @Test func aHigherBestIsAnImprovement() throws {
        let result = review(before + [(28, 100), (21, 102.5), (14, 102.5), (7, 105)], workouts: [28, 14])
        #expect(result.status == .improved)
        #expect(abs(try #require(result.change) - 0.05) < 0.000_1)
        #expect(result.confidence == .medium)
    }

    @Test func theSameBestIsUnchangedAndALowerOneIsLower() {
        #expect(review(before + [(28, 100), (21, 97.5), (7, 100)], workouts: [28]).status == .unchanged)
        #expect(review(before + [(28, 95), (21, 95), (7, 97.5)], workouts: [28]).status == .lower)
    }

    @Test func whatHappensLongAfterDoesNotCount() {
        // Unchanged for eight weeks, then a jump.
        let entries = [(120, 100.0), (110, 100), (100, 100), (90, 100), (80, 100), (70, 100), (60, 100), (5, 120)]
        #expect(review(entries, workouts: [100]).status == .unchanged)
    }

    @Test func aLiftWithNoSessionsBeforeHasNothingToCompare() {
        #expect(review([(28, 100), (21, 102.5), (7, 105)], workouts: [28]).status == .nothingToCompare)
    }
}
