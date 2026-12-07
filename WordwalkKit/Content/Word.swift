import Foundation

/// A CEFR level of the course (SPEC §6.5).
public enum Level: String, Codable, Sendable, CaseIterable, Comparable {
    case a1 = "A1"
    case a2 = "A2"
    case b1 = "B1"
    case b2 = "B2"

    public init(rank: Int) {
        switch rank {
        case ...500: self = .a1
        case ...1200: self = .a2
        case ...2000: self = .b1
        default: self = .b2
        }
    }

    public static func < (lhs: Level, rhs: Level) -> Bool {
        allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
    }

    /// SPEC §6.6: Russian is always visible at A1–A2, English first from B1.
    public var showsRussianFirst: Bool { self <= .a2 }
}

/// A frequency band of the NGSL (SPEC §6.4).
public enum Band: Int, Codable, Sendable, CaseIterable, Identifiable, Comparable {
    case top100 = 1
    case to300
    case to500
    case to1000
    case to1500
    case to2000
    case to2809

    public var id: Int { rawValue }

    public var ranks: ClosedRange<Int> {
        switch self {
        case .top100: 1...100
        case .to300: 101...300
        case .to500: 301...500
        case .to1000: 501...1000
        case .to1500: 1001...1500
        case .to2000: 1501...2000
        case .to2809: 2001...2809
        }
    }

    public init(rank: Int) {
        self = Band.allCases.first { $0.ranks.contains(rank) } ?? .to2809
    }

    /// "Top 100", "101–300", …
    public var title: String {
        self == .top100 ? "Top 100" : "\(ranks.lowerBound)–\(ranks.upperBound)"
    }

    public static func < (lhs: Band, rhs: Band) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// What kind of item a `Word` is (SPEC §6.2). All kinds share one schema and one memory queue.
public enum ItemKind: String, Codable, Sendable, CaseIterable {
    /// An NGSL word.
    case word
    /// A Spoken extra: an NGSL-Spoken word that is not in the NGSL.
    case spoken
    case phrase
    case contraction
    /// A word the learner added (My words).
    case mine
}

/// The list a phrase or contraction belongs to.
public enum ItemCategory: String, Codable, Sendable, CaseIterable {
    case phrasal, chunk, idiom
    /// Standard contractions: I'm, don't, won't…
    case standard
    /// Informal spoken reductions: gonna, wanna…
    case reduction
}

/// Where a phrase or contraction fits (SPEC §6.2). Very informal = "don't write it to clients".
public enum Register: String, Codable, Sendable, CaseIterable {
    case neutral
    case formal
    case informal
    case veryInformal = "very-informal"
}

public enum PartOfSpeech: String, Codable, Sendable, CaseIterable {
    case noun, verb, adjective, adverb, pronoun, preposition, conjunction, determiner, article, number,
        interjection, modal
}

/// One learnable item (SPEC §6.2–6.3): a word from `content/words/*.json`, a phrase or a contraction.
public struct Word: Codable, Sendable, Identifiable, Hashable {
    public struct Meaning: Codable, Sendable, Hashable {
        public var ru: String
        public var hint: String
    }

    public struct Collocation: Codable, Sendable, Hashable {
        public var en: String
        public var ru: String
    }

    public struct Example: Codable, Sendable, Hashable {
        public var en: String
        public var ru: String
        /// Tatoeba sentence ids, when the sentence comes from Tatoeba (attribution).
        public var enTatoeba: Int?
        public var ruTatoeba: Int?
    }

    public struct VerbForms: Codable, Sendable, Hashable {
        public var past: [String]
        public var participle: [String]
        public var irregular: Bool
    }

    public var id: String
    public var kind: ItemKind
    public var lemma: String
    /// The place in the single shared queue of new items (SPEC §6.5). For NGSL words, the NGSL rank.
    public var rank: Int
    /// Adjusted frequency per million words (NGSL stats); used for text coverage.
    public var freq: Int
    public var pos: [PartOfSpeech]
    public var meanings: [Meaning]
    /// Inflected forms that count as this word (lowercase), the lemma included.
    public var forms: [String]
    public var collocations: [Collocation]
    public var synonyms: [String]
    public var examples: [Example]
    public var definition: String
    public var tags: [String]
    public var verb: VerbForms?
    /// The rank in NGSL-Spoken, for Spoken extras and NGSL words tagged `spoken`.
    public var spokenRank: Int?
    public var category: ItemCategory?
    public var register: Register?
    /// Contractions: the full forms, main first ("he's" → he is, he has).
    public var full: [String]?
    /// A short Russian usage note (phrases, contractions).
    public var note: String?
    /// Other ways to type the same phrase that are accepted as correct.
    public var accepted: [String]?

    public var band: Band { Band(rank: rank) }
    public var level: Level { Level(rank: rank) }
    public var mainMeaning: Meaning? { meanings.first }
    public var isInformal: Bool { tags.contains("informal") }
    public var isSpoken: Bool { kind == .spoken || tags.contains("spoken") }
    public var isContraction: Bool { kind == .contraction }
    /// Contractions: the main full form ("won't" → "will not").
    public var mainFull: String? { full?.first }
}

struct WordFile: Codable, Sendable {
    var schema: Int
    var list: String
    var words: [Word]
}
