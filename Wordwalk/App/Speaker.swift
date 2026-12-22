import AVFoundation
import WordwalkKit

/// Text-to-speech with installed en-US voices only (SPEC §14).
final class Speaker {
    private let synthesizer = AVSpeechSynthesizer()

    /// Installed en-US voices worth offering, best first.
    static func englishVoices() -> [SpeechVoice] {
        SpeechVoice.ranked(
            AVSpeechSynthesisVoice.speechVoices()
                .filter { $0.language == "en-US" }
                .map { voice in
                    SpeechVoice(
                        id: voice.identifier, name: voice.name,
                        quality: SpeechVoice.Quality(rawValue: voice.quality.rawValue) ?? .standard)
                })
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
        if let voice = SpeechVoice.pick(identifier, from: englishVoices()) {
            return AVSpeechSynthesisVoice(identifier: voice.id)
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }
}
