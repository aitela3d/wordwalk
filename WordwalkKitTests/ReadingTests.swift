import Foundation
import Testing

@testable import WordwalkKit

private func readingEvent(_ type: String, _ payload: some Encodable, day: Int, minute: Int = 0) throws -> Event {
    let data = try JSONCoding.encoder.encode(payload)
    return Event(
        uuid: UUID().uuidString, ts: noon(ofDay: day) + Int64(minute) * 60_000, tz: 0, type: type,
        payload: String(decoding: data, as: UTF8.self), device: "test")
}

struct ReadingTests {
    @Test func sentencesSplitIntoWordsWithSpeechRanges() {
        let segments = TextSegment.split("Don't go, Anna's dog!")
        #expect(segments.filter(\.isWord).map(\.text) == ["Don't", "go", "Anna's", "dog"])
        #expect(segments.map(\.text).joined() == "Don't go, Anna's dog!")
        #expect(segments.first?.range == 0..<5)
        #expect(segments.last?.text == "!")
        // A quote before a word is not part of it.
        #expect(TextSegment.split("'Hi,' she said.").filter(\.isWord).map(\.text) == ["Hi", "she", "said"])
    }

    @Test func wordsOfATextFindTheirItems() {
        var go = testWord("go", rank: 10, pos: [.verb])
        go.forms = ["go", "goes", "went", "gone"]
        let library = ContentLibrary(words: [go, testWord("dog", rank: 20)])
        #expect(library.itemID(forToken: "Went") == "w.go")
        #expect(library.itemID(forToken: "dogs") == "w.dog")
        #expect(library.itemID(forToken: "dog's") == "w.dog")
        #expect(library.itemID(forToken: "Anna") == nil)
    }

    @Test func aStoryGivesXPOnceAndKeepsTheBestScore() throws {
        var state = LearnerState()
        state.apply(try readingEvent(EventType.storyRead, StoryRead(story: "s.a1.x", correct: 2, total: 3), day: 1))
        #expect(state.xp(on: 1) == LearnerState.xpPerStoryRead)
        state.apply(
            try readingEvent(EventType.storyRead, StoryRead(story: "s.a1.x", correct: 3, total: 3), day: 1, minute: 5))
        #expect(state.xp(on: 1) == LearnerState.xpPerStoryRead)
        #expect(state.stories["s.a1.x"] == StoryRecord(reads: 2, bestCorrect: 3, total: 3, firstDay: 1))
    }

    @Test func queuedWordsComeFirstUntilIntroduced() throws {
        let library = testLibrary(count: 30)
        var state = LearnerState()
        state.apply(try readingEvent(EventType.itemQueued, ItemQueued(item: "w.word25"), day: 1))
        state.apply(try readingEvent(EventType.itemQueued, ItemQueued(item: "w.word25"), day: 1, minute: 1))
        #expect(state.queued == ["w.word25"])
        var settings = AppSettings()
        settings.newItemsPerDay = 5
        let plan = SessionPlanner.plan(mode: .walk, library: library, state: state, today: 1, settings: settings)
        #expect(plan.first?.wordID == "w.word25")
        #expect(plan.filter { $0.wordID == "w.word25" }.count == 1)
        // A specific list ignores the queue.
        let listed = SessionPlanner.plan(
            mode: .learnNew(.items(["w.word2"])), library: library, state: state, today: 1, settings: settings)
        #expect(listed.map(\.wordID) == ["w.word2"])
        state.apply(try reviewEvent("w.word25", .good, day: 1, minute: 2))
        #expect(state.queued.isEmpty)
    }

    @Test func bundledStoriesFollowThePath() throws {
        let content = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("content")
        let library = try ContentLibrary.load(from: content)
        guard !library.stories.isEmpty else { return }
        let plan = PathPlan.make(library: library)
        for unit in plan.units {
            let story = try #require(library.story(forUnit: unit.id))
            #expect(story.level == unit.level)
            #expect(!story.questions.isEmpty)
            #expect(story.questions.allSatisfy { $0.options.indices.contains($0.answer) })
        }
        for level in plan.levels {
            #expect(library.stories(at: level).last?.unit == nil)
        }
    }
}
