import Foundation

/// The state of one unit, derived from memory, grammar practice and unit reviews.
public struct UnitProgress: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case locked
        case available
        case completed
    }

    public var status: Status
    /// Items with a memory state (learned anywhere, or known from placement).
    public var introduced: Int
    public var total: Int
    public var grammarCompletion: Double
    public var grammarDone: Bool
    public var bestScore: Double?
    public var perfect: Bool
    /// The unit's story (phase 6); nil when the content has none.
    public var storyID: String? = nil
    public var storyRead = false

    public var wordsDone: Bool { introduced >= total }
    /// The unit review opens once the words are introduced and the grammar is practiced.
    public var canTakeReview: Bool { status != .locked && wordsDone && grammarDone }

    /// Words, grammar, the story and the review count equally. The story does not lock the review: it
    /// is suggested before it (D-037).
    public var fraction: Double {
        if status == .completed { return 1 }
        let words = total == 0 ? 1 : Double(introduced) / Double(total)
        guard storyID != nil else { return (words + grammarCompletion) / 3 }
        return (words + grammarCompletion + (storyRead ? 1 : 0)) / 4
    }
}

public enum ChestState: Sendable, Equatable {
    case locked
    case ready
    case opened
}

/// The next thing to do in the current unit.
public enum PathStep: Sendable, Equatable {
    case learnWords(PathUnit)
    case practiceGrammar(PathUnit)
    case readStory(PathUnit)
    case review(PathUnit)
    case checkpoint(Level)
}

/// Where the learner is on the Path (SPEC §9, §7.2):
/// - units unlock linearly; the current unit is the first one, from the start point on, that is not
///   completed;
/// - the start point skips units whose words are mostly learned or known (85%, as in placement) and the
///   levels of passed checkpoints;
/// - every unit up to the current one is open.
public struct PathProgress: Sendable {
    public static let mostlyKnown = 0.85

    public let plan: PathPlan
    public let units: [String: UnitProgress]
    /// The index of the unit to continue; nil when every unit from the start point on is completed.
    public let currentIndex: Int?
    private let record: PathRecord

    public init(plan: PathPlan, library: ContentLibrary, state: LearnerState) {
        self.plan = plan
        record = state.path
        var known: [Int] = []
        var learned: [Int] = []
        for unit in plan.units {
            known.append(unit.itemIDs.filter { state.memory[$0] != nil }.count)
            learned.append(unit.itemIDs.filter { state.memory[$0]?.isLearned == true }.count)
        }
        // Only learned or known words skip a unit: words just introduced in the unit do not.
        var vocabularyStart = 0
        while vocabularyStart < plan.units.count, !plan.units[vocabularyStart].itemIDs.isEmpty,
            Double(learned[vocabularyStart]) / Double(plan.units[vocabularyStart].itemIDs.count) >= Self.mostlyKnown
        {
            vocabularyStart += 1
        }
        var checkpointStart = 0
        if let passed = state.path.passedCheckpoints.max() {
            checkpointStart = plan.units.firstIndex { $0.level > passed } ?? plan.units.count
        }
        let start = max(vocabularyStart, checkpointStart)
        let current = plan.units.indices.first { $0 >= start && !state.path.completedUnits.contains(plan.units[$0].id) }
        currentIndex = current
        let openThrough = current ?? plan.units.count - 1

        var result: [String: UnitProgress] = [:]
        for (index, unit) in plan.units.enumerated() {
            let completed = state.path.completedUnits.contains(unit.id)
            let topic = library.grammarTopic(unit.topicID)
            let grammar = state.grammarProgress(unit.topicID)
            let completion = topic.map { grammar?.completion(of: $0) ?? 0 } ?? 1
            result[unit.id] = UnitProgress(
                status: completed ? .completed : index <= openThrough ? .available : .locked,
                introduced: known[index],
                total: unit.itemIDs.count,
                grammarCompletion: completion,
                grammarDone: topic.map { grammar?.isDone($0) ?? false } ?? true,
                bestScore: state.path.bestUnitScore[unit.id],
                perfect: state.path.perfectUnits.contains(unit.id),
                storyID: library.story(forUnit: unit.id)?.id,
                storyRead: library.story(forUnit: unit.id).map { state.stories[$0.id] != nil } ?? false)
        }
        units = result
    }

    public var currentUnit: PathUnit? { currentIndex.map { plan.units[$0] } }

    /// The level the learner is working on (the last level once everything is done).
    public var currentLevel: Level? { currentUnit?.level ?? plan.levels.last }

    public func progress(_ unit: PathUnit) -> UnitProgress {
        units[unit.id]
            ?? UnitProgress(
                status: .locked, introduced: 0, total: unit.itemIDs.count, grammarCompletion: 0, grammarDone: false,
                bestScore: nil, perfect: false)
    }

    /// A checkpoint can be taken for the current level or any earlier one (to skip ahead or to retake).
    public func checkpointAvailable(_ level: Level) -> Bool {
        guard let current = currentLevel else { return false }
        return level <= current
    }

    public func checkpointPassed(_ level: Level) -> Bool { record.passedCheckpoints.contains(level) }

    public func checkpointBest(_ level: Level) -> Double? { record.bestCheckpointScore[level] }

    public func chestState(_ chest: String) -> ChestState {
        if record.openedChests.contains(chest) { return .opened }
        if chest.hasPrefix("chest.checkpoint.") {
            let level = plan.levels.first { PathPlan.checkpointChest($0) == chest }
            return level.map { checkpointPassed($0) } == true ? .ready : .locked
        }
        let unitID = String(chest.dropFirst("chest.".count))
        return record.completedUnits.contains(unitID) ? .ready : .locked
    }

    /// Chests that can be opened now, in Path order.
    public var readyChests: [String] {
        var chests: [String] = []
        for level in plan.levels {
            for unit in plan.units(at: level) {
                if let chest = plan.chest(after: unit) { chests.append(chest) }
            }
            chests.append(PathPlan.checkpointChest(level))
        }
        return chests.filter { chestState($0) == .ready }
    }

    /// "Continue path": the next step of the current unit, or the checkpoint at the end of a level.
    public var nextStep: PathStep? {
        guard let unit = currentUnit else {
            if let level = plan.levels.last(where: { !checkpointPassed($0) }) { return .checkpoint(level) }
            return nil
        }
        // At the first unit of a new level, the previous level's checkpoint comes first when it is not passed
        // and every unit of that level is completed.
        if let index = currentIndex, index > 0 {
            let previous = plan.units[index - 1].level
            if previous != unit.level, !checkpointPassed(previous),
                plan.units(at: previous).allSatisfy({ record.completedUnits.contains($0.id) })
            {
                return .checkpoint(previous)
            }
        }
        let progress = progress(unit)
        if !progress.wordsDone { return .learnWords(unit) }
        if !progress.grammarDone { return .practiceGrammar(unit) }
        if progress.storyID != nil, !progress.storyRead { return .readStory(unit) }
        return .review(unit)
    }
}
