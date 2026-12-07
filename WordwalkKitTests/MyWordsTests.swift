import Foundation
import Testing

@testable import WordwalkKit

private func myEvent(_ type: String, _ payload: some Encodable, day: Int, minute: Int = 0) throws -> Event {
    let data = try JSONCoding.encoder.encode(payload)
    return Event(
        uuid: UUID().uuidString, ts: noon(ofDay: day) + Int64(minute) * 60_000, tz: 0, type: type,
        payload: String(decoding: data, as: UTF8.self), device: "test")
}

struct MyWordsTests {
    @Test func csvWithHeaderQuotesAndBadLines() {
        let text =
            "\u{FEFF}en,ru,example\r\n"
            + "take off,взлетать,The plane takes off at six.\r\n"
            + "\"look up\",\"искать (в словаре)\",\"Look it up, please.\"\r\n"
            + "\r\n"
            + ",пусто\r\n"
            + "only english\r\n"
            + "  cheers  ,  ура; спасибо \r\n"
        let parsed = MyWords.parseCSV(text)
        #expect(parsed.words.map(\.en) == ["take off", "look up", "cheers"])
        #expect(parsed.words[1].example == "Look it up, please.")
        #expect(parsed.words[1].ru == "искать (в словаре)")
        #expect(parsed.words[2].ru == "ура; спасибо")
        #expect(parsed.words[2].example == nil)
        #expect(parsed.skippedLines == [5, 6])
        #expect(parsed.words[0].id == "my.take-off")
    }

    @Test func semicolonAndTabFilesWork() {
        #expect(MyWords.parseCSV("hello;привет\nbye;пока").words.map(\.ru) == ["привет", "пока"])
        #expect(MyWords.parseCSV("hello\tпривет\t\"Hi, you\"").words.first?.example == "Hi, you")
        #expect(MyWords.fields(of: "\"say \"\"hi\"\"\",сказать", separator: ",") == ["say \"hi\"", "сказать"])
    }

    @Test func addingTwiceUpdatesAndRemovingWorksInAnyOrder() throws {
        let first = try myEvent(EventType.myWordAdded, MyWordAdded(en: "Take  off", ru: "взлетать"), day: 1)
        let update = try myEvent(
            EventType.myWordAdded, MyWordAdded(en: "take off", ru: "снимать", example: "Take off your coat."),
            day: 1, minute: 1)
        let other = try myEvent(EventType.myWordAdded, MyWordAdded(en: "cheers", ru: "ура"), day: 1, minute: 2)
        let removed = try myEvent(EventType.myWordRemoved, MyWordRemoved(id: "my.cheers"), day: 2)
        let state = LearnerState(replaying: [first, update, other])
        #expect(state.myWords.map(\.id) == ["my.take-off", "my.cheers"])
        #expect(state.myWords.first?.ru == "снимать")
        #expect(state.myWords.first?.en == "take off")
        let after = LearnerState(replaying: [first, update, other, removed])
        #expect(after.myWords.map(\.id) == ["my.take-off"])
        // Invalid payloads are ignored.
        let bad = try myEvent(EventType.myWordAdded, MyWordAdded(en: "  ", ru: "что-то"), day: 3)
        #expect(LearnerState(replaying: [bad]).myWords.isEmpty)
    }

    @Test func myWordsJoinTheLibraryAndComeAfterQueuedWords() throws {
        let base = testLibrary(count: 20)
        var state = LearnerState()
        state.apply(try myEvent(EventType.myWordAdded, MyWordAdded(en: "cheers", ru: "ура"), day: 1))
        state.apply(try myEvent(EventType.itemQueued, ItemQueued(item: "w.word9"), day: 1, minute: 1))
        let library = base.adding(state.myWords)
        let item = try #require(library.word("my.cheers"))
        #expect(item.kind == .mine)
        #expect(item.meanings.first?.ru == "ура")
        #expect(library.words(in: .mine).map(\.id) == ["my.cheers"])
        #expect(library.adding(state.myWords).words.count == 21)
        var settings = AppSettings()
        settings.newItemsPerDay = 3
        let plan = SessionPlanner.plan(mode: .walk, library: library, state: state, today: 1, settings: settings)
        #expect(plan.map(\.wordID) == ["w.word9", "my.cheers", "w.word1"])
    }
}
