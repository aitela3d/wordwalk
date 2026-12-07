import Foundation

/// Shadowing (SPEC §8, type 8): which words of the target sentence the speech recognizer heard.
/// This checks that the words can be recognized, not how good the pronunciation is.
public enum ShadowingMatch {
    /// Lowercased words of a sentence, without punctuation; curly apostrophes become straight ones.
    public static func words(_ text: String) -> [String] {
        TextSegment.split(text.replacingOccurrences(of: "’", with: "'"))
            .filter(\.isWord)
            .map { $0.text.lowercased() }
    }

    /// For each word of `target`, whether it was heard. Each heard word counts once, in any order;
    /// digits match number words ("6" = "six") and a contraction matches its parts ("I'm" = "I am").
    public static func match(target: String, heard: String) -> [Bool] {
        var pool: [String: Int] = [:]
        for word in words(heard).flatMap(expand) {
            pool[word, default: 0] += 1
        }
        return words(target).map { word in
            let parts = expand(word)
            guard parts.allSatisfy({ (pool[$0] ?? 0) > 0 }) else { return false }
            for part in parts { pool[part, default: 0] -= 1 }
            return true
        }
    }

    /// The share of target words heard, 0...1.
    public static func score(_ matches: [Bool]) -> Double {
        matches.isEmpty ? 0 : Double(matches.filter { $0 }.count) / Double(matches.count)
    }

    /// A word in the forms the recognizer may write it: number words for digits, parts of contractions.
    static func expand(_ word: String) -> [String] {
        if let number = Int(word), let name = numberNames[number] { return [name] }
        if let parts = contractions[word] { return parts }
        return [word]
    }

    private static let numberNames: [Int: String] = [
        0: "zero", 1: "one", 2: "two", 3: "three", 4: "four", 5: "five", 6: "six", 7: "seven", 8: "eight",
        9: "nine", 10: "ten", 11: "eleven", 12: "twelve", 13: "thirteen", 14: "fourteen", 15: "fifteen",
        16: "sixteen", 17: "seventeen", 18: "eighteen", 19: "nineteen", 20: "twenty",
    ]

    /// Contractions whose parts are unambiguous ("he's" is not here: is or has).
    private static let contractions: [String: [String]] = [
        "i'm": ["i", "am"], "you're": ["you", "are"], "we're": ["we", "are"], "they're": ["they", "are"],
        "i've": ["i", "have"], "you've": ["you", "have"], "we've": ["we", "have"], "they've": ["they", "have"],
        "i'll": ["i", "will"], "you'll": ["you", "will"], "we'll": ["we", "will"], "they'll": ["they", "will"],
        "isn't": ["is", "not"], "aren't": ["are", "not"], "wasn't": ["was", "not"], "weren't": ["were", "not"],
        "don't": ["do", "not"], "doesn't": ["does", "not"], "didn't": ["did", "not"], "can't": ["can", "not"],
        "won't": ["will", "not"], "haven't": ["have", "not"], "hasn't": ["has", "not"],
        "couldn't": ["could", "not"], "shouldn't": ["should", "not"], "wouldn't": ["would", "not"],
        "let's": ["let", "us"], "cannot": ["can", "not"],
    ]
}
