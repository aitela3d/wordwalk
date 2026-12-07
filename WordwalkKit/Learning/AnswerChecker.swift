import Foundation

/// A contraction or informal reduction (SPEC §6.2). The Contractions content file is the single
/// source of these equivalences for answer checking (`ContentLibrary.contractions`).
public struct Contraction: Codable, Sendable, Hashable {
    /// "don't", "wanna"
    public var short: String
    /// Full forms, main first: ["do not"]; ambiguous ones list several: "he's" → ["he is", "he has"].
    public var full: [String]
    public var register: Register

    public init(short: String, full: [String], register: Register) {
        self.short = short
        self.full = full
        self.register = register
    }

    /// Standard contractions are always equal to their full form; informal reductions are accepted
    /// with a note.
    public var isStandard: Bool { register == .neutral }
}

/// One piece of a character diff between the learner's answer and the correct answer.
public enum DiffSegment: Equatable, Sendable {
    case same(String)
    /// Typed by the learner but not in the correct answer.
    case extra(String)
    /// In the correct answer but not typed.
    case missing(String)
}

/// SPEC §7.3 answer checking.
public struct AnswerChecker: Sendable {
    public enum Verdict: Equatable, Sendable {
        case correct
        /// An informal reduction typed for its full form ("wanna" for "want to"): correct, with a note
        /// showing the written form.
        case correctInformal(written: String)
        /// A valid synonym that is not the target word: not an error; the learner is asked again.
        case synonym(String)
        /// Cyrillic letters in an English answer: not graded, the input is kept.
        case wrongLayout
        case wrong(expected: String, diff: [DiffSegment])

        public var isCorrect: Bool {
            switch self {
            case .correct, .correctInformal: true
            default: false
            }
        }
    }

    public var contractions: [Contraction]
    private let standard: [String: [String]]
    private let informal: [String: [String]]

    public init(contractions: [Contraction] = []) {
        self.contractions = contractions
        var standard: [String: [String]] = [:]
        for contraction in contractions where contraction.isStandard {
            standard[Self.normalize(contraction.short)] = contraction.full.map(Self.normalize)
        }
        // A reduction's full form may itself contain a contraction ("dunno" → "don't know"): keep every
        // reading, so it also matches "do not know".
        var informal: [String: [String]] = [:]
        for contraction in contractions where !contraction.isStandard {
            var readings: [String] = []
            for full in contraction.full.map(Self.normalize) {
                for reading in [full] + Self.expansions(of: full, using: [standard]).sorted()
                where !readings.contains(reading) {
                    readings.append(reading)
                }
            }
            informal[Self.normalize(contraction.short)] = readings
        }
        self.standard = standard
        self.informal = informal
    }

    /// Checks an English answer against the accepted answers (the first is the main one).
    public func check(_ answer: String, accepted: [String], synonyms: [String] = []) -> Verdict {
        if Self.containsCyrillic(answer) { return .wrongLayout }
        let typed = Self.normalize(answer)
        let targets = accepted.map(Self.normalize).filter { !$0.isEmpty }
        guard let main = targets.first else { return .wrong(expected: "", diff: []) }

        let typedForms = Self.expansions(of: typed, using: [standard])
        let targetForms = Set(targets.flatMap { Self.expansions(of: $0, using: [standard]) })
        if !typedForms.isDisjoint(with: targetForms) { return .correct }

        if !informal.isEmpty {
            let relaxed = Self.expansions(of: typed, using: [standard, informal])
            if !relaxed.isDisjoint(with: targetForms) {
                return .correctInformal(written: accepted.first ?? main)
            }
        }

        let synonymSet = Set(synonyms.map(Self.normalize))
        if synonymSet.contains(typed), !targetForms.contains(typed) {
            return .synonym(accepted.first ?? main)
        }

        let closest = targets.min { Self.distance(typed, $0) < Self.distance(typed, $1) } ?? main
        let display = accepted[targets.firstIndex(of: closest) ?? 0]
        return .wrong(expected: display, diff: Self.diff(typed, closest))
    }

    // MARK: Normalization

    /// Case, surrounding and repeated spaces, curly apostrophes and quotes, final punctuation, and
    /// punctuation between words (only letters decide correctness, SPEC §7.3).
    public static func normalize(_ text: String) -> String {
        var result = text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "`", with: "'")
        let kept = result.unicodeScalars.map { scalar -> Character in
            if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                return Character(scalar)
            }
            if scalar == "'" || scalar == "-" { return Character(scalar) }
            return " "
        }
        result = String(kept)
        let words = result.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'-")) }
        return words.filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func containsCyrillic(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }
    }

    /// All readings of a normalized text after replacing contractions by their full forms.
    private static func expansions(of text: String, using tables: [[String: [String]]]) -> Set<String> {
        var results: [[String]] = [[]]
        for word in text.split(separator: " ").map(String.init) {
            var options = [word]
            for table in tables {
                if let full = table[word] {
                    options = full
                    break
                }
            }
            results = results.flatMap { prefix in options.map { prefix + [$0] } }
            if results.count > 32 { results = Array(results.prefix(32)) }
        }
        return Set(results.map { $0.joined(separator: " ") })
    }

    // MARK: Diff

    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a)
        let b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = current
        }
        return previous[b.count]
    }

    /// Character diff (longest common subsequence) of `typed` against `expected`.
    public static func diff(_ typed: String, _ expected: String) -> [DiffSegment] {
        let a = Array(typed)
        let b = Array(expected)
        var lcs = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        if !a.isEmpty && !b.isEmpty {
            for i in stride(from: a.count - 1, through: 0, by: -1) {
                for j in stride(from: b.count - 1, through: 0, by: -1) {
                    lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
                }
            }
        }
        var segments: [DiffSegment] = []
        func push(_ segment: DiffSegment) {
            switch (segments.last, segment) {
            case (.same(let x)?, .same(let y)): segments[segments.count - 1] = .same(x + y)
            case (.extra(let x)?, .extra(let y)): segments[segments.count - 1] = .extra(x + y)
            case (.missing(let x)?, .missing(let y)): segments[segments.count - 1] = .missing(x + y)
            default: segments.append(segment)
            }
        }
        var i = 0
        var j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, a[i] == b[j] {
                push(.same(String(a[i])))
                i += 1
                j += 1
            } else if j < b.count, i == a.count || lcs[i][j + 1] >= lcs[i + 1][j] {
                push(.missing(String(b[j])))
                j += 1
            } else {
                push(.extra(String(a[i])))
                i += 1
            }
        }
        return segments
    }
}
