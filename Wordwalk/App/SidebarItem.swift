import SwiftUI

enum SidebarItem: String, Hashable, CaseIterable, Identifiable {
    case today
    case path
    case words
    case grammar
    case reading
    case stats
    case profile
    case settings

    /// The main sections, in sidebar order. ⌘1–⌘6 switch between them.
    static let mainSections: [SidebarItem] = [.today, .path, .words, .grammar, .reading, .stats]

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .today: "section.today"
        case .path: "section.path"
        case .words: "section.words"
        case .grammar: "section.grammar"
        case .reading: "section.reading"
        case .stats: "section.stats"
        case .profile: "section.profile"
        case .settings: "section.settings"
        }
    }

    var title: LocalizedStringKey { LocalizedStringKey(titleKey) }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .path: "point.bottomleft.forward.to.point.topright.scurvepath"
        case .words: "character.book.closed"
        case .grammar: "text.book.closed"
        case .reading: "book"
        case .stats: "chart.bar"
        case .profile: "person.crop.circle"
        case .settings: "gearshape"
        }
    }

    var shortcut: KeyEquivalent? {
        guard let index = Self.mainSections.firstIndex(of: self) else { return nil }
        return KeyEquivalent(Character(String(index + 1)))
    }
}
