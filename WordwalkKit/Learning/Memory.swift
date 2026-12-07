import Foundation

/// Event types of the learning engine. The strings are stored in the event log: never change them.
extension EventType {
    /// One graded answer to an exercise. Payload: `ReviewGraded`.
    public static let reviewGraded = "review.graded"
    /// "I know this" on a new card, or a word the placement test found known. Payload: `ItemKnown`.
    public static let itemKnown = "item.known"
}

public struct ReviewGraded: Codable, Sendable, Equatable {
    public var item: String
    public var grade: Grade
    /// The exercise that produced the grade (`ExerciseKind` raw value); kept for stats.
    public var exercise: String
    /// Answer time in milliseconds, when measured.
    public var ms: Int?

    public init(item: String, grade: Grade, exercise: String, ms: Int? = nil) {
        self.item = item
        self.grade = grade
        self.exercise = exercise
        self.ms = ms
    }
}

public struct ItemKnown: Codable, Sendable, Equatable {
    public enum Source: String, Codable, Sendable {
        case button
        case placement
    }

    public var item: String
    public var source: Source

    public init(item: String, source: Source) {
        self.item = item
        self.source = source
    }
}

/// The memory state of one item, derived from its events (SPEC §7.1: one state per item, shared by
/// every section).
public struct CardState: Sendable, Equatable {
    public var stability: Double
    public var difficulty: Double
    /// Study day of the last review or "known" mark.
    public var lastDay: Int
    /// Study day of the first graded review; nil when the item was only marked known.
    public var firstReviewDay: Int?
    public var reps: Int
    public var lapses: Int
    public var lastGrade: Grade
    /// Deterministic fuzz in [0, 1), taken from the last event's UUID.
    public var fuzz: Double
    /// Marked "I know this" (button or placement) and not forgotten since.
    public var markedKnown = false

    /// SPEC §11: "learned" means a stability of at least 21 days. Words the learner marked as known
    /// count too, until an answer shows they were forgotten (D-024).
    public var isLearned: Bool { stability >= Memory.learnedStability || markedKnown }
    /// SPEC §7.1: 6 or more lapses make an item a leech, tagged `weak`.
    public var isWeak: Bool { lapses >= Memory.leechLapses }

    /// The study day the item is due. An item last graded Again stays due on that day.
    public func dueDay(retention: Double, fsrs: FSRS = FSRS()) -> Int {
        if lastGrade == .again { return lastDay }
        return lastDay + fsrs.scheduledDays(stability: stability, retention: retention, fuzz: fuzz)
    }
}

/// All card states, rebuilt by replaying the event log in `(ts, uuid)` order. Replays are deterministic,
/// so merged imports and restores always give the same schedule.
public struct Memory: Sendable {
    public static let learnedStability = 21.0
    public static let leechLapses = 6
    /// "I know this" and placement: an initial interval of about 10 days (SPEC §7.1, §7.2).
    public static let knownStability = 10.0

    public let fsrs: FSRS
    public private(set) var cards: [String: CardState] = [:]

    public init(fsrs: FSRS = FSRS()) {
        self.fsrs = fsrs
    }

    public init(replaying events: [Event], fsrs: FSRS = FSRS()) {
        self.fsrs = fsrs
        for event in events {
            apply(event)
        }
    }

    public subscript(item: String) -> CardState? { cards[item] }

    /// Applies one event. Unknown event types and unreadable payloads are ignored (kept in the log).
    public mutating func apply(_ event: Event) {
        switch event.type {
        case EventType.reviewGraded:
            guard let review = try? event.decodePayload(ReviewGraded.self) else { return }
            grade(review.item, review.grade, day: event.studyDay, fuzz: Self.fuzz(event.uuid))
        case EventType.itemKnown:
            guard let known = try? event.decodePayload(ItemKnown.self) else { return }
            let fuzz = Self.fuzz(event.uuid)
            // Placement can mark hundreds of words at once; spreading their first review over
            // 10-30 days avoids a wall of reviews on one day (D-019).
            let stability = known.source == .placement ? Self.knownStability * (1 + 2 * fuzz) : Self.knownStability
            markKnown(known.item, stability: stability, day: event.studyDay, fuzz: fuzz)
        default:
            return
        }
    }

    private mutating func grade(_ item: String, _ grade: Grade, day: Int, fuzz: Double) {
        guard var card = cards[item] else {
            cards[item] = CardState(
                stability: fsrs.initialStability(grade),
                difficulty: fsrs.initialDifficulty(grade),
                lastDay: day,
                firstReviewDay: day,
                reps: 1,
                lapses: 0,
                lastGrade: grade,
                fuzz: fuzz
            )
            return
        }
        let elapsed = day - card.lastDay
        if elapsed <= 0 {
            card.stability = fsrs.shortTermStability(card.stability, grade: grade)
        } else {
            let recall = fsrs.retrievability(elapsedDays: Double(elapsed), stability: card.stability)
            if grade == .again {
                card.stability = fsrs.forgetStability(
                    card.stability, difficulty: card.difficulty, retrievability: recall)
                card.lapses += 1
            } else {
                card.stability = fsrs.recallStability(
                    card.stability, difficulty: card.difficulty, retrievability: recall, grade: grade)
            }
        }
        if grade == .again { card.markedKnown = false }
        card.difficulty = fsrs.nextDifficulty(card.difficulty, grade: grade)
        card.lastDay = max(card.lastDay, day)
        card.firstReviewDay = card.firstReviewDay ?? day
        card.reps += 1
        card.lastGrade = grade
        card.fuzz = fuzz
        cards[item] = card
    }

    private mutating func markKnown(_ item: String, stability: Double, day: Int, fuzz: Double) {
        if var card = cards[item] {
            card.markedKnown = true
            guard card.stability < stability else {
                cards[item] = card
                return
            }
            card.stability = stability
            card.lastDay = max(card.lastDay, day)
            card.lastGrade = .good
            card.fuzz = fuzz
            cards[item] = card
        } else {
            cards[item] = CardState(
                stability: stability,
                difficulty: fsrs.initialDifficulty(.good),
                lastDay: day,
                firstReviewDay: nil,
                reps: 0,
                lapses: 0,
                lastGrade: .good,
                fuzz: fuzz,
                markedKnown: true
            )
        }
    }

    /// FNV-1a over the UUID text, mapped to [0, 1). Stable across runs and platforms.
    static func fuzz(_ uuid: String) -> Double {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in uuid.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return Double(hash >> 11) / Double(UInt64(1) << 53)
    }
}
