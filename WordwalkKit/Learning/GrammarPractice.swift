import Foundation

extension EventType {
    public static let grammarAnswered = "grammar.answered"
}

/// The payload of `grammar.answered`: one answer in a grammar practice.
public struct GrammarAnswered: Codable, Sendable, Equatable {
    /// The topic id, for example `g.a1.to-be`.
    public var topic: String
    /// The exercise index within the topic.
    public var exercise: Int
    public var correct: Bool

    public init(topic: String, exercise: Int, correct: Bool) {
        self.topic = topic
        self.exercise = exercise
        self.correct = correct
    }
}

/// Grammar practice of one topic, derived from `grammar.answered` events.
public struct GrammarProgress: Sendable, Equatable {
    /// Exercises answered correctly at least once.
    public var correct: Set<Int> = []
    public var answers = 0
    /// The study day of the last answer.
    public var lastDay = Int.min
    /// Exercises answered correctly on `lastDay` (XP is given once per exercise per day).
    var correctToday: Set<Int> = []

    public init() {}

    /// The share of the topic's exercises answered correctly at least once, 0...1.
    public func completion(of topic: GrammarTopic) -> Double {
        guard !topic.exercises.isEmpty else { return 0 }
        let done = correct.filter { topic.exercises.indices.contains($0) }.count
        return Double(done) / Double(topic.exercises.count)
    }

    /// A topic is done once 80% of its exercises were answered correctly at least once.
    public func isDone(_ topic: GrammarTopic) -> Bool { completion(of: topic) >= 0.8 }
}

/// One run through a topic's exercises: every exercise once in a seeded order, then the mistakes again
/// until each is answered correctly or the learner stops.
public struct GrammarPractice: Sendable {
    public let topic: GrammarTopic
    public private(set) var queue: [Int]
    public private(set) var position = 0
    public private(set) var firstTryCorrect = 0
    public private(set) var answered = 0
    private var missed: Set<Int> = []

    public init(topic: GrammarTopic, seed: UInt64) {
        self.topic = topic
        var generator = SeededGenerator(seed: seed)
        queue = Array(topic.exercises.indices).shuffled(using: &generator)
    }

    public var current: Int? { queue.indices.contains(position) ? queue[position] : nil }
    public var exercise: GrammarExercise? { current.map { topic.exercises[$0] } }
    public var isFinished: Bool { current == nil }
    public var total: Int { topic.exercises.count }

    /// Records an answer to the current exercise; a wrong answer is asked again at the end (once).
    public mutating func answer(correct: Bool) {
        guard let index = current else { return }
        let firstTime = !missed.contains(index)
        if firstTime {
            answered += 1
            if correct { firstTryCorrect += 1 }
        }
        if !correct, firstTime {
            missed.insert(index)
            queue.append(index)
        }
    }

    public mutating func next() {
        if current != nil { position += 1 }
    }
}

/// SplitMix64: a small deterministic generator, so a practice order can be reproduced in tests.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
