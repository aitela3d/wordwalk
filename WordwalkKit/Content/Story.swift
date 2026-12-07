import Foundation

/// A graded story (SPEC §10): one per Path unit plus a level story at the end of each level. Every
/// sentence has a Russian translation; rare words are glossed; 3–5 comprehension questions follow.
public struct Story: Codable, Sendable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case story
        case dialogue
        case news
        case message
    }

    public struct Title: Codable, Sendable, Hashable {
        public var en: String
        public var ru: String
    }

    public struct Sentence: Codable, Sendable, Hashable {
        public var en: String
        public var ru: String
        /// Dialogues only: who says it (one of the story's names).
        public var speaker: String?

        public init(en: String, ru: String, speaker: String? = nil) {
            self.en = en
            self.ru = ru
            self.speaker = speaker
        }
    }

    public struct Gloss: Codable, Sendable, Hashable {
        /// The word as it appears in the text, lowercase.
        public var word: String
        public var ru: String
    }

    public struct Question: Codable, Sendable, Hashable {
        public var prompt: Title
        public var options: [String]
        /// Index of the right option.
        public var answer: Int
    }

    public var id: String
    /// The Path unit this story belongs to; nil for a level story.
    public var unit: String?
    public var level: Level
    /// Position within the level (unit stories first, the level story last).
    public var order: Int
    public var kind: Kind
    /// Number of English words.
    public var words: Int
    public var title: Title
    /// Proper names in the text (people, places); they are not vocabulary.
    public var names: [String]
    public var paragraphs: [[Sentence]]
    public var glossary: [Gloss]
    public var questions: [Question]

    public var sentences: [Sentence] { paragraphs.flatMap { $0 } }

    /// The Russian gloss of a word of the text, if the story glosses it.
    public func gloss(for token: String) -> String? {
        let key = token.lowercased()
        return glossary.first { $0.word == key }?.ru
    }

    /// Whether a word of the text is one of the story's proper names.
    public func isName(_ token: String) -> Bool {
        names.contains { name in name.split(separator: " ").contains { $0 == token } }
    }

    /// Reading time at about 100 words a minute (learners read slowly), at least one minute.
    public var minutes: Int { max(1, Int((Double(words) / 100).rounded())) }
}

public struct StoryFile: Codable, Sendable {
    public var schema: Int
    public var level: Level
    public var stories: [Story]
}

/// A piece of a sentence for display and lookup: a word (letters with inner apostrophes, or digits) or
/// the text between words. `range` is in UTF-16 units, as AVSpeechSynthesizer reports spoken ranges.
public struct TextSegment: Sendable, Hashable {
    public var text: String
    public var isWord: Bool
    public var range: Range<Int>

    /// Splits a sentence into words and the text between them, in order.
    public static func split(_ sentence: String) -> [TextSegment] {
        var result: [TextSegment] = []
        var current = ""
        var currentIsWord = false
        var start = 0
        var offset = 0
        let characters = Array(sentence)
        for (index, character) in characters.enumerated() {
            let isLetter = character.isLetter || character.isNumber
            // An apostrophe between two letters stays inside the word (don't, it's, O'Brien).
            let isInnerApostrophe =
                (character == "'" || character == "’") && currentIsWord && index + 1 < characters.count
                && characters[index + 1].isLetter
            let isWordCharacter = isLetter || isInnerApostrophe
            if !current.isEmpty && isWordCharacter != currentIsWord {
                result.append(TextSegment(text: current, isWord: currentIsWord, range: start..<offset))
                current = ""
                start = offset
            }
            current.append(character)
            currentIsWord = isWordCharacter
            offset += character.utf16.count
        }
        if !current.isEmpty {
            result.append(TextSegment(text: current, isWord: currentIsWord, range: start..<offset))
        }
        return result
    }
}
