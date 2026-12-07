import Testing

@testable import WordwalkKit

struct ShadowingTests {
    @Test func heardWordsAreMatchedInAnyCase() {
        let matches = ShadowingMatch.match(target: "Hi! My name is Anna.", heard: "hi my name is anna")
        #expect(matches == [true, true, true, true, true])
        #expect(ShadowingMatch.score(matches) == 1)
    }

    @Test func missingWordsAreMarked() {
        let matches = ShadowingMatch.match(target: "I am a student in Boston.", heard: "I am student in Austin")
        #expect(matches == [true, true, false, true, true, false])
    }

    @Test func eachHeardWordCountsOnce() {
        #expect(
            ShadowingMatch.match(target: "the cat and the dog", heard: "the cat and dog") == [
                true, true, true, false, true,
            ])
    }

    @Test func digitsAndContractionsMatchTheirWords() {
        #expect(
            ShadowingMatch.match(target: "I've been writing since six.", heard: "I have been writing since 6") == [
                true, true, true, true, true,
            ])
        #expect(ShadowingMatch.match(target: "I am not sure.", heard: "I’m not sure") == [true, true, true, true])
        #expect(ShadowingMatch.match(target: "I can't swim.", heard: "I cannot swim") == [true, true, true])
    }

    @Test func nothingHeardMatchesNothing() {
        #expect(ShadowingMatch.match(target: "Good morning!", heard: "") == [false, false])
        #expect(ShadowingMatch.score([]) == 0)
    }
}
