import Foundation
import Testing

@testable import WordwalkKit

struct FSRSTests {
    let fsrs = FSRS()

    @Test func gradeMappingFollowsTheSpec() {
        #expect(Grade.from(correct: false) == .again)
        #expect(Grade.from(correct: false, tooEasy: true) == .again)
        #expect(Grade.from(correct: true) == .good)
        #expect(Grade.from(correct: true, usedHelp: true) == .hard)
        #expect(Grade.from(correct: true, seconds: 15) == .good)
        #expect(Grade.from(correct: true, seconds: 15.5) == .hard)
        #expect(Grade.from(correct: true, tooEasy: true) == .easy)
        #expect(Grade.allCases.map(\.rawValue) == [1, 2, 3, 4])
    }

    @Test func retrievabilityIsNinetyPercentAfterStabilityDays() {
        for stability in [0.5, 2.3, 10, 120] {
            #expect(abs(fsrs.retrievability(elapsedDays: stability, stability: stability) - 0.9) < 1e-9)
            #expect(abs(fsrs.interval(stability: stability, retention: 0.9) - stability) < 1e-9)
        }
        #expect(fsrs.retrievability(elapsedDays: 0, stability: 3) == 1)
    }

    @Test func higherRetentionGivesShorterIntervals() {
        #expect(abs(fsrs.interval(stability: 10, retention: 0.85) - 19.064261330529586) < 1e-9)
        #expect(abs(fsrs.interval(stability: 10, retention: 0.95) - 4.02558691989992) < 1e-9)
    }

    @Test func initialStateMatchesTheReference() {
        #expect(fsrs.initialStability(.good) == 2.3065)
        #expect(fsrs.initialStability(.again) == 0.212)
        #expect(abs(fsrs.initialDifficulty(.good) - 2.118103970459015) < 1e-12)
        #expect(fsrs.initialDifficulty(.again) == 6.4133)
        #expect(fsrs.initialDifficulty(.easy) == 1)
    }

    @Test func recallAndLapseMatchTheReference() {
        let difficulty = fsrs.initialDifficulty(.good)
        let recall = fsrs.retrievability(elapsedDays: 3, stability: 2.3065)
        #expect(abs(recall - 0.8809479557659419) < 1e-12)
        let stability = fsrs.recallStability(2.3065, difficulty: difficulty, retrievability: recall, grade: .good)
        #expect(abs(stability - 13.826903694354572) < 1e-9)
        let nextDifficulty = fsrs.nextDifficulty(difficulty, grade: .good)
        #expect(abs(nextDifficulty - 2.1112142357853942) < 1e-12)

        let later = fsrs.retrievability(elapsedDays: 10, stability: stability)
        let forgotten = fsrs.forgetStability(stability, difficulty: nextDifficulty, retrievability: later)
        #expect(abs(forgotten - 1.6661407475790255) < 1e-9)
        #expect(abs(fsrs.nextDifficulty(nextDifficulty, grade: .again) - 7.392238132342694) < 1e-9)
    }

    @Test func sameDayReviewsUseShortTermStability() {
        let afterAgain = fsrs.shortTermStability(2.3065, grade: .again)
        #expect(abs(afterAgain - 0.7750839828558983) < 1e-12)
        #expect(abs(fsrs.shortTermStability(afterAgain, grade: .good) - 0.8281648000472625) < 1e-12)
        // Good and Easy never lower stability on the same day.
        #expect(fsrs.shortTermStability(50, grade: .good) >= 50)
    }

    @Test func hardIsShorterThanGoodIsShorterThanEasy() {
        let difficulty = 5.0
        let recall = fsrs.retrievability(elapsedDays: 5, stability: 5)
        let hard = fsrs.recallStability(5, difficulty: difficulty, retrievability: recall, grade: .hard)
        let good = fsrs.recallStability(5, difficulty: difficulty, retrievability: recall, grade: .good)
        let easy = fsrs.recallStability(5, difficulty: difficulty, retrievability: recall, grade: .easy)
        #expect(hard < good)
        #expect(good < easy)
    }

    @Test func fuzzStaysInRangeAndIsDeterministic() {
        #expect(fsrs.scheduledDays(stability: 1.2, retention: 0.9, fuzz: 0.99) == 1)
        #expect(fsrs.scheduledDays(stability: 0.2, retention: 0.9, fuzz: 0.5) == 1)
        var seen = Set<Int>()
        for step in 0..<100 {
            let fuzz = Double(step) / 100
            let days = fsrs.scheduledDays(stability: 30, retention: 0.9, fuzz: fuzz)
            #expect((27...33).contains(days))
            #expect(days == fsrs.scheduledDays(stability: 30, retention: 0.9, fuzz: fuzz))
            seen.insert(days)
        }
        #expect(seen.count > 3)
        #expect(fsrs.scheduledDays(stability: 1_000_000, retention: 0.9, fuzz: 0.5) == FSRS.maxInterval)
    }
}
