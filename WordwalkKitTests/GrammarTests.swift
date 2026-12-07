import Foundation
import Testing

@testable import WordwalkKit

func grammarEvent(_ topic: String, exercise: Int, correct: Bool, day: Int, minute: Int = 0) throws -> Event {
    let payload = try JSONCoding.encoder.encode(GrammarAnswered(topic: topic, exercise: exercise, correct: correct))
    return Event(
        uuid: UUID().uuidString, ts: noon(ofDay: day) + Int64(minute) * 60_000, tz: 0,
        type: EventType.grammarAnswered, payload: String(decoding: payload, as: UTF8.self), device: "test")
}

private let topicJSON = """
    {"id": "g.a1.to-be", "level": "A1", "order": 1, "title": {"en": "to be", "ru": "Глагол to be"},
     "summary": "Глагол «быть».", "explanation": ["Абзац."],
     "table": {"columns": ["Лицо", "Форма"], "rows": [["I", "am"], ["he", "is"]]},
     "examples": [{"en": "I am here.", "ru": "Я здесь."}],
     "mistakes": [{"wrong": "I here.", "right": "I am here.", "note": "Нужен глагол."}],
     "exercises": [
       {"type": "choose", "prompt": "She ___ a doctor.", "options": ["am", "is", "are"], "answer": 1,
        "ru": "Она врач.", "explain": "she → is"},
       {"type": "fix", "wrong": "He are tired.", "accepted": ["He is tired.", "He's tired."],
        "ru": "Он устал.", "explain": "he → is"},
       {"type": "choose", "prompt": "They ___ here.", "options": ["is", "are"], "answer": 1,
        "ru": "Они здесь.", "explain": "they → are"}
     ]}
    """

private func sampleTopic() throws -> GrammarTopic {
    try JSONDecoder().decode(GrammarTopic.self, from: Data(topicJSON.utf8))
}

struct GrammarTests {
    @Test func decodesBothExerciseTypes() throws {
        let topic = try sampleTopic()
        #expect(topic.level == .a1)
        guard case .choose(let choose) = topic.exercises[0], case .fix(let fix) = topic.exercises[1] else {
            Issue.record("wrong exercise types")
            return
        }
        #expect(choose.sentence == "She is a doctor.")
        #expect(fix.accepted.first == "He is tired.")
        #expect(topic.exercises[1].rightSentence == "He is tired.")
        let encoded = try JSONEncoder().encode(topic)
        #expect(try JSONDecoder().decode(GrammarTopic.self, from: encoded) == topic)
    }

    @Test func correctAnswersGiveXPOncePerExercisePerDay() throws {
        let events = [
            try grammarEvent("g.a1.to-be", exercise: 0, correct: true, day: 1, minute: 0),
            try grammarEvent("g.a1.to-be", exercise: 1, correct: false, day: 1, minute: 1),
            try grammarEvent("g.a1.to-be", exercise: 0, correct: true, day: 1, minute: 2),
            try grammarEvent("g.a1.to-be", exercise: 1, correct: true, day: 1, minute: 3),
            try grammarEvent("g.a1.to-be", exercise: 0, correct: true, day: 2),
        ]
        let state = LearnerState(replaying: events)
        #expect(state.xp(on: 1) == 2 * LearnerState.xpPerCorrectReview)
        #expect(state.xp(on: 2) == LearnerState.xpPerCorrectReview)
        #expect(state.days[1]?.answers == 4)
        #expect(state.days[1]?.correct == 3)
        let progress = try #require(state.grammarProgress("g.a1.to-be"))
        #expect(progress.correct == [0, 1])
        #expect(progress.answers == 5)
        let topic = try sampleTopic()
        #expect(abs(progress.completion(of: topic) - 2.0 / 3.0) < 0.001)
        #expect(!progress.isDone(topic))
    }

    @Test func practiceAsksMistakesAgainOnce() throws {
        let topic = try sampleTopic()
        var practice = GrammarPractice(topic: topic, seed: 7)
        #expect(Set(practice.queue) == [0, 1, 2])
        let first = try #require(practice.current)
        practice.answer(correct: false)
        practice.next()
        practice.answer(correct: true)
        practice.next()
        practice.answer(correct: true)
        practice.next()
        #expect(practice.current == first)
        practice.answer(correct: false)
        practice.next()
        #expect(practice.isFinished)
        #expect(practice.answered == 3)
        #expect(practice.firstTryCorrect == 2)
        #expect(GrammarPractice(topic: topic, seed: 7).queue == GrammarPractice(topic: topic, seed: 7).queue)
    }

    @Test func bundledGrammarIsAnswerable() throws {
        let content = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("content")
        let bundled = try ContentLibrary.load(from: content)
        #expect(bundled.grammar.count >= 40)
        #expect(bundled.grammar.map(\.order) == bundled.grammar.map(\.order).sorted())
        let checker = AnswerChecker(contractions: bundled.contractions)
        for topic in bundled.grammar {
            #expect(bundled.grammarTopic(topic.id) == topic)
            for exercise in topic.exercises {
                switch exercise {
                case .choose(let choose):
                    #expect(choose.options.indices.contains(choose.answer), "\(topic.id): \(choose.prompt)")
                    #expect(choose.prompt.components(separatedBy: GrammarExercise.Choose.gap).count == 2)
                case .fix(let fix):
                    for right in fix.accepted {
                        #expect(checker.check(right, accepted: fix.accepted) == .correct, "\(topic.id): \(right)")
                    }
                    #expect(!checker.check(fix.wrong, accepted: fix.accepted).isCorrect, "\(topic.id): \(fix.wrong)")
                }
            }
        }
    }
}
