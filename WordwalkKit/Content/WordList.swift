import Foundation

/// A list of the Words section (SPEC §5) and a source for "Learn new".
public enum WordList: Hashable, Sendable {
    /// NGSL words of one frequency band.
    case band(Band)
    /// Spoken extras: NGSL-Spoken words that are not in the NGSL.
    case spoken
    /// Phrases (phrasal verbs, chunks, idioms) or contractions (standard, reductions) of one category.
    case category(ItemCategory)
    /// The items of one Path unit.
    case items(Set<String>)
    /// The learner's own words.
    case mine

    public func contains(_ word: Word) -> Bool {
        switch self {
        case .band(let band): word.kind == .word && band.ranks.contains(word.rank)
        case .spoken: word.kind == .spoken
        case .category(let category): word.category == category
        case .items(let ids): ids.contains(word.id)
        case .mine: word.kind == .mine
        }
    }

    /// The Phrases sub-section.
    public static let phrases: [WordList] = [.category(.phrasal), .category(.chunk), .category(.idiom)]
    /// The Contractions sub-section.
    public static let contractions: [WordList] = [.category(.standard), .category(.reduction)]
}
