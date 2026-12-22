/// An installed text-to-speech voice, without AVFoundation, so the choice can be tested.
public struct SpeechVoice: Identifiable, Hashable, Sendable {
    public enum Quality: Int, Sendable {
        case standard = 1
        case enhanced
        case premium
    }

    public var id: String
    public var name: String
    public var quality: Quality

    public init(id: String, name: String, quality: Quality) {
        self.id = id
        self.name = name
        self.quality = quality
    }

    /// Joke voices (Albert, Bells, Good News…) and the old robotic ones. They are useless for learning
    /// pronunciation, and "Best installed" once picked Albert because the name comes first (D-050).
    private var isRobotic: Bool {
        id.hasPrefix("com.apple.speech.synthesis.voice.") || id.hasPrefix("com.apple.eloquence.")
    }

    private var isSuperCompact: Bool { id.contains(".super-compact.") }

    /// The voices worth offering, best first, without a second, poorer copy of the same voice.
    public static func ranked(_ installed: [SpeechVoice]) -> [SpeechVoice] {
        let sorted = installed.filter { !$0.isRobotic }.sorted { lhs, rhs in
            if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
            if lhs.isSuperCompact != rhs.isSuperCompact { return rhs.isSuperCompact }
            return lhs.name < rhs.name
        }
        return sorted.filter { voice in
            !voice.isSuperCompact || !sorted.contains { $0.name == voice.name && !$0.isSuperCompact }
        }
    }

    /// The chosen voice while it is offered, otherwise the best one.
    public static func pick(_ chosen: String?, from ranked: [SpeechVoice]) -> SpeechVoice? {
        ranked.first { $0.id == chosen } ?? ranked.first
    }
}
