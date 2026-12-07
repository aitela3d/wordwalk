import Foundation

/// One unit of the Path (SPEC §9): one grammar topic and the unit's slice of the shared queue.
public struct PathUnit: Sendable, Identifiable, Hashable {
    /// Stable across content updates: built from the grammar topic id (`g.a1.to-be` → `u.a1.to-be`).
    public let id: String
    /// 1...N, for display.
    public let number: Int
    public let level: Level
    public let topicID: String
    /// Words, Spoken extras, phrases and contractions in queue order.
    public let itemIDs: [String]

    public init(id: String, number: Int, level: Level, topicID: String, itemIDs: [String]) {
        self.id = id
        self.number = number
        self.level = level
        self.topicID = topicID
        self.itemIDs = itemIDs
    }
}

/// The whole Path, built deterministically from the content: one unit per grammar topic; each level's
/// part of the shared queue (SPEC §6.5 rank ranges) is split evenly over that level's units (D-034).
public struct PathPlan: Sendable {
    /// A chest comes after every 3 units and after every checkpoint (SPEC §9).
    public static let unitsPerChest = 3

    public let units: [PathUnit]
    private let indexByID: [String: Int]

    public init(units: [PathUnit]) {
        self.units = units
        indexByID = Dictionary(units.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public static let empty = PathPlan(units: [])

    public static func make(library: ContentLibrary) -> PathPlan {
        var units: [PathUnit] = []
        for level in Level.allCases {
            let topics = library.grammarTopics(at: level)
            guard !topics.isEmpty else { continue }
            let items = library.words.filter { $0.level == level }
            for (index, topic) in topics.enumerated() {
                let start = items.count * index / topics.count
                let end = items.count * (index + 1) / topics.count
                units.append(
                    PathUnit(
                        id: unitID(forTopic: topic.id), number: units.count + 1, level: level, topicID: topic.id,
                        itemIDs: items[start..<end].map(\.id)))
            }
        }
        return PathPlan(units: units)
    }

    static func unitID(forTopic topicID: String) -> String {
        topicID.hasPrefix("g.") ? "u." + topicID.dropFirst(2) : "u." + topicID
    }

    public func unit(_ id: String) -> PathUnit? { indexByID[id].map { units[$0] } }

    public func index(of id: String) -> Int? { indexByID[id] }

    public func units(at level: Level) -> [PathUnit] { units.filter { $0.level == level } }

    public var levels: [Level] { Level.allCases.filter { level in units.contains { $0.level == level } } }

    /// The chest that follows a unit, if any.
    public func chest(after unit: PathUnit) -> String? {
        unit.number % Self.unitsPerChest == 0 ? "chest.\(unit.id)" : nil
    }

    public static func checkpointChest(_ level: Level) -> String { "chest.checkpoint.\(level.rawValue.lowercased())" }
}

// MARK: - Events

extension EventType {
    /// A unit review was finished (passed or not).
    public static let unitTested = "unit.tested"
    /// A level checkpoint was finished (passed or not).
    public static let checkpointTested = "checkpoint.tested"
    public static let chestOpened = "chest.opened"
}

public struct UnitTested: Codable, Sendable, Equatable {
    public var unit: String
    /// The share of right answers, 0...1.
    public var score: Double
    public var passed: Bool
    public var perfect: Bool

    public init(unit: String, score: Double, passed: Bool, perfect: Bool) {
        self.unit = unit
        self.score = score
        self.passed = passed
        self.perfect = perfect
    }
}

public struct CheckpointTested: Codable, Sendable, Equatable {
    public var level: Level
    public var score: Double
    public var passed: Bool

    public init(level: Level, score: Double, passed: Bool) {
        self.level = level
        self.score = score
        self.passed = passed
    }
}

public struct ChestOpened: Codable, Sendable, Equatable {
    public var chest: String

    public init(chest: String) {
        self.chest = chest
    }
}

/// What the event log says about the Path. Rewards are given once (D-035).
public struct PathRecord: Sendable, Equatable {
    public static let passMark = 0.8
    public static let xpUnitCompleted = 50
    public static let xpPerfectUnit = 20
    public static let xpCheckpointPassed = 200
    public static let xpChest = 30

    public var completedUnits: Set<String> = []
    public var perfectUnits: Set<String> = []
    public var bestUnitScore: [String: Double] = [:]
    public var passedCheckpoints: Set<Level> = []
    public var bestCheckpointScore: [Level: Double] = [:]
    /// In the order they were opened: the first four unlock the remaining accent colors.
    public var openedChests: [String] = []

    public init() {}

    /// Applies a result and returns the XP it earns.
    mutating func apply(_ result: UnitTested) -> Int {
        bestUnitScore[result.unit] = max(bestUnitScore[result.unit] ?? 0, result.score)
        var xp = 0
        if result.passed, completedUnits.insert(result.unit).inserted {
            xp += Self.xpUnitCompleted
        }
        if result.passed, result.perfect, perfectUnits.insert(result.unit).inserted {
            xp += Self.xpPerfectUnit
        }
        return xp
    }

    mutating func apply(_ result: CheckpointTested) -> Int {
        bestCheckpointScore[result.level] = max(bestCheckpointScore[result.level] ?? 0, result.score)
        return result.passed && passedCheckpoints.insert(result.level).inserted ? Self.xpCheckpointPassed : 0
    }

    mutating func apply(_ opened: ChestOpened) -> Int {
        guard !openedChests.contains(opened.chest) else { return 0 }
        openedChests.append(opened.chest)
        return Self.xpChest
    }

    /// The free accents plus one more for each of the first chests (SPEC §12: 6 colors in total, D-044).
    public var unlockedAccents: [AccentChoice] {
        Array(AccentChoice.pickerOrder.prefix(AccentChoice.free.count + openedChests.count))
    }
}
