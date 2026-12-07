import AVFoundation
import Observation
import WordwalkKit

/// Reads a story aloud sentence by sentence and reports what is being spoken, so the reader can
/// highlight the current sentence and word (SPEC §10, through the AVSpeechSynthesizer delegate).
@MainActor
@Observable
final class StorySpeech: NSObject, AVSpeechSynthesizerDelegate {
    /// Index of the sentence being spoken (in the story's flat sentence list).
    private(set) var sentence: Int?
    /// The word being spoken, as a UTF-16 range in that sentence.
    private(set) var word: Range<Int>?
    private(set) var isPaused = false
    var isActive: Bool { sentence != nil }

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var indexByUtterance: [ObjectIdentifier: Int] = [:]
    @ObservationIgnored private var lastIndex = 0

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Speaks the sentences from `start` to the end.
    /// `silent` plays at zero volume (debug screenshots of the highlight).
    func play(_ sentences: [String], from start: Int = 0, voiceID: String?, rate: SpeechRate, silent: Bool = false) {
        stop()
        guard silent || !DebugLaunchOptions.isMuted, sentences.indices.contains(start) else { return }
        let voice = Speaker.voice(for: voiceID)
        for index in start..<sentences.count {
            let utterance = AVSpeechUtterance(string: sentences[index])
            utterance.voice = voice
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * rate.multiplier
            utterance.postUtteranceDelay = 0.15
            if silent { utterance.volume = 0 }
            indexByUtterance[ObjectIdentifier(utterance)] = index
            synthesizer.speak(utterance)
        }
        lastIndex = sentences.count - 1
        sentence = start
        isPaused = false
    }

    func togglePause() {
        if isPaused {
            synthesizer.continueSpeaking()
            isPaused = false
        } else if synthesizer.pauseSpeaking(at: .word) {
            isPaused = true
        }
    }

    func stop() {
        indexByUtterance = [:]
        synthesizer.stopSpeaking(at: .immediate)
        sentence = nil
        word = nil
        isPaused = false
    }

    // MARK: AVSpeechSynthesizerDelegate (called off the main actor)

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.started(id) }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let id = ObjectIdentifier(utterance)
        let range = characterRange.location..<(characterRange.location + characterRange.length)
        Task { @MainActor in self.speaking(range, in: id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    private func started(_ id: ObjectIdentifier) {
        guard let index = indexByUtterance[id] else { return }
        sentence = index
        word = nil
    }

    private func speaking(_ range: Range<Int>, in id: ObjectIdentifier) {
        guard let index = indexByUtterance[id] else { return }
        sentence = index
        word = range
    }

    private func finished(_ id: ObjectIdentifier) {
        guard let index = indexByUtterance.removeValue(forKey: id) else { return }
        if index == lastIndex {
            sentence = nil
            word = nil
            isPaused = false
        }
    }
}
