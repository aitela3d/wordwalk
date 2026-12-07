import Foundation

@testable import WordwalkKit

/// A small word for tests. Rank decides band and level.
func testWord(
    _ lemma: String, rank: Int, pos: [PartOfSpeech] = [.noun], ru: String? = nil, synonyms: [String] = [],
    example: String? = nil
) -> Word {
    Word(
        id: "w.\(lemma)",
        kind: .word,
        lemma: lemma,
        rank: rank,
        freq: max(1, 3000 - rank),
        pos: pos,
        meanings: [Word.Meaning(ru: ru ?? "значение \(rank)", hint: "подсказка")],
        forms: [lemma, lemma + "s"],
        collocations: [],
        synonyms: synonyms,
        examples: [
            Word.Example(
                en: example ?? "I see the \(lemma) here.", ru: "Я вижу это здесь.", enTatoeba: nil, ruTatoeba: nil)
        ],
        definition: "a test word",
        tags: [],
        verb: nil
    )
}

/// A library with `count` words named "word1", "word2", … ranked 1…count, each with its own meaning.
func testLibrary(count: Int) -> ContentLibrary {
    ContentLibrary(words: (1...count).map { testWord("word\($0)", rank: $0, ru: russianName($0)) })
}

/// 20 → "смыслвa": a distinct Cyrillic word for every number.
func russianName(_ number: Int) -> String {
    let letters = Array("абвгдежзик")
    return "смысл" + String(String(number).compactMap { $0.wholeNumberValue.map { letters[$0] } })
}

/// A phrase for tests: "p.give-up" with all its forms.
func testPhrase(
    _ lemma: String, rank: Int, forms: [String]? = nil, category: ItemCategory = .phrasal, example: String
) -> Word {
    var word = testWord(lemma, rank: rank, pos: category == .phrasal ? [.verb] : [], example: example)
    word.id = "p." + lemma.replacingOccurrences(of: " ", with: "-")
    word.kind = .phrase
    word.forms = forms ?? [lemma]
    word.category = category
    word.register = .neutral
    return word
}

/// A contraction for tests: "c.won't" → "will not".
func testContraction(_ lemma: String, full: [String], rank: Int, register: Register = .neutral) -> Word {
    var word = testWord(lemma, rank: rank, pos: [], example: "Yes, \(lemma) is here.")
    word.id = "c." + lemma.lowercased()
    word.kind = .contraction
    word.forms = [lemma.lowercased()]
    word.category = register == .neutral ? .standard : .reduction
    word.register = register
    word.full = full
    return word
}
