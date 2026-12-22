import Foundation
import WordwalkKit

/// Debug-only launch options for checking screens with `screencapture` (CLAUDE.md: verify the UI).
/// Release builds ignore them.
enum DebugLaunchOptions {
    #if DEBUG
        private static let environment = ProcessInfo.processInfo.environment
        static let section = environment["WORDWALK_DEBUG_SECTION"].flatMap(SidebarItem.init(rawValue:))
        static let settingsTab = environment["WORDWALK_DEBUG_TAB"].flatMap(SettingsView.Tab.init(rawValue:))
        static let language = environment["WORDWALK_DEBUG_LANGUAGE"].flatMap(AppLanguage.init(rawValue:))
        static let showsShortcuts = environment["WORDWALK_DEBUG_SHORTCUTS"] == "1"
        /// Do not open the placement test on first launch.
        static let skipsPlacement = environment["WORDWALK_DEBUG_SKIP_PLACEMENT"] == "1"
        /// UI tests: show the expected answer to the accessibility tree, so a test can finish a session.
        static let exposesAnswers = environment["WORDWALK_DEBUG_EXPOSE_ANSWERS"] == "1"
        /// UI tests: export to and import from this file instead of showing a file panel.
        static let panelFile = environment["WORDWALK_DEBUG_PANEL_FILE"].map { URL(fileURLWithPath: $0) }
        /// UI tests: do not speak words aloud.
        static let isMuted = environment["WORDWALK_DEBUG_MUTE"] == "1"
        /// The list the Words section opens with: a category ("phrasal", "standard"…) or "spoken".
        static let wordList: WordList? = environment["WORDWALK_DEBUG_WORDS_LIST"].flatMap { value in
            value == "spoken" ? .spoken : value == "mine" ? .mine : ItemCategory(rawValue: value).map { .category($0) }
        }
        /// The grammar topic the Grammar section opens with, for example "g.a1.to-be".
        static let grammarTopic = environment["WORDWALK_DEBUG_GRAMMAR_TOPIC"]
        /// A Path test to open at launch: a unit id ("u.a1.to-be") or a level ("A1") for its checkpoint.
        static let quiz = environment["WORDWALK_DEBUG_QUIZ"]
        /// The story the Reading section opens with, for example "s.a1.to-be".
        static let story = environment["WORDWALK_DEBUG_STORY"]
        /// A word to open in the reader: "<sentence>/<segment>", for example "1/6".
        static let storyWord: WordSelection? = environment["WORDWALK_DEBUG_STORY_WORD"].flatMap { value in
            let parts = value.split(separator: "/").compactMap { Int($0) }
            return parts.count == 2 ? WordSelection(sentence: parts[0], segment: parts[1]) : nil
        }
        /// Answer the story's questions at once (the first one wrong), to check the result card.
        static let answersStory = environment["WORDWALK_DEBUG_STORY_ANSWERS"] == "1"
        /// Start reading the story aloud at zero volume, to check the highlight.
        static let playsStory = environment["WORDWALK_DEBUG_STORY_PLAY"] == "1"
        /// Open long pages (Stats, Profile) scrolled to the bottom, for screenshots.
        static let scrollsToBottom = environment["WORDWALK_DEBUG_SCROLL_BOTTOM"] == "1"
        /// Open shadowing for this story's sentences, without the microphone.
        static let shadowStory = environment["WORDWALK_DEBUG_SHADOW"]
        /// Pretend the recognizer heard this, to check the result screen.
        static let shadowHeard = environment["WORDWALK_DEBUG_SHADOW_HEARD"]
        /// Open the "New word" sheet of My words.
        static let opensAddMyWord = environment["WORDWALK_DEBUG_ADD_MY_WORD"] == "1"
        /// Start a walk session at launch.
        static let startsWalk = environment["WORDWALK_DEBUG_WALK"] == "1"
        /// Checks of sync with the phone: a local server that behaves like GitHub (web/e2e/hub-server.ts).
        static let gitHub: GitHubClient? = environment["WORDWALK_DEBUG_GITHUB"].map { address in
            GitHubClient { request in
                var local = request
                local.url = request.url.flatMap {
                    URL(string: $0.absoluteString.replacingOccurrences(of: "https://api.github.com", with: address))
                }
                let (data, response) = try await URLSession.shared.data(for: local)
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                return (data, http)
            }
        }
        /// The made-up key for that server, kept in memory: test runs never touch the Keychain.
        static let gitHubKeys: SyncKeyStore? = environment["WORDWALK_DEBUG_GITHUB_KEY"].map { key in
            SyncKeyStore(read: { key }, save: { _ in true }, delete: {})
        }
        /// Override the theme: "light", "dark" or "system".
        static let appearance = environment["WORDWALK_DEBUG_APPEARANCE"].flatMap(AppAppearance.init(rawValue:))
        /// UI tests: open the window at its default size and do not remember its frame.
        static let usesFreshWindow = environment["WORDWALK_DEBUG_FRESH_WINDOW"] == "1" || windowSize != nil
        /// Screenshots: open the window at this content size, for example "1280x800" (nothing is saved).
        static let windowSize: CGSize? = environment["WORDWALK_DEBUG_WINDOW_SIZE"].flatMap { value in
            let parts = value.split(separator: "x").compactMap { Double($0) }
            return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
        }
    #else
        static let section: SidebarItem? = nil
        static let settingsTab: SettingsView.Tab? = nil
        static let language: AppLanguage? = nil
        static let showsShortcuts = false
        static let skipsPlacement = false
        static let usesFreshWindow = false
        static let windowSize: CGSize? = nil
        static let exposesAnswers = false
        static let panelFile: URL? = nil
        static let isMuted = false
        static let wordList: WordList? = nil
        static let grammarTopic: String? = nil
        static let quiz: String? = nil
        static let story: String? = nil
        static let storyWord: WordSelection? = nil
        static let answersStory = false
        static let playsStory = false
        static let scrollsToBottom = false
        static let shadowStory: String? = nil
        static let shadowHeard: String? = nil
        static let opensAddMyWord = false
        static let startsWalk = false
        static let gitHub: GitHubClient? = nil
        static let gitHubKeys: SyncKeyStore? = nil
        static let appearance: AppAppearance? = nil
    #endif
}
