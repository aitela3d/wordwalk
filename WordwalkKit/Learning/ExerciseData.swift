import Foundation

/// A cloze exercise built from one of the word's examples.
public struct Cloze: Sendable, Equatable {
    public static let blank = "_____"

    /// The sentence with the headword replaced by `blank`.
    public var sentence: String
    /// The removed word, as it appears in the sentence.
    public var answer: String
    public var translation: String

    /// Uses the first example where a form of the item appears as whole words. Forms may be phrases
    /// ("gave up") or contractions ("won't"); a word never matches inside a contraction ("I" in "I'm").
    public static func make(for word: Word) -> Cloze? {
        let forms = word.forms.map { Array($0.lowercased()) }.filter { !$0.isEmpty }
        for example in word.examples {
            let text = Array(example.en)
            let lower = text.map(folded)
            var best: (start: Int, length: Int)?
            for form in forms {
                guard let start = firstMatch(of: form, in: lower) else { continue }
                // The earliest match wins; at the same place, the longest form.
                if let current = best, (current.start, -current.length) <= (start, -form.count) { continue }
                best = (start, form.count)
            }
            if let best {
                let end = best.start + best.length
                let sentence = String(text[..<best.start]) + blank + String(text[end...])
                return Cloze(sentence: sentence, answer: String(text[best.start..<end]), translation: example.ru)
            }
        }
        return nil
    }

    /// Lowercase, with curly apostrophes as straight ones (one character for one character).
    private static func folded(_ character: Character) -> Character {
        if character == "\u{2019}" || character == "\u{2018}" { return "'" }
        let lower = character.lowercased()
        return lower.count == 1 ? Character(lower) : character
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character == "'"
    }

    private static func firstMatch(of form: [Character], in text: [Character]) -> Int? {
        guard form.count <= text.count else { return nil }
        for start in 0...(text.count - form.count) where text[start] == form[0] {
            let end = start + form.count
            guard Array(text[start..<end]) == form else { continue }
            let before = start > 0 ? text[start - 1] : " "
            let after = end < text.count ? text[end] : " "
            if !isWordCharacter(before), !isWordCharacter(after) { return start }
        }
        return nil
    }
}

/// Deterministic choices: the same seed always gives the same options (no flicker on redraw).
public enum Choices {
    /// Four Russian meanings for "choose the meaning": the right one and three distractors from nearby
    /// words with a shared part of speech and a different meaning.
    public static func meanings(
        for word: Word, in library: ContentLibrary, seed: Int
    ) -> (options: [String], correct: Int) {
        if word.kind == .contraction { return fullForms(for: word, in: library, seed: seed) }
        guard let right = word.mainMeaning?.ru else { return ([], 0) }
        let rightWords = Set(russianWords(right))
        let pos = Set(word.pos)
        // Phrases get phrase meanings as distractors, words get word meanings.
        let pool = library.words
            .filter { $0.id != word.id && $0.kind != .contraction && ($0.kind == .phrase) == (word.kind == .phrase) }
            .sorted { (abs($0.rank - word.rank), $0.rank) < (abs($1.rank - word.rank), $1.rank) }
        var picked: [String] = []
        var usedWords = rightWords
        for samePOSOnly in [true, false] {
            var skip = abs(seed) % 7
            for other in pool {
                guard picked.count < 3, let meaning = other.mainMeaning?.ru else { continue }
                if samePOSOnly, pos.isDisjoint(with: other.pos) { continue }
                let words = russianWords(meaning)
                if !usedWords.isDisjoint(with: words) || picked.contains(meaning) { continue }
                if skip > 0 {
                    skip -= 1
                    continue
                }
                picked.append(meaning)
                usedWords.formUnion(words)
            }
        }
        var options = picked + [right]
        options = shuffled(options, seed: seed)
        return (options, options.firstIndex(of: right) ?? 0)
    }

    /// "Choose the full form" for a contraction: its main full form and three from nearby contractions.
    static func fullForms(for word: Word, in library: ContentLibrary, seed: Int) -> (options: [String], correct: Int) {
        guard let right = word.mainFull else { return ([], 0) }
        let used = Set((word.full ?? []).map { $0.lowercased() })
        let pool = library.words
            .filter { $0.kind == .contraction && $0.id != word.id }
            .sorted { (abs($0.rank - word.rank), $0.id) < (abs($1.rank - word.rank), $1.id) }
        var candidates: [String] = []
        for full in pool.compactMap(\.mainFull)
        where !used.contains(full.lowercased()) && !candidates.contains(full) {
            candidates.append(full)
        }
        // The seed shifts the window a little, so the same distractors do not always come back.
        let offset = candidates.count > 3 ? abs(seed) % min(5, candidates.count - 2) : 0
        let picked = Array(candidates.dropFirst(offset).prefix(3))
        let options = shuffled(picked + [right], seed: seed)
        return (options, options.firstIndex(of: right) ?? 0)
    }

    private static func russianWords(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 }
    }

    /// A deterministic shuffle (linear congruential generator).
    public static func shuffled<T>(_ items: [T], seed: Int) -> [T] {
        var state = UInt64(truncatingIfNeeded: seed) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var result = items
        guard result.count > 1 else { return result }
        for index in stride(from: result.count - 1, to: 0, by: -1) {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let other = Int((state >> 33) % UInt64(index + 1))
            result.swapAt(index, other)
        }
        return result
    }
}

/// Words that sound the same. In dictation, a homophone is not an error: the learner is asked again.
public enum Homophones {
    static let groups: [[String]] = [
        ["know", "no"], ["knew", "new"], ["right", "write"], ["there", "their", "they're"], ["to", "too", "two"],
        ["for", "four"], ["hear", "here"], ["buy", "by", "bye"], ["son", "sun"], ["week", "weak"], ["one", "won"],
        ["sea", "see"], ["meet", "meat"], ["road", "rode"], ["whole", "hole"], ["piece", "peace"], ["eight", "ate"],
        ["hour", "our"], ["its", "it's"], ["your", "you're"], ["whose", "who's"], ["wait", "weight"],
        ["wear", "where"], ["weather", "whether"], ["break", "brake"], ["mail", "male"], ["plain", "plane"],
        ["sale", "sail"], ["tail", "tale"], ["flour", "flower"], ["pair", "pear"], ["fair", "fare"],
        ["steal", "steel"], ["board", "bored"], ["blue", "blew"], ["through", "threw"], ["way", "weigh"],
        ["role", "roll"], ["site", "sight", "cite"], ["principal", "principle"], ["band", "banned"],
        ["allowed", "aloud"], ["cell", "sell"], ["red", "read"], ["passed", "past"], ["higher", "hire"],
        ["die", "dye"], ["not", "knot"], ["night", "knight"], ["dear", "deer"], ["seen", "scene"],
    ]

    public static func areHomophones(_ a: String, _ b: String) -> Bool {
        let a = a.lowercased()
        let b = b.lowercased()
        return a != b && groups.contains { $0.contains(a) && $0.contains(b) }
    }
}
