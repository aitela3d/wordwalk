import Foundation

/// Moments Biscuit has something to say about (SPEC §13). Each has a few short lines in the String
/// Catalog under `mascot.<moment>.<n>`, so the same moment does not always sound the same.
enum MascotMoment: String, CaseIterable {
    case greeting
    case allDone
    case evening
    case streakLost
    case goalMet
    case achievement
    case chest
    case unitDone
    case checkpointDone
    case oops
    case joy
    case profile

    var mood: Mood {
        switch self {
        case .greeting, .allDone: .greeting
        case .evening: .sleeping
        case .streakLost: .sad
        case .goalMet, .unitDone, .checkpointDone, .profile: .pride
        case .achievement, .chest: .surprise
        case .oops: .oops
        case .joy: .joy
        }
    }

    /// How many lines the catalog has for this moment.
    var lineCount: Int {
        switch self {
        case .greeting: 8
        case .allDone, .evening, .streakLost, .achievement, .unitDone: 4
        case .goalMet, .oops, .joy: 5
        case .chest: 3
        case .checkpointDone, .profile: 2
        }
    }

    /// A line picked by `seed` (the study day, or a counter), stable while the seed stays the same.
    func line(seed: Int) -> String {
        let index = ((seed % lineCount) + lineCount) % lineCount + 1
        return "mascot.\(rawValue).\(index)"
    }

    /// Every line key, for the catalog check.
    static var allLineKeys: [String] {
        allCases.flatMap { moment in (1...moment.lineCount).map { "mascot.\(moment.rawValue).\($0)" } }
    }
}

/// A celebration Biscuit shows on Today and Profile for a while after it happened.
struct MascotCelebration: Equatable {
    var moment: MascotMoment
    var date: Date
    var seed: Int

    /// Celebrations fade back to the usual moods after this long.
    static let duration: TimeInterval = 15 * 60

    func isFresh(at now: Date) -> Bool { now.timeIntervalSince(date) < Self.duration }
}

/// Reactions during exercises (SPEC §13): thinking while waiting, oops on a wrong answer (at most once
/// per 3 errors), joy after 5 right answers in a row.
struct MascotReactions: Equatable {
    private(set) var mood: Mood = .thinking
    /// The line to show next to Biscuit, while it reacts.
    private(set) var line: String?
    private var wrongCount = 0
    private var rightInARow = 0
    private var lines = 0

    mutating func waiting() {
        mood = .thinking
        line = nil
    }

    mutating func answered(correct: Bool) {
        line = nil
        if correct {
            rightInARow += 1
            mood = .neutral
            if rightInARow % 5 == 0 {
                mood = .joy
                line = MascotMoment.joy.line(seed: lines)
                lines += 1
            }
        } else {
            rightInARow = 0
            wrongCount += 1
            mood = .neutral
            if wrongCount % 3 == 1 {
                mood = .oops
                line = MascotMoment.oops.line(seed: lines)
                lines += 1
            }
        }
    }
}
