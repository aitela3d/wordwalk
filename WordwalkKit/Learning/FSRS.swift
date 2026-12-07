import Foundation

/// A review grade (SPEC §7.1). Raw values are the FSRS ratings and are stored in events: never change them.
public enum Grade: Int, Codable, Sendable, CaseIterable {
    case again = 1
    case hard = 2
    case good = 3
    case easy = 4

    /// Hesitation longer than this turns a correct answer into Hard.
    public static let hesitationSeconds: Double = 15

    /// SPEC §7.1 grade mapping: wrong → Again; correct after a hint, a replay or long hesitation → Hard;
    /// correct → Good; "Too easy" → Easy.
    public static func from(correct: Bool, usedHelp: Bool = false, seconds: Double = 0, tooEasy: Bool = false)
        -> Grade
    {
        guard correct else { return .again }
        if tooEasy { return .easy }
        if usedHelp || seconds > hesitationSeconds { return .hard }
        return .good
    }
}

/// FSRS-6 memory model (open-spaced-repetition), with the default parameters.
///
/// Day-based: elapsed time is counted in study days (SPEC §7.1, 04:00 boundary). Reviews on the same
/// study day use the FSRS-6 short-term stability formula, so repeated answers inside a session count
/// without inflating the long-term interval.
public struct FSRS: Sendable {
    public static let defaultWeights: [Double] = [
        0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796,
        1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
    ]
    public static let minStability = 0.001
    public static let maxInterval = 36500

    public let weights: [Double]

    public init(weights: [Double] = FSRS.defaultWeights) {
        precondition(weights.count == 21, "FSRS-6 needs 21 weights")
        self.weights = weights
    }

    private var decay: Double { -weights[20] }
    private var factor: Double { pow(0.9, 1 / decay) - 1 }

    // MARK: Model

    /// Probability of recall after `elapsedDays` for a memory of the given stability.
    public func retrievability(elapsedDays: Double, stability: Double) -> Double {
        pow(1 + factor * max(elapsedDays, 0) / stability, decay)
    }

    public func initialStability(_ grade: Grade) -> Double {
        max(weights[grade.rawValue - 1], Self.minStability)
    }

    public func initialDifficulty(_ grade: Grade) -> Double {
        clampDifficulty(rawInitialDifficulty(grade))
    }

    public func nextDifficulty(_ difficulty: Double, grade: Grade) -> Double {
        let delta = -weights[6] * Double(grade.rawValue - 3)
        let damped = difficulty + (10 - difficulty) * delta / 9
        let reverted = weights[7] * rawInitialDifficulty(.easy) + (1 - weights[7]) * damped
        return clampDifficulty(reverted)
    }

    public func recallStability(_ stability: Double, difficulty: Double, retrievability: Double, grade: Grade)
        -> Double
    {
        let hardPenalty = grade == .hard ? weights[15] : 1
        let easyBonus = grade == .easy ? weights[16] : 1
        let growth =
            exp(weights[8]) * (11 - difficulty) * pow(stability, -weights[9])
            * (exp((1 - retrievability) * weights[10]) - 1) * hardPenalty * easyBonus
        return max(stability * (1 + growth), Self.minStability)
    }

    public func forgetStability(_ stability: Double, difficulty: Double, retrievability: Double) -> Double {
        let longTerm =
            weights[11] * pow(difficulty, -weights[12]) * (pow(stability + 1, weights[13]) - 1)
            * exp((1 - retrievability) * weights[14])
        let shortTerm = stability / exp(weights[17] * weights[18])
        return max(min(longTerm, shortTerm), Self.minStability)
    }

    public func shortTermStability(_ stability: Double, grade: Grade) -> Double {
        var increase = exp(weights[17] * (Double(grade.rawValue) - 3 + weights[18])) * pow(stability, -weights[19])
        if grade == .good || grade == .easy {
            increase = max(increase, 1)
        }
        return max(stability * increase, Self.minStability)
    }

    /// Days until retrievability falls to `retention`, before fuzz.
    public func interval(stability: Double, retention: Double) -> Double {
        stability / factor * (pow(retention, 1 / decay) - 1)
    }

    /// Whole-day interval with FSRS fuzz. `fuzz` is a number in [0, 1); the same value always gives the
    /// same interval, which keeps replays of the event log deterministic.
    public func scheduledDays(stability: Double, retention: Double, fuzz: Double) -> Int {
        let raw = interval(stability: stability, retention: retention)
        let rounded = min(max(Int(raw.rounded()), 1), Self.maxInterval)
        guard raw >= 2.5 else { return rounded }
        let ranges: [(start: Double, end: Double, factor: Double)] = [
            (2.5, 7, 0.15), (7, 20, 0.1), (20, .infinity, 0.05),
        ]
        var delta = 1.0
        for range in ranges {
            delta += range.factor * max(min(raw, range.end) - range.start, 0)
        }
        let low = max(2, Int((raw - delta).rounded()))
        let high = min(Int((raw + delta).rounded()), Self.maxInterval)
        let fuzzed = Int((fuzz * Double(high - low + 1)).rounded(.down)) + low
        return min(max(fuzzed, low), high)
    }

    // MARK: Helpers

    private func rawInitialDifficulty(_ grade: Grade) -> Double {
        weights[4] - exp(weights[5] * Double(grade.rawValue - 1)) + 1
    }

    private func clampDifficulty(_ value: Double) -> Double {
        min(max(value, 1), 10)
    }
}
