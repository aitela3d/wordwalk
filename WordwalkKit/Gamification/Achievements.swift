import Foundation

extension EventType {
    /// An achievement was reached. Recorded once by the app when its goal is first met, so it stays
    /// unlocked even if, say, a learned word is later forgotten. Payload: `AchievementUnlocked`.
    public static let achievementUnlocked = "achievement.unlocked"
}

public struct AchievementUnlocked: Codable, Sendable, Equatable {
    public var achievement: String

    public init(achievement: String) {
        self.achievement = achievement
    }
}

/// One of the about 25 achievements (SPEC §12).
public struct Achievement: Sendable, Hashable, Identifiable {
    public enum Group: String, Sendable, CaseIterable {
        case words, collections, streak, checkpoints, reviews, reading, path
    }

    public enum Goal: Sendable, Hashable {
        /// Every NGSL word up to this rank is learned (Top-100 … Full NGSL).
        case topWords(Int)
        /// Every item of this kind is learned.
        case allOfKind(ItemKind)
        /// The best streak reaches this many days.
        case streak(Int)
        case checkpoint(Level)
        case reviews(Int)
        case stories(Int)
        case units(Int)
        case perfectUnit
        /// Days with any XP.
        case studyDays(Int)
    }

    public var id: String
    public var group: Group
    public var goal: Goal
    /// SF Symbol.
    public var symbol: String

    public var titleKey: String { "achievement.\(id)" }
    public var detailKey: String { "achievement.\(id).detail" }

    public static let all: [Achievement] = [
        Achievement(id: "words.top100", group: .words, goal: .topWords(100), symbol: "1.circle"),
        Achievement(id: "words.top500", group: .words, goal: .topWords(500), symbol: "5.circle"),
        Achievement(id: "words.top1000", group: .words, goal: .topWords(1000), symbol: "character.book.closed"),
        Achievement(id: "words.top2000", group: .words, goal: .topWords(2000), symbol: "books.vertical"),
        Achievement(id: "words.ngsl", group: .words, goal: .topWords(Int.max), symbol: "crown"),
        Achievement(id: "spoken.all", group: .collections, goal: .allOfKind(.spoken), symbol: "bubble.left"),
        Achievement(id: "phrases.all", group: .collections, goal: .allOfKind(.phrase), symbol: "text.quote"),
        Achievement(
            id: "contractions.all", group: .collections, goal: .allOfKind(.contraction), symbol: "apostrophe"),
        Achievement(id: "streak.7", group: .streak, goal: .streak(7), symbol: "flame"),
        Achievement(id: "streak.30", group: .streak, goal: .streak(30), symbol: "flame.fill"),
        Achievement(id: "streak.100", group: .streak, goal: .streak(100), symbol: "sparkles"),
        Achievement(id: "streak.365", group: .streak, goal: .streak(365), symbol: "sun.max.fill"),
        Achievement(id: "checkpoint.a1", group: .checkpoints, goal: .checkpoint(.a1), symbol: "flag"),
        Achievement(id: "checkpoint.a2", group: .checkpoints, goal: .checkpoint(.a2), symbol: "flag.fill"),
        Achievement(id: "checkpoint.b1", group: .checkpoints, goal: .checkpoint(.b1), symbol: "flag.2.crossed"),
        Achievement(
            id: "checkpoint.b2", group: .checkpoints, goal: .checkpoint(.b2), symbol: "flag.checkered"),
        Achievement(id: "reviews.100", group: .reviews, goal: .reviews(100), symbol: "checkmark.circle"),
        Achievement(id: "reviews.1000", group: .reviews, goal: .reviews(1000), symbol: "checkmark.seal"),
        Achievement(id: "reviews.10000", group: .reviews, goal: .reviews(10000), symbol: "rosette"),
        Achievement(id: "stories.1", group: .reading, goal: .stories(1), symbol: "book"),
        Achievement(id: "stories.10", group: .reading, goal: .stories(10), symbol: "book.fill"),
        Achievement(id: "stories.50", group: .reading, goal: .stories(50), symbol: "books.vertical.fill"),
        Achievement(
            id: "unit.first", group: .path, goal: .units(1), symbol: "point.topleft.down.to.point.bottomright.curvepath"
        ),
        Achievement(id: "unit.perfect", group: .path, goal: .perfectUnit, symbol: "star"),
        Achievement(id: "days.7", group: .path, goal: .studyDays(7), symbol: "calendar"),
    ]

    public static let byID: [String: Achievement] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

/// How far the learner is towards one achievement.
public struct AchievementProgress: Sendable, Equatable {
    public var current: Int
    public var target: Int

    public init(current: Int, target: Int) {
        self.current = min(current, target)
        self.target = max(target, 1)
    }

    public var isMet: Bool { current >= target }
    public var fraction: Double { Double(current) / Double(target) }
}

/// Measures achievements against the derived state. The counts that need the whole library are taken
/// once, so checking all achievements after each answer stays cheap.
public struct AchievementMeter: Sendable {
    private let state: LearnerState
    /// Learned NGSL words by rank (sorted ranks of learned words) and all NGSL ranks.
    private let learnedRanks: [Int]
    private let ngslRanks: [Int]
    private let learnedByKind: [ItemKind: Int]
    private let totalByKind: [ItemKind: Int]

    public init(state: LearnerState, library: ContentLibrary) {
        self.state = state
        var learnedRanks: [Int] = []
        var ngslRanks: [Int] = []
        var learnedByKind: [ItemKind: Int] = [:]
        var totalByKind: [ItemKind: Int] = [:]
        for word in library.words {
            let learned = state.memory[word.id]?.isLearned == true
            totalByKind[word.kind, default: 0] += 1
            if learned { learnedByKind[word.kind, default: 0] += 1 }
            if word.kind == .word {
                ngslRanks.append(word.rank)
                if learned { learnedRanks.append(word.rank) }
            }
        }
        self.learnedRanks = learnedRanks
        self.ngslRanks = ngslRanks
        self.learnedByKind = learnedByKind
        self.totalByKind = totalByKind
    }

    public func progress(_ achievement: Achievement) -> AchievementProgress {
        switch achievement.goal {
        case .topWords(let rank):
            let target = ngslRanks.filter { $0 <= rank }.count
            return AchievementProgress(current: learnedRanks.filter { $0 <= rank }.count, target: target)
        case .allOfKind(let kind):
            return AchievementProgress(current: learnedByKind[kind] ?? 0, target: totalByKind[kind] ?? 0)
        case .streak(let days):
            return AchievementProgress(current: state.bestStreak, target: days)
        case .checkpoint(let level):
            return AchievementProgress(current: state.path.passedCheckpoints.contains(level) ? 1 : 0, target: 1)
        case .reviews(let count):
            return AchievementProgress(current: state.totalReviews, target: count)
        case .stories(let count):
            return AchievementProgress(current: state.stories.count, target: count)
        case .units(let count):
            return AchievementProgress(current: state.path.completedUnits.count, target: count)
        case .perfectUnit:
            return AchievementProgress(current: state.path.perfectUnits.isEmpty ? 0 : 1, target: 1)
        case .studyDays(let count):
            return AchievementProgress(current: state.days.values.filter { $0.xp > 0 }.count, target: count)
        }
    }

    /// Achievements whose goal is met but that are not recorded as unlocked yet, in list order.
    public func newlyMet() -> [Achievement] {
        guard !ngslRanks.isEmpty else { return [] }
        return Achievement.all.filter { state.achievements[$0.id] == nil && progress($0).isMet }
    }
}

/// The player level: a smooth curve over total XP, shown in Profile (SPEC §12).
/// Level n starts at 25·(n−1)² XP: level 2 at 25, level 5 at 400, level 10 at 2,025, level 30 at 21,025.
public struct PlayerLevel: Sendable, Equatable {
    public static let xpUnit = 25

    public var level: Int
    /// XP earned since this level started.
    public var xpIntoLevel: Int
    /// XP between this level and the next.
    public var xpForLevel: Int

    public init(totalXP: Int) {
        let xp = max(0, totalXP)
        var level = Int((Double(xp) / Double(Self.xpUnit)).squareRoot()) + 1
        while level > 1, Self.startXP(of: level) > xp { level -= 1 }
        while Self.startXP(of: level + 1) <= xp { level += 1 }
        self.level = level
        xpIntoLevel = xp - Self.startXP(of: level)
        xpForLevel = Self.startXP(of: level + 1) - Self.startXP(of: level)
    }

    /// Total XP at which a level starts.
    public static func startXP(of level: Int) -> Int {
        let step = max(0, level - 1)
        return xpUnit * step * step
    }

    public var fraction: Double { Double(xpIntoLevel) / Double(max(xpForLevel, 1)) }
}
