import Foundation

public enum ContentError: Error, Equatable, Sendable {
    case missingManifest
    case unsupportedSchema(Int)
    case unreadable(String)
}

/// All bundled learning content, loaded once off the main actor (CLAUDE.md: no main-thread blocking).
public struct ContentLibrary: Sendable {
    public static let supportedSchema = 1

    /// Every learnable item (NGSL words, Spoken extras, phrases, contractions) in queue order: the
    /// single shared queue of new items (SPEC §6.5). At the same rank a word comes before a phrase.
    public let words: [Word]
    /// The standard contractions and informal reductions: the single source of answer-checking
    /// equivalences (SPEC §6.2, §7.3).
    public let contractions: [Contraction]
    /// The grammar reference in syllabus order (SPEC §6.7).
    public let grammar: [GrammarTopic]
    /// Graded stories by level, then by order within the level (SPEC §10).
    public let stories: [Story]
    private let wordsByID: [String: Word]
    private let storiesByID: [String: Story]
    private let storiesByUnit: [String: Story]
    /// Lowercase word forms ("went", "don't") to the item they belong to, for looking up words in a text.
    private let itemsByForm: [String: String]
    private let lemmasByMeaning: [String: [String]]
    private let topicsByID: [String: GrammarTopic]

    public init(words: [Word], grammar: [GrammarTopic] = [], stories: [Story] = []) {
        let order: [ItemKind: Int] = [.word: 0, .spoken: 1, .contraction: 2, .phrase: 3]
        self.words = words.sorted { a, b in
            (a.rank, order[a.kind] ?? 0, a.id) < (b.rank, order[b.kind] ?? 0, b.id)
        }
        var byID: [String: Word] = [:]
        var byMeaning: [String: [String]] = [:]
        for word in words {
            byID[word.id] = word
            if word.kind != .contraction, let meaning = word.mainMeaning?.ru.lowercased() {
                byMeaning[meaning, default: []].append(word.lemma.lowercased())
            }
        }
        wordsByID = byID
        lemmasByMeaning = byMeaning
        var byForm: [String: String] = [:]
        // Queue order, so a form shared by two items ("saw") points to the more frequent one.
        for word in self.words where word.kind != .phrase {
            for form in word.forms + [word.lemma] {
                let key = form.lowercased().replacingOccurrences(of: "’", with: "'")
                if byForm[key] == nil { byForm[key] = word.id }
            }
        }
        itemsByForm = byForm
        self.stories = stories.sorted { ($0.level, $0.order, $0.id) < ($1.level, $1.order, $1.id) }
        storiesByID = Dictionary(stories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        storiesByUnit = Dictionary(
            stories.compactMap { story in story.unit.map { ($0, story) } }, uniquingKeysWith: { first, _ in first })
        self.grammar = grammar.sorted { ($0.order, $0.id) < ($1.order, $1.id) }
        topicsByID = Dictionary(grammar.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        contractions = self.words.compactMap { word in
            guard word.kind == .contraction, let full = word.full, let register = word.register else { return nil }
            return Contraction(short: word.lemma, full: full, register: register)
        }
    }

    /// Answers that are not errors for "type the English word": the word's synonyms and other words
    /// with the same main Russian meaning (big / large → «большой»), SPEC §7.3.
    public func acceptableSynonyms(for word: Word) -> [String] {
        let sameMeaning = word.mainMeaning.map { lemmasByMeaning[$0.ru.lowercased()] ?? [] } ?? []
        return word.synonyms + sameMeaning.filter { $0 != word.lemma.lowercased() }
    }

    public static let empty = ContentLibrary(words: [])

    public func word(_ id: String) -> Word? { wordsByID[id] }

    public func grammarTopic(_ id: String) -> GrammarTopic? { topicsByID[id] }

    public func grammarTopics(at level: Level) -> [GrammarTopic] { grammar.filter { $0.level == level } }

    public func story(_ id: String) -> Story? { storiesByID[id] }

    /// The story of a Path unit.
    public func story(forUnit unitID: String) -> Story? { storiesByUnit[unitID] }

    public func stories(at level: Level) -> [Story] { stories.filter { $0.level == level } }

    /// The item a word of a text belongs to: "went" → go, "don't" → the contraction, "Anna's" → nil.
    public func itemID(forToken token: String) -> String? {
        let key = token.lowercased().replacingOccurrences(of: "’", with: "'")
        if let id = itemsByForm[key] { return id }
        // A possessive or an unknown contraction: look up the part before the apostrophe.
        if let apostrophe = key.firstIndex(of: "'") {
            return itemsByForm[String(key[..<apostrophe])]
        }
        return nil
    }

    /// NGSL words of one band.
    public func words(in band: Band) -> [Word] {
        words(in: .band(band))
    }

    public func words(in list: WordList) -> [Word] {
        words.filter(list.contains)
    }

    /// The NGSL words, in rank order.
    public var ngslWords: [Word] { words.filter { $0.kind == .word } }

    /// Sum of all frequencies, the denominator of "estimated text coverage" (SPEC §11). Only NGSL words
    /// have frequencies.
    public var totalFrequency: Int { words.reduce(0) { $0 + $1.freq } }

    /// Loads `manifest.json` and the files it lists from a content folder.
    public static func load(from directory: URL) throws -> ContentLibrary {
        struct Manifest: Decodable {
            struct Entry: Decodable {
                var path: String
                var kind: String
            }
            var schema: Int
            var files: [Entry]
        }
        let manifestURL = directory.appendingPathComponent("manifest.json")
        guard let manifestData = try? Data(contentsOf: manifestURL) else { throw ContentError.missingManifest }
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        } catch {
            throw ContentError.unreadable("manifest.json")
        }
        guard manifest.schema == supportedSchema else { throw ContentError.unsupportedSchema(manifest.schema) }
        var words: [Word] = []
        var grammar: [GrammarTopic] = []
        var stories: [Story] = []
        // Words, Spoken extras, phrases and contractions share one item schema.
        let itemKinds: Set<String> = ["words", "phrases", "contractions"]
        let otherKinds: Set<String> = ["grammar", "stories"]
        for entry in manifest.files where itemKinds.contains(entry.kind) || otherKinds.contains(entry.kind) {
            do {
                let data = try Data(contentsOf: directory.appendingPathComponent(entry.path))
                if entry.kind == "stories" {
                    let file = try JSONDecoder().decode(StoryFile.self, from: data)
                    guard file.schema == supportedSchema else { throw ContentError.unsupportedSchema(file.schema) }
                    stories += file.stories
                    continue
                }
                if entry.kind == "grammar" {
                    let file = try JSONDecoder().decode(GrammarFile.self, from: data)
                    guard file.schema == supportedSchema else { throw ContentError.unsupportedSchema(file.schema) }
                    grammar += file.topics
                    continue
                }
                let file = try JSONDecoder().decode(WordFile.self, from: data)
                guard file.schema == supportedSchema else { throw ContentError.unsupportedSchema(file.schema) }
                words += file.words
            } catch let error as ContentError {
                throw error
            } catch {
                throw ContentError.unreadable(entry.path)
            }
        }
        return ContentLibrary(words: words, grammar: grammar, stories: stories)
    }
}
