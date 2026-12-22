import Testing

@testable import WordwalkKit

struct SpeechVoiceTests {
    private let albert = SpeechVoice(
        id: "com.apple.speech.synthesis.voice.Albert", name: "Albert", quality: .standard)
    private let eddy = SpeechVoice(id: "com.apple.eloquence.en-US.Eddy", name: "Eddy", quality: .standard)
    private let compact = SpeechVoice(
        id: "com.apple.voice.compact.en-US.Samantha", name: "Samantha", quality: .standard)
    private let superCompact = SpeechVoice(
        id: "com.apple.voice.super-compact.en-US.Samantha", name: "Samantha", quality: .standard)
    private let zoe = SpeechVoice(id: "com.apple.voice.premium.en-US.Zoe", name: "Zoe", quality: .premium)

    @Test func roboticVoicesAreNeverOffered() {
        #expect(SpeechVoice.ranked([albert, eddy, superCompact, compact]) == [compact])
        #expect(SpeechVoice.ranked([albert, superCompact]) == [superCompact])
    }

    @Test func bestQualityComesFirst() {
        #expect(SpeechVoice.ranked([albert, compact, zoe]) == [zoe, compact])
    }

    @Test func aStoredRoboticOrRemovedVoiceFallsBackToTheBest() {
        let ranked = SpeechVoice.ranked([albert, compact, zoe])
        #expect(SpeechVoice.pick(albert.id, from: ranked) == zoe)
        #expect(SpeechVoice.pick(nil, from: ranked) == zoe)
        #expect(SpeechVoice.pick(compact.id, from: ranked) == compact)
        #expect(SpeechVoice.pick(nil, from: []) == nil)
    }
}
