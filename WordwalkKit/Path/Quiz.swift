import Foundation

/// "Build the sentence from tiles" (SPEC §8, type 5): Russian → English with the sentence's words
/// shuffled; from A2 two distractor tiles are added.
public struct Tiles: Sendable, Equatable {
    public static let wordRange = 3...10

    public let wordID: String
    public let english: String
    public let russian: String
    /// The sentence words and the distractors, shuffled.
    public let tiles: [String]

    public static func make(wordID: String, example: Word.Example, distractors: [String], seed: Int) -> Tiles? {
        let words = example.en.split(separator: " ").map { token in
            String(token).trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:\"()…"))
        }.filter { !$0.isEmpty }
        guard wordRange.contains(words.count) else { return nil }
        let present = Set(words.map { $0.lowercased() })
        var extra: [String] = []
        for word in distractors where !present.contains(word.lowercased()) && !extra.contains(word) {
            extra.append(word)
            if extra.count == 2 { break }
        }
        return Tiles(
            wordID: wordID, english: example.en, russian: example.ru,
            tiles: Choices.shuffled(words + extra, seed: seed))
    }
}

/// One question of a unit review or a level checkpoint (SPEC §8, type 10: mixed, scored, no hints).
public enum QuizQuestion: Sendable, Equatable {
    /// Russian → English, typed.
    case typeEnglish(wordID: String)
    /// Type the missing word or phrase.
    case cloze(wordID: String, Cloze)
    case tiles(Tiles)
    /// A grammar exercise of a topic (choose the form or fix the mistake).
    case grammar(topicID: String, exercise: Int)
    /// A warm-up: match 5 English items with their Russian meanings. Not scored (SPEC §8, type 7).
    case matchPairs([String])

    public var isScored: Bool {
        if case .matchPairs = self { return false }
        return true
    }
}

public enum QuizBuilder {
    public struct Mix: Sendable, Equatable {
        public var typeEnglish: Int
        public var cloze: Int
        public var tiles: Int
        public var choose: Int
        public var fix: Int

        public var total: Int { typeEnglish + cloze + tiles + choose + fix }
    }

    /// 12 scored questions after a match-pairs warm-up.
    public static let unitMix = Mix(typeEnglish: 4, cloze: 2, tiles: 2, choose: 3, fix: 1)
    /// 30 scored questions over the whole level.
    public static let checkpointMix = Mix(typeEnglish: 10, cloze: 5, tiles: 5, choose: 7, fix: 3)
    public static let pairsCount = 5

    public static func unitReview(_ unit: PathUnit, library: ContentLibrary, seed: UInt64) -> [QuizQuestion] {
        let items = unit.itemIDs.compactMap(library.word)
        let topics = library.grammarTopic(unit.topicID).map { [$0] } ?? []
        var questions = build(items: items, topics: topics, mix: unitMix, level: unit.level, seed: seed)
        let pairs = matchPairs(items, seed: seed)
        if pairs.count == pairsCount {
            questions.insert(.matchPairs(pairs), at: 0)
        }
        return questions
    }

    public static func checkpoint(_ level: Level, plan: PathPlan, library: ContentLibrary, seed: UInt64)
        -> [QuizQuestion]
    {
        let units = plan.units(at: level)
        let items = units.flatMap(\.itemIDs).compactMap(library.word)
        let topics = units.compactMap { library.grammarTopic($0.topicID) }
        return build(items: items, topics: topics, mix: checkpointMix, level: level, seed: seed)
    }

    static func build(items: [Word], topics: [GrammarTopic], mix: Mix, level: Level, seed: UInt64)
        -> [QuizQuestion]
    {
        var generator = SeededGenerator(seed: seed)
        let pool = items.shuffled(using: &generator)
        var used: Set<String> = []
        var questions: [QuizQuestion] = []

        func take(_ count: Int, _ make: (Word) -> QuizQuestion?) {
            var taken = 0
            for word in pool where taken < count && !used.contains(word.id) {
                guard let question = make(word) else { continue }
                used.insert(word.id)
                questions.append(question)
                taken += 1
            }
        }

        take(mix.typeEnglish) { word in
            word.kind != .contraction && word.mainMeaning != nil ? .typeEnglish(wordID: word.id) : nil
        }
        take(mix.cloze) { word in Cloze.make(for: word).map { .cloze(wordID: word.id, $0) } }
        // Distractor tiles from A2 on: single words of the same part of the course.
        let distractors =
            level > .a1 ? pool.filter { !$0.lemma.contains(" ") && $0.kind != .contraction }.map(\.lemma) : []
        take(mix.tiles) { word in
            for (offset, example) in word.examples.enumerated() {
                let others = distractors.filter { $0 != word.lemma }.shuffled(using: &generator)
                if let tiles = Tiles.make(
                    wordID: word.id, example: example, distractors: others, seed: word.rank &+ offset)
                {
                    return .tiles(tiles)
                }
            }
            return nil
        }

        var choose: [QuizQuestion] = []
        var fix: [QuizQuestion] = []
        for topic in topics {
            for (index, exercise) in topic.exercises.enumerated() {
                switch exercise {
                case .choose: choose.append(.grammar(topicID: topic.id, exercise: index))
                case .fix: fix.append(.grammar(topicID: topic.id, exercise: index))
                }
            }
        }
        questions += choose.shuffled(using: &generator).prefix(mix.choose)
        questions += fix.shuffled(using: &generator).prefix(mix.fix)
        return questions.shuffled(using: &generator)
    }

    /// Five items with different Russian meanings, for the match-pairs warm-up.
    static func matchPairs(_ items: [Word], seed: UInt64) -> [String] {
        var generator = SeededGenerator(seed: seed &+ 1)
        var meanings: Set<String> = []
        var result: [String] = []
        for word in items.shuffled(using: &generator) where word.kind != .contraction {
            guard let meaning = word.mainMeaning?.ru.lowercased(), meanings.insert(meaning).inserted else { continue }
            result.append(word.id)
            if result.count == pairsCount { break }
        }
        return result
    }
}

extension Word {
    /// Accepted typed answers for "Russian → English": the lemma, listed variants, and "to …" for verbs.
    public var typedAnswers: [String] {
        let answers = [lemma] + (accepted ?? [])
        return pos.contains(.verb) ? answers + answers.map { "to " + $0 } : answers
    }
}
