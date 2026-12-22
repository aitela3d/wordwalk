import Foundation

/// Exercise kinds (SPEC §8). Raw values are stored in `review.graded` events: never change them.
public enum ExerciseKind: String, Codable, Sendable, CaseIterable {
    /// The first look at a new item: word, meaning, example, audio. Not graded.
    case intro
    /// English → Russian, 4 options. Only on the first exposure to a new item.
    case chooseMeaning
    /// Russian → English, typed. The main SRS exercise.
    case typeEnglish
    /// Listen → type the word.
    case listenType
    /// Type the missing word in an English sentence.
    case cloze

    public var isGraded: Bool { self != .intro }
}

public enum SessionMode: Sendable, Equatable {
    /// "Start walk": due reviews, then new items (SPEC §5).
    case walk
    case reviewsOnly
    case weakWords
    /// "Learn new" from a Words list (nil: the shared queue).
    case learnNew(WordList?)
}

/// One item chosen for a session.
public struct PlannedItem: Sendable, Equatable {
    public enum Stage: Sendable, Equatable {
        /// A due review: one correct answer finishes it.
        case review
        /// A new item never seen before: intro, then exercises.
        case fresh
        /// A new item started earlier today: continue where the learner stopped.
        case continuing(correct: Int, lastCorrect: Bool)
    }

    public var wordID: String
    public var stage: Stage

    public var isNew: Bool { stage != .review }
}

/// Builds the item list of a session from the derived learner state (SPEC §7.1, §5).
public enum SessionPlanner {
    public static let weakSessionSize = 20
    public static let learnNewMinimum = 5

    public static func plan(
        mode: SessionMode, library: ContentLibrary, state: LearnerState, today: Int, settings: AppSettings
    ) -> [PlannedItem] {
        var reviews: [(id: String, due: Int, stability: Double, rank: Int)] = []
        var continuing: [(item: PlannedItem, rank: Int)] = []
        for (id, card) in state.memory.cards {
            guard let word = library.word(id) else { continue }
            if card.firstReviewDay == today {
                if !state.isLearnedToday(id, today: today) {
                    let progress = state.itemDay(id, today: today)
                    let stage = PlannedItem.Stage.continuing(
                        correct: progress?.correct ?? 0, lastCorrect: progress?.lastCorrect ?? false)
                    continuing.append((PlannedItem(wordID: id, stage: stage), word.rank))
                }
                continue
            }
            let due = card.dueDay(retention: settings.desiredRetention, fsrs: state.memory.fsrs)
            if due <= today {
                reviews.append((id, due, card.stability, word.rank))
            }
        }
        // The id settles ties: a word and a contraction can share a rank, and a dictionary has no order of its own.
        reviews.sort { ($0.due, $0.stability, $0.rank, $0.id) < ($1.due, $1.stability, $1.rank, $1.id) }
        continuing.sort { ($0.rank, $0.item.wordID) < ($1.rank, $1.item.wordID) }
        let reviewItems = reviews.map { PlannedItem(wordID: $0.id, stage: .review) }
        let continuingItems = continuing.map(\.item)

        let introducedToday = state.introduced(on: today).count
        let quota = max(0, settings.newItemsPerDay - introducedToday)

        switch mode {
        case .walk:
            return reviewItems + continuingItems + freshItems(library, state, count: quota, list: nil)
        case .reviewsOnly:
            return reviewItems + continuingItems
        case .learnNew(let list):
            return continuingItems + freshItems(library, state, count: max(quota, learnNewMinimum), list: list)
        case .weakWords:
            let weak = state.memory.cards
                .filter { library.word($0.key) != nil && $0.value.reps > 0 && $0.value.firstReviewDay != today }
                .sorted { a, b in
                    if a.value.isWeak != b.value.isWeak { return a.value.isWeak }
                    return (a.value.stability, a.key) < (b.value.stability, b.key)
                }
                .filter { $0.value.isWeak || $0.value.lapses > 0 || $0.value.stability < Memory.learnedStability }
                .prefix(weakSessionSize)
            return weak.map { PlannedItem(wordID: $0.key, stage: .review) }
        }
    }

    private static func freshItems(_ library: ContentLibrary, _ state: LearnerState, count: Int, list: WordList?)
        -> [PlannedItem]
    {
        guard count > 0 else { return [] }
        var result: [PlannedItem] = []
        // Words added from a text ("Add to reviews") come first, unless a specific list was asked for.
        if list == nil {
            for id in state.queued where library.word(id) != nil {
                result.append(PlannedItem(wordID: id, stage: .fresh))
                if result.count == count { return result }
            }
            // Then the learner's own words, in the order they were added.
            for word in state.myWords
            where state.memory[word.id] == nil && library.word(word.id) != nil
                && !result.contains(where: { $0.wordID == word.id })
            {
                result.append(PlannedItem(wordID: word.id, stage: .fresh))
                if result.count == count { return result }
            }
        }
        let queued = Set(result.map(\.wordID))
        for word in library.words where state.memory[word.id] == nil && !queued.contains(word.id) {
            if let list, !list.contains(word) { continue }
            result.append(PlannedItem(wordID: word.id, stage: .fresh))
            if result.count == count { break }
        }
        return result
    }
}

/// One exercise in the queue.
public struct Exercise: Sendable, Equatable, Identifiable {
    public let id: Int
    public let wordID: String
    public let kind: ExerciseKind
    public let isNew: Bool
}

/// The order of exercises in a session, with in-session relearning (SPEC §7.1, §7.4):
/// - a review finishes with one correct answer; a wrong answer brings it back after a few other cards;
/// - a new item finishes when it has 2 correct answers and the last one was correct;
/// - the learner can stop at any moment: every answer is an event, so the next session resumes.
public struct SessionEngine: Sendable {
    /// Other exercises shown before an item comes back.
    public static let requeueGap = 3

    struct Progress: Sendable {
        var isNew: Bool
        var correct: Int
        var lastCorrect: Bool
        var answers = 0
        var done = false
    }

    public private(set) var queue: [Exercise] = []
    public private(set) var itemCount: Int
    public private(set) var doneCount = 0
    public private(set) var correctCount = 0
    public private(set) var answerCount = 0
    public private(set) var newLearned: [String] = []
    private var progress: [String: Progress] = [:]
    private var nextID = 0
    private let library: ContentLibrary
    private let reps: [String: Int]

    public init(items: [PlannedItem], library: ContentLibrary, memory: Memory) {
        self.library = library
        itemCount = items.count
        var reps: [String: Int] = [:]
        for item in items {
            reps[item.wordID] = memory[item.wordID]?.reps ?? 0
        }
        self.reps = reps
        for item in items {
            switch item.stage {
            case .review:
                progress[item.wordID] = Progress(isNew: false, correct: 0, lastCorrect: false)
                enqueue(item.wordID, kind: reviewKind(item.wordID), isNew: false)
            case .fresh:
                progress[item.wordID] = Progress(isNew: true, correct: 0, lastCorrect: false)
                enqueue(item.wordID, kind: .intro, isNew: true)
                enqueue(item.wordID, kind: .chooseMeaning, isNew: true)
            case .continuing(let correct, let lastCorrect):
                progress[item.wordID] = Progress(isNew: true, correct: correct, lastCorrect: lastCorrect)
                enqueue(item.wordID, kind: .typeEnglish, isNew: true)
            }
        }
    }

    public var current: Exercise? { queue.first }
    public var isFinished: Bool { queue.isEmpty }
    public var fractionDone: Double { itemCount == 0 ? 1 : Double(doneCount) / Double(itemCount) }

    /// The learner has seen the intro card.
    public mutating func introSeen() {
        guard let exercise = queue.first, exercise.kind == .intro else { return }
        queue.removeFirst()
    }

    /// "I know this" on a new card: the item leaves the session (an `item.known` event is recorded).
    public mutating func markKnown() {
        guard let exercise = queue.first else { return }
        queue.removeAll { $0.wordID == exercise.wordID }
        finish(exercise.wordID)
    }

    /// A synonym or a layout problem: not graded, the same exercise stays.
    public mutating func retrySame() {}

    /// Records the result of the current graded exercise and schedules what comes next.
    public mutating func answer(correct: Bool) {
        guard let exercise = queue.first, exercise.kind.isGraded, var item = progress[exercise.wordID] else { return }
        queue.removeFirst()
        item.answers += 1
        item.lastCorrect = correct
        answerCount += 1
        if correct {
            item.correct += 1
            correctCount += 1
        }
        progress[exercise.wordID] = item

        if item.isNew {
            if item.correct >= LearnerState.correctAnswersToLearn && correct {
                newLearned.append(exercise.wordID)
                finish(exercise.wordID)
            } else {
                let kind = correct ? followUpKind(exercise.wordID, attempt: item.answers) : .typeEnglish
                insert(exercise.wordID, kind: kind, isNew: true)
            }
        } else if correct {
            finish(exercise.wordID)
        } else {
            insert(exercise.wordID, kind: .typeEnglish, isNew: false)
        }
    }

    private mutating func finish(_ wordID: String) {
        guard var item = progress[wordID], !item.done else { return }
        item.done = true
        progress[wordID] = item
        doneCount += 1
    }

    private mutating func enqueue(_ wordID: String, kind: ExerciseKind, isNew: Bool) {
        queue.append(Exercise(id: nextID, wordID: wordID, kind: kind, isNew: isNew))
        nextID += 1
    }

    private mutating func insert(_ wordID: String, kind: ExerciseKind, isNew: Bool) {
        let exercise = Exercise(id: nextID, wordID: wordID, kind: kind, isNew: isNew)
        nextID += 1
        queue.insert(exercise, at: min(Self.requeueGap, queue.count))
    }

    /// Reviews rotate between typing, cloze and dictation; typing is the main exercise.
    private func reviewKind(_ wordID: String) -> ExerciseKind {
        guard let word = library.word(wordID) else { return .typeEnglish }
        let options: [ExerciseKind] = [.typeEnglish, .cloze, .typeEnglish, .listenType]
        return available(options[(word.rank + (reps[wordID] ?? 0)) % options.count], for: word)
    }

    private func followUpKind(_ wordID: String, attempt: Int) -> ExerciseKind {
        guard let word = library.word(wordID) else { return .typeEnglish }
        let options: [ExerciseKind] = [.typeEnglish, .cloze, .listenType]
        return available(options[(word.rank + attempt) % options.count], for: word)
    }

    private func available(_ kind: ExerciseKind, for word: Word) -> ExerciseKind {
        if kind == .cloze, Cloze.make(for: word) == nil { return .typeEnglish }
        return kind
    }
}
