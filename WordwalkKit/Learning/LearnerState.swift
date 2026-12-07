import Foundation

/// Everything derived from the event log for learning: memory states, XP per day, daily goals, accuracy
/// and today's per-item progress. Built by replaying events in `(ts, uuid)` order, then updated with
/// each new event; the result never depends on how the events arrived (SPEC §15).
public struct LearnerState: Sendable {
    public static let xpPerCorrectReview = 2
    public static let xpPerNewItemLearned = 5
    /// A new item counts as learned on its first day after this many correct answers (SPEC §7.4).
    public static let correctAnswersToLearn = 2
    /// SPEC §12: a story read, once per story.
    public static let xpPerStoryRead = 20

    public struct DayStats: Sendable, Equatable {
        public var xp = 0
        public var correct = 0
        public var answers = 0
        /// The daily goal in effect at the last activity of the day.
        public var goal = 50
    }

    /// Progress of one item on its most recent study day.
    public struct ItemDay: Sendable, Equatable {
        public var day: Int
        public var correct = 0
        public var answers = 0
        public var lastCorrect = false
    }

    public private(set) var memory: Memory
    public private(set) var days: [Int: DayStats] = [:]
    public private(set) var itemDays: [String: ItemDay] = [:]
    public private(set) var totalReviews = 0
    /// Grammar practice per topic id.
    public private(set) var grammar: [String: GrammarProgress] = [:]
    /// Unit reviews, checkpoints and chests.
    public private(set) var path = PathRecord()
    /// Stories read, by story id.
    public private(set) var stories: [String: StoryRecord] = [:]
    /// The learner's own words, in the order they were first added.
    public var myWords: [MyWord] { myWordOrder.compactMap { myWordsByID[$0] } }
    private var myWordOrder: [String] = []
    private var myWordsByID: [String: MyWord] = [:]
    /// Unlocked achievements: id → study day of the unlock (the earliest, if recorded twice).
    public private(set) var achievements: [String: Int] = [:]
    /// Items the learner asked to learn soon ("Add to reviews"), oldest first; introduced ones drop out.
    public var queued: [String] { queuedOrder.filter { memory[$0] == nil } }
    private var queuedOrder: [String] = []
    /// The last placement result; nil until the test is finished or skipped.
    public private(set) var placement: PlacementCompleted?
    private var goal = AppSettings().dailyGoalXP

    public init(fsrs: FSRS = FSRS()) {
        memory = Memory(fsrs: fsrs)
    }

    public init(replaying events: [Event], fsrs: FSRS = FSRS()) {
        self.init(fsrs: fsrs)
        for event in events {
            apply(event)
        }
    }

    public mutating func apply(_ event: Event) {
        switch event.type {
        case EventType.settingChanged:
            if let change = try? event.decodePayload(SettingChange.self),
                change.key == AppSettings.Key.dailyGoalXP.rawValue,
                let value = change.value.intValue, AppSettings.dailyGoalOptions.contains(Int(value))
            {
                goal = Int(value)
            }
        case EventType.reviewGraded:
            guard let review = try? event.decodePayload(ReviewGraded.self) else { return }
            let day = event.studyDay
            let wasNew = memory[review.item] == nil || memory[review.item]?.firstReviewDay == nil
            memory.apply(event)
            record(review, day: day, firstDay: wasNew ? day : memory[review.item]?.firstReviewDay)
        case EventType.itemKnown:
            memory.apply(event)
        case EventType.grammarAnswered:
            if let answer = try? event.decodePayload(GrammarAnswered.self) {
                record(answer, day: event.studyDay)
            }
        case EventType.unitTested:
            if let result = try? event.decodePayload(UnitTested.self) {
                addXP(path.apply(result), day: event.studyDay)
            }
        case EventType.checkpointTested:
            if let result = try? event.decodePayload(CheckpointTested.self) {
                addXP(path.apply(result), day: event.studyDay)
            }
        case EventType.chestOpened:
            if let opened = try? event.decodePayload(ChestOpened.self) {
                addXP(path.apply(opened), day: event.studyDay)
            }
        case EventType.storyRead:
            if let read = try? event.decodePayload(StoryRead.self) {
                record(read, day: event.studyDay)
            }
        case EventType.itemQueued:
            if let queued = try? event.decodePayload(ItemQueued.self), !queuedOrder.contains(queued.item) {
                queuedOrder.append(queued.item)
            }
        case EventType.myWordAdded:
            if let added = try? event.decodePayload(MyWordAdded.self),
                MyWords.isValid(en: added.en, ru: added.ru), added.id == MyWords.id(for: added.en)
            {
                if myWordsByID[added.id] == nil { myWordOrder.append(added.id) }
                myWordsByID[added.id] = MyWord(id: added.id, en: added.en, ru: added.ru, example: added.example)
            }
        case EventType.myWordRemoved:
            if let removed = try? event.decodePayload(MyWordRemoved.self) {
                myWordsByID[removed.id] = nil
                myWordOrder.removeAll { $0 == removed.id }
            }
        case EventType.achievementUnlocked:
            if let unlocked = try? event.decodePayload(AchievementUnlocked.self) {
                let day = event.studyDay
                achievements[unlocked.achievement] = min(achievements[unlocked.achievement] ?? day, day)
            }
        case EventType.placementCompleted:
            if let result = try? event.decodePayload(PlacementCompleted.self) {
                placement = result
            }
        default:
            return
        }
    }

    private mutating func record(_ review: ReviewGraded, day: Int, firstDay: Int?) {
        let correct = review.grade != .again
        var stats = days[day] ?? DayStats()
        stats.answers += 1
        stats.goal = goal
        totalReviews += 1

        var itemDay = itemDays[review.item].flatMap { $0.day == day ? $0 : nil } ?? ItemDay(day: day)
        itemDay.answers += 1
        itemDay.lastCorrect = correct
        if correct {
            itemDay.correct += 1
            stats.correct += 1
            stats.xp += Self.xpPerCorrectReview
            if firstDay == day, itemDay.correct == Self.correctAnswersToLearn {
                stats.xp += Self.xpPerNewItemLearned
            }
        }
        itemDays[review.item] = itemDay
        days[day] = stats
    }

    /// The first read of a story gives XP; later reads only keep the best score.
    private mutating func record(_ read: StoryRead, day: Int) {
        var record = stories[read.story] ?? StoryRecord()
        if record.firstDay == nil {
            record.firstDay = day
            addXP(Self.xpPerStoryRead, day: day)
        }
        record.reads += 1
        record.bestCorrect = max(record.bestCorrect, read.correct)
        record.total = read.total
        stories[read.story] = record
    }

    /// Bonus XP (units, checkpoints, chests, stories) counts toward the day's goal but not toward accuracy.
    private mutating func addXP(_ xp: Int, day: Int) {
        guard xp > 0 else { return }
        var stats = days[day] ?? DayStats()
        stats.xp += xp
        stats.goal = goal
        days[day] = stats
    }

    /// A grammar answer counts like a review for accuracy and the daily goal. XP is given once per
    /// exercise per study day, so repeating the same practice cannot farm XP (D-031).
    private mutating func record(_ answer: GrammarAnswered, day: Int) {
        var stats = days[day] ?? DayStats()
        stats.answers += 1
        stats.goal = goal
        var progress = grammar[answer.topic] ?? GrammarProgress()
        if progress.lastDay != day {
            progress.correctToday = []
        }
        progress.answers += 1
        progress.lastDay = day
        if answer.correct {
            stats.correct += 1
            progress.correct.insert(answer.exercise)
            if progress.correctToday.insert(answer.exercise).inserted {
                stats.xp += Self.xpPerCorrectReview
            }
        }
        grammar[answer.topic] = progress
        days[day] = stats
    }

    // MARK: Queries

    public func xp(on day: Int) -> Int { days[day]?.xp ?? 0 }

    public var totalXP: Int { days.values.reduce(0) { $0 + $1.xp } }

    public var playerLevel: PlayerLevel { PlayerLevel(totalXP: totalXP) }

    /// SPEC §12: a streak day counts when the daily goal is met.
    public func goalMet(on day: Int) -> Bool {
        guard let stats = days[day] else { return false }
        return stats.xp >= stats.goal
    }

    /// Consecutive goal days ending today, or yesterday while today's goal is not met yet.
    public func currentStreak(today: Int) -> Int {
        var day = goalMet(on: today) ? today : today - 1
        var count = 0
        while goalMet(on: day) {
            count += 1
            day -= 1
        }
        return count
    }

    /// The longest streak ever (kept forever, SPEC §12).
    public var bestStreak: Int {
        let met = days.keys.filter { goalMet(on: $0) }.sorted()
        var best = 0
        var run = 0
        var previous: Int?
        for day in met {
            run = previous == day - 1 ? run + 1 : 1
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// True when a streak of at least one day ended before today (Biscuit is sad, SPEC §12).
    public func streakWasLost(today: Int) -> Bool {
        !goalMet(on: today - 1) && goalMet(on: today - 2)
    }

    /// Share of correct answers over the last `days` study days, or nil without answers.
    public func accuracy(lastDays count: Int, today: Int) -> Double? {
        var correct = 0
        var answers = 0
        for day in (today - count + 1)...today {
            correct += days[day]?.correct ?? 0
            answers += days[day]?.answers ?? 0
        }
        return answers == 0 ? nil : Double(correct) / Double(answers)
    }

    /// Items first graded today.
    public func introduced(on day: Int) -> [String] {
        memory.cards.compactMap { $0.value.firstReviewDay == day ? $0.key : nil }
    }

    /// A new item is learned for today once it has 2 correct answers and the last one was correct.
    public func isLearnedToday(_ item: String, today: Int) -> Bool {
        guard let itemDay = itemDays[item], itemDay.day == today else { return false }
        return itemDay.correct >= Self.correctAnswersToLearn && itemDay.lastCorrect
    }

    public func grammarProgress(_ topic: String) -> GrammarProgress? { grammar[topic] }

    public func itemDay(_ item: String, today: Int) -> ItemDay? {
        itemDays[item].flatMap { $0.day == today ? $0 : nil }
    }
}
