import Foundation

extension EventType {
    /// A word the learner added by hand or from a CSV file (SPEC §6.2). Adding the same English word
    /// again updates it. Payload: `MyWordAdded`.
    public static let myWordAdded = "myword.added"
    /// Payload: `MyWordRemoved`. Its memory stays in the log; adding the word again brings it back.
    public static let myWordRemoved = "myword.removed"
}

public struct MyWordAdded: Codable, Sendable, Equatable {
    public var id: String
    public var en: String
    public var ru: String
    public var example: String?

    public init(en: String, ru: String, example: String? = nil) {
        let english = MyWords.clean(en)
        id = MyWords.id(for: english)
        self.en = english
        self.ru = MyWords.clean(ru)
        let cleanExample = example.map(MyWords.clean) ?? ""
        self.example = cleanExample.isEmpty ? nil : cleanExample
    }
}

public struct MyWordRemoved: Codable, Sendable, Equatable {
    public var id: String

    public init(id: String) {
        self.id = id
    }
}

/// A word of the learner's own list.
public struct MyWord: Sendable, Equatable, Identifiable {
    public var id: String
    public var en: String
    public var ru: String
    public var example: String?
}

public enum MyWords {
    /// My words come after every bundled item in the queue order.
    public static let firstRank = 100_000
    public static let idPrefix = "my."

    /// Trimmed, with runs of spaces collapsed and curly apostrophes made straight.
    public static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// The same English word gets the same id on every Mac, so merged logs do not duplicate it.
    public static func id(for en: String) -> String {
        idPrefix + clean(en).lowercased().replacingOccurrences(of: " ", with: "-")
    }

    /// A word is usable when the English has Latin letters and the Russian is not empty.
    public static func isValid(en: String, ru: String) -> Bool {
        let english = clean(en)
        return !english.isEmpty && english.count <= 80 && english.contains { $0.isASCII && $0.isLetter }
            && !clean(ru).isEmpty
    }

    /// The item for the learning engine: typed from Russian, with the example (if any) for cloze.
    public static func item(_ word: MyWord, order: Int) -> Word {
        let lemma = word.en
        let lower = lemma.lowercased()
        var forms = [lower]
        if !lower.contains(" ") { forms += [lower + "s", lower + "ed", lower + "ing"] }
        return Word(
            id: word.id, kind: .mine, lemma: lemma, rank: firstRank + order, freq: 0, pos: [],
            meanings: [Word.Meaning(ru: word.ru, hint: "")], forms: forms, collocations: [], synonyms: [],
            examples: word.example.map { [Word.Example(en: $0, ru: "", enTatoeba: nil, ruTatoeba: nil)] } ?? [],
            definition: "", tags: ["mine"], verb: nil)
    }

    /// Lines of a CSV file with the columns `en,ru,example?` (SPEC §6.2). A header line, empty lines,
    /// quotes, a BOM, CRLF line ends and `;` or tab separators are handled. Bad lines are skipped
    /// and reported by number (1-based).
    public static func parseCSV(_ text: String) -> (words: [MyWordAdded], skippedLines: [Int]) {
        var words: [MyWordAdded] = []
        var skipped: [Int] = []
        let body = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        let lines = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        let separator = separator(for: lines.first ?? "")
        for (index, line) in lines.enumerated() {
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let fields = fields(of: line, separator: separator)
            if index == 0, fields.first?.lowercased() == "en" { continue }
            guard fields.count >= 2, isValid(en: fields[0], ru: fields[1]) else {
                skipped.append(index + 1)
                continue
            }
            words.append(MyWordAdded(en: fields[0], ru: fields[1], example: fields.count > 2 ? fields[2] : nil))
        }
        return (words, skipped)
    }

    private static func separator(for firstLine: String) -> Character {
        if firstLine.contains("\t") { return "\t" }
        if !firstLine.contains(","), firstLine.contains(";") { return ";" }
        return ","
    }

    /// Splits one line; a field in double quotes may hold the separator and doubled quotes ("").
    static func fields(of line: String, separator: Character) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        var characters = line.makeIterator()
        var pending: Character? = characters.next()
        while let character = pending {
            pending = characters.next()
            if inQuotes {
                if character == "\"" {
                    if pending == "\"" {
                        current.append("\"")
                        pending = characters.next()
                    } else {
                        inQuotes = false
                    }
                } else {
                    current.append(character)
                }
            } else if character == "\"" && current.trimmingCharacters(in: .whitespaces).isEmpty {
                current = ""
                inQuotes = true
            } else if character == separator {
                fields.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
        }
        fields.append(current.trimmingCharacters(in: .whitespaces))
        return fields
    }
}

extension ContentLibrary {
    /// The bundled content plus the learner's own words.
    public func adding(_ myWords: [MyWord]) -> ContentLibrary {
        let bundled = words.filter { $0.kind != .mine }
        let mine = myWords.enumerated().map { MyWords.item($0.element, order: $0.offset) }
        return ContentLibrary(words: bundled + mine, grammar: grammar, stories: stories)
    }
}
