import Foundation

/// One topic of the grammar reference (SPEC §5 Grammar, §6.7): a Russian explanation, a table of the
/// pattern, examples, typical mistakes of Russian speakers and practice exercises.
public struct GrammarTopic: Codable, Sendable, Identifiable, Hashable {
    public struct Title: Codable, Sendable, Hashable {
        public var en: String
        public var ru: String
    }

    public struct Table: Codable, Sendable, Hashable {
        public var columns: [String]
        public var rows: [[String]]
        /// A short Russian note under the table.
        public var caption: String?
    }

    public struct Example: Codable, Sendable, Hashable {
        public var en: String
        public var ru: String
    }

    public struct Mistake: Codable, Sendable, Hashable {
        public var wrong: String
        public var right: String
        /// Why Russian speakers make this mistake, in Russian.
        public var note: String
    }

    /// `g.<level>.<slug>`, for example `g.a1.to-be`.
    public var id: String
    public var level: Level
    /// Position in the whole syllabus, 1...N; the Path links its units to topics in this order.
    public var order: Int
    public var title: Title
    /// One Russian sentence for the topic list.
    public var summary: String
    /// Russian paragraphs.
    public var explanation: [String]
    public var table: Table
    public var examples: [Example]
    public var mistakes: [Mistake]
    public var exercises: [GrammarExercise]
}

/// A grammar exercise (SPEC §8, type 6): pick the correct form, or fix the error.
public enum GrammarExercise: Codable, Sendable, Hashable {
    /// Pick the option that fills the gap (`___`) in the prompt.
    case choose(Choose)
    /// Type the sentence without the error.
    case fix(Fix)

    public struct Choose: Codable, Sendable, Hashable {
        public static let gap = "___"
        public var prompt: String
        public var options: [String]
        /// The index of the right option.
        public var answer: Int
        /// The Russian translation of the full sentence.
        public var ru: String
        /// Why the answer is right, in Russian.
        public var explain: String

        public var rightOption: String { options.indices.contains(answer) ? options[answer] : "" }
        /// The sentence with the gap filled in.
        public var sentence: String { prompt.replacingOccurrences(of: Self.gap, with: rightOption) }
    }

    public struct Fix: Codable, Sendable, Hashable {
        public var wrong: String
        /// Correct versions; the first is the one shown after an answer.
        public var accepted: [String]
        public var ru: String
        public var explain: String
    }

    private enum CodingKeys: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
        switch type {
        case "choose": self = .choose(try Choose(from: decoder))
        case "fix": self = .fix(try Fix(from: decoder))
        default:
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Unknown grammar exercise type \(type)"))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .choose(let choose):
            try container.encode("choose", forKey: .type)
            try choose.encode(to: encoder)
        case .fix(let fix):
            try container.encode("fix", forKey: .type)
            try fix.encode(to: encoder)
        }
    }

    public var ru: String {
        switch self {
        case .choose(let choose): choose.ru
        case .fix(let fix): fix.ru
        }
    }

    public var explain: String {
        switch self {
        case .choose(let choose): choose.explain
        case .fix(let fix): fix.explain
        }
    }

    /// The correct sentence, shown after an answer and spoken aloud.
    public var rightSentence: String {
        switch self {
        case .choose(let choose): choose.sentence
        case .fix(let fix): fix.accepted.first ?? ""
        }
    }
}

struct GrammarFile: Decodable {
    var schema: Int
    var level: Level
    var topics: [GrammarTopic]
}
