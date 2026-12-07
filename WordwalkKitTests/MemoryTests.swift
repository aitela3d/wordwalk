import Foundation
import Testing

@testable import WordwalkKit

/// Milliseconds at noon UTC of the given study day number.
func noon(ofDay day: Int) -> Int64 {
    Int64(day) * 86_400_000 + 12 * 3_600_000
}

func reviewEvent(
    _ item: String, _ grade: Grade, day: Int, minute: Int = 0, uuid: String = UUID().uuidString
) throws -> Event {
    let payload = try JSONCoding.encoder.encode(ReviewGraded(item: item, grade: grade, exercise: "typeEnglish"))
    return Event(
        uuid: uuid, ts: noon(ofDay: day) + Int64(minute) * 60_000, tz: 0, type: EventType.reviewGraded,
        payload: String(decoding: payload, as: UTF8.self), device: "test")
}

func knownEvent(_ item: String, day: Int, source: ItemKnown.Source = .button) throws -> Event {
    let payload = try JSONCoding.encoder.encode(ItemKnown(item: item, source: source))
    return Event(
        uuid: UUID().uuidString, ts: noon(ofDay: day), tz: 0, type: EventType.itemKnown,
        payload: String(decoding: payload, as: UTF8.self), device: "test")
}

struct MemoryTests {
    @Test func firstReviewCreatesACard() throws {
        let memory = Memory(replaying: [try reviewEvent("w.go", .good, day: 100)])
        let card = try #require(memory["w.go"])
        #expect(card.stability == 2.3065)
        #expect(card.reps == 1)
        #expect(card.lapses == 0)
        #expect(card.firstReviewDay == 100)
        #expect(card.dueDay(retention: 0.9) == 102)
    }

    @Test func againStaysDueTheSameDay() throws {
        let memory = Memory(replaying: [try reviewEvent("w.go", .again, day: 100)])
        #expect(memory["w.go"]?.dueDay(retention: 0.9) == 100)
    }

    @Test func sameDayRepeatsDoNotCountAsLapses() throws {
        let memory = Memory(replaying: [
            try reviewEvent("w.go", .good, day: 100),
            try reviewEvent("w.go", .again, day: 100, minute: 2),
            try reviewEvent("w.go", .good, day: 100, minute: 5),
        ])
        let card = try #require(memory["w.go"])
        #expect(card.lapses == 0)
        #expect(card.reps == 3)
        #expect(abs(card.stability - 0.8281648000472625) < 1e-12)
        #expect(card.dueDay(retention: 0.9) == 101)
    }

    @Test func forgettingOnALaterDayIsALapseAndSixMakeALeech() throws {
        var events = [try reviewEvent("w.go", .good, day: 1)]
        for lapse in 1...6 {
            events.append(try reviewEvent("w.go", .again, day: 1 + lapse * 3))
            events.append(try reviewEvent("w.go", .good, day: 1 + lapse * 3, minute: 5))
        }
        let memory = Memory(replaying: events)
        let card = try #require(memory["w.go"])
        #expect(card.lapses == 6)
        #expect(card.isWeak)
        #expect(!card.isLearned)
    }

    @Test func goodReviewsGrowTheInterval() throws {
        var events: [Event] = []
        var day = 10
        var memory = Memory()
        var lastInterval = 0
        for _ in 0..<5 {
            let event = try reviewEvent("w.go", .good, day: day)
            events.append(event)
            memory.apply(event)
            let card = try #require(memory["w.go"])
            let due = card.dueDay(retention: 0.9)
            #expect(due - day >= lastInterval)
            lastInterval = due - day
            day = due
        }
        #expect(lastInterval > 30)
        #expect(memory["w.go"]?.isLearned == true)
    }

    @Test func iKnowThisSchedulesAboutTenDays() throws {
        let memory = Memory(replaying: [try knownEvent("w.house", day: 50)])
        let card = try #require(memory["w.house"])
        #expect(card.stability == Memory.knownStability)
        #expect(card.firstReviewDay == nil)
        #expect((58...62).contains(card.dueDay(retention: 0.9)))
    }

    @Test func knownDoesNotLowerAStrongMemory() throws {
        var events: [Event] = []
        var day = 1
        for _ in 0..<6 {
            events.append(try reviewEvent("w.go", .easy, day: day))
            day += 40
        }
        let strong = Memory(replaying: events)
        let before = try #require(strong["w.go"])
        let after = Memory(replaying: events + [try knownEvent("w.go", day: day, source: .placement)])
        var expected = before
        expected.markedKnown = true
        #expect(after["w.go"] == expected)
    }

    @Test func knownWordsCountAsLearnedUntilForgotten() throws {
        let known = [try knownEvent("w.house", day: 50, source: .placement)]
        #expect(Memory(replaying: known)["w.house"]?.isLearned == true)

        let remembered = known + [try reviewEvent("w.house", .good, day: 70)]
        #expect(Memory(replaying: remembered)["w.house"]?.isLearned == true)

        let forgotten = known + [try reviewEvent("w.house", .again, day: 70)]
        let card = try #require(Memory(replaying: forgotten)["w.house"])
        #expect(!card.isLearned)
        #expect(!card.markedKnown)
    }

    @Test func replayIsDeterministic() throws {
        let events = [
            try reviewEvent("w.a", .good, day: 1),
            try reviewEvent("w.b", .hard, day: 1, minute: 1),
            try reviewEvent("w.a", .good, day: 4),
            try reviewEvent("w.b", .again, day: 5),
        ]
        let first = Memory(replaying: events)
        let second = Memory(replaying: events)
        #expect(first.cards == second.cards)
        #expect(first["w.a"]?.dueDay(retention: 0.9) == second["w.a"]?.dueDay(retention: 0.9))
    }

    @Test func unknownAndBrokenEventsAreIgnored() throws {
        let broken = Event(
            uuid: UUID().uuidString, ts: noon(ofDay: 3), tz: 0, type: EventType.reviewGraded, payload: "{\"x\":1}",
            device: "test")
        let future = Event(
            uuid: UUID().uuidString, ts: noon(ofDay: 3), tz: 0, type: "story.read", payload: "{}", device: "test")
        let memory = Memory(replaying: [broken, future])
        #expect(memory.cards.isEmpty)
    }

    @Test func fuzzIsStableForAUUID() {
        let uuid = "8F3C2B1A-0000-4000-8000-000000000001"
        #expect(Memory.fuzz(uuid) == Memory.fuzz(uuid))
        #expect((0..<1).contains(Memory.fuzz(uuid)))
        #expect(Memory.fuzz(uuid) != Memory.fuzz("8F3C2B1A-0000-4000-8000-000000000002"))
    }
}
