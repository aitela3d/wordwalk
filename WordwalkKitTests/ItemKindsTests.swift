import Foundation
import Testing

@testable import WordwalkKit

/// Phase 3: Spoken extras, phrases and contractions in the shared queue (SPEC §6.2, §6.5, §7.3).
struct ItemKindsTests {
    private let library = ContentLibrary(words: [
        testWord("go", rank: 50),
        testPhrase(
            "give up", rank: 50, forms: ["give up", "gives up", "gave up"], example: "She gave up after two tries."),
        testContraction("won't", full: ["will not"], rank: 40),
        testContraction("don't", full: ["do not"], rank: 41),
        testContraction("can't", full: ["cannot", "can not"], rank: 42),
        testContraction("isn't", full: ["is not"], rank: 43),
        testContraction("dunno", full: ["don't know"], rank: 600, register: .informal),
        testWord("know", rank: 60),
    ])

    @Test func queueOrderPutsWordsBeforePhrasesAtTheSameRank() {
        let ids = library.words.map(\.id)
        #expect(ids.firstIndex(of: "w.go") ?? 99 < ids.firstIndex(of: "p.give-up") ?? 0)
        #expect(ids.first == "c.won't")
    }

    @Test func bandsHoldOnlyNGSLWords() {
        #expect(library.words(in: .top100).map(\.id) == ["w.go", "w.know"])
        #expect(library.words(in: .category(.phrasal)).map(\.id) == ["p.give-up"])
        #expect(library.ngslWords.count == 2)
    }

    @Test func contractionsComeFromTheContent() {
        #expect(library.contractions.count == 5)
        let checker = AnswerChecker(contractions: library.contractions)
        #expect(checker.check("I won't go", accepted: ["I will not go"]) == .correct)
        #expect(checker.check("I dunno", accepted: ["I don't know"]) == .correctInformal(written: "I don't know"))
        #expect(checker.check("I dunno", accepted: ["I do not know"]) == .correctInformal(written: "I do not know"))
    }

    @Test func clozeFindsPhrasesAndContractions() {
        let phrase = Cloze.make(for: library.words.first { $0.kind == .phrase } ?? testWord("x", rank: 1))
        #expect(phrase?.answer == "gave up")
        #expect(phrase?.sentence == "She \(Cloze.blank) after two tries.")

        var wont = testContraction("won't", full: ["will not"], rank: 1)
        wont.examples = [
            Word.Example(en: "I won\u{2019}t be late.", ru: "Я не опоздаю.", enTatoeba: nil, ruTatoeba: nil)
        ]
        #expect(Cloze.make(for: wont)?.answer == "won\u{2019}t")

        let pronoun = testWord("i", rank: 1, example: "I'm sure I know it.")
        #expect(Cloze.make(for: pronoun)?.sentence == "I'm sure \(Cloze.blank) know it.")
    }

    @Test func contractionsChooseAmongFullForms() {
        guard let wont = library.word("c.won't") else {
            Issue.record("missing item")
            return
        }
        let choice = Choices.meanings(for: wont, in: library, seed: 3)
        #expect(choice.options.count == 4)
        #expect(choice.options[choice.correct] == "will not")
        #expect(Set(choice.options).isSubset(of: ["will not", "do not", "cannot", "is not", "don't know"]))
    }

    @Test func learnNewTakesOnlyTheChosenList() {
        let plan = SessionPlanner.plan(
            mode: .learnNew(.category(.phrasal)), library: library, state: LearnerState(), today: 1,
            settings: AppSettings())
        #expect(plan.map(\.wordID) == ["p.give-up"])
    }

    @Test func bundledContentLoads() throws {
        let content = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("content")
        let bundled = try ContentLibrary.load(from: content)
        #expect(bundled.ngslWords.count == 2809)
        #expect(bundled.words.contains { $0.kind == .spoken })
        #expect(bundled.words.filter { $0.kind == .phrase }.count >= 400)
        #expect(bundled.contractions.count >= 100)
        let checker = AnswerChecker(contractions: bundled.contractions)
        #expect(checker.check("I'm here", accepted: ["I am here"]) == .correct)
        #expect(checker.check("I wanna go", accepted: ["I want to go"]).isCorrect)
        for item in bundled.words where item.kind != .word && item.kind != .spoken {
            #expect(Cloze.make(for: item) != nil, "no cloze for \(item.id)")
        }
    }
}
