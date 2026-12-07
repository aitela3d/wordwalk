import AVFoundation
import WordwalkKit

/// Text-to-speech with installed en-US voices only (SPEC §14).
final class Speaker {
    private let synthesizer = AVSpeechSynthesizer()

    struct Voice: Identifiable, Hashable {
        var id: String
        var name: String
        var quality: AVSpeechSynthesisVoiceQuality
    }

    /// Installed en-US voices, best quality first.
    static func englishVoices() -> [Voice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-US" }
            .map { Voice(id: $0.identifier, name: $0.name, quality: $0.quality) }
            .sorted { lhs, rhs in
                lhs.quality.rawValue == rhs.quality.rawValue
                    ? lhs.name < rhs.name : lhs.quality.rawValue > rhs.quality.rawValue
            }
    }

    func speak(_ text: String, voiceID: String?, rate: SpeechRate) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice(for: voiceID)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * rate.multiplier
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    static func voice(for identifier: String?) -> AVSpeechSynthesisVoice? {
        if let identifier, let chosen = AVSpeechSynthesisVoice(identifier: identifier) {
            return chosen
        }
        if let best = englishVoices().first {
            return AVSpeechSynthesisVoice(identifier: best.id)
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }
}
