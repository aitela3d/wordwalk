import Foundation
import SwiftUI
import WordwalkKit

/// Drives a unit review or a level checkpoint (SPEC §8, type 10; §9): mixed questions, scored, no hints
/// and no feedback until the end, then the score and the list of mistakes. The result is one event.
@Observable
final class QuizController {
    enum Kind: Equatable {
        case unit(PathUnit)
        case checkpoint(Level)
    }

    enum Phase: Equatable {
        case question
        case summary
    }

    struct Answer: Identifiable, Equatable {
        let id = UUID()
        var prompt: String
        var given: String
        var expected: String
        var correct: Bool
    }

    let kind: Kind
    let questions: [QuizQuestion]
    private(set) var index = 0
    private(set) var phase: Phase = .question
    private(set) var answers: [Answer] = []
    var input = ""
    /// A note that does not grade the answer (keyboard layout, synonym).
    private(set) var note: LocalizedStringKey?
    private(set) var startXP: Int

    // Match pairs
    private(set) var matched: Set<String> = []
    private(set) var selectedLeft: String?
    private(set) var wrongFlash: String?

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private let checker: AnswerChecker
    @ObservationIgnored private let strictChecker = AnswerChecker()

    init(kind: Kind, questions: [QuizQuestion], model: AppModel) {
        self.kind = kind
        self.questions = questions
        self.model = model
        checker = AnswerChecker(contractions: model.library.contractions)
        startXP = model.learner.xp(on: model.today)
        prepare()
    }

    var question: QuizQuestion? { questions.indices.contains(index) ? questions[index] : nil }

    var level: Level {
        switch kind {
        case .unit(let unit): unit.level
        case .checkpoint(let level): level
        }
    }

    var scoredTotal: Int { questions.filter(\.isScored).count }
    var correctCount: Int { answers.filter(\.correct).count }
    var score: Double { scoredTotal == 0 ? 0 : Double(correctCount) / Double(scoredTotal) }
    var passed: Bool { score >= PathRecord.passMark }
    var mistakes: [Answer] { answers.filter { !$0.correct } }
    var fractionDone: Double { questions.isEmpty ? 1 : Double(index) / Double(questions.count) }

    var earnedXP: Int {
        guard let model else { return 0 }
        return max(0, model.learner.xp(on: model.today) - startXP)
    }

    func word(_ id: String) -> Word? { model?.library.word(id) }
    func topic(_ id: String) -> GrammarTopic? { model?.library.grammarTopic(id) }

    // MARK: Typed answers

    func submit() {
        guard phase == .question, let question else { return }
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        guard let target = typedTarget(for: question) else { return }
        let verdict = target.checker.check(typed, accepted: target.accepted, synonyms: target.synonyms)
        switch verdict {
        case .wrongLayout:
            note = "session.switchLayout"
            return
        case .synonym(let word):
            note = "session.synonym \(word)"
            input = ""
            return
        case .wrong(let expected, _):
            record(prompt: target.prompt, given: typed, expected: expected, correct: false)
        default:
            record(prompt: target.prompt, given: typed, expected: target.accepted.first ?? "", correct: true)
        }
    }

    /// "I don't know": a wrong answer with nothing typed.
    func giveUp() {
        guard phase == .question, let question else { return }
        if let target = typedTarget(for: question) {
            record(prompt: target.prompt, given: "", expected: target.accepted.first ?? "", correct: false)
        } else if case .grammar(let topicID, let number) = question, let exercise = exercise(topicID, number),
            case .choose(let choose) = exercise
        {
            record(prompt: choose.prompt, given: "", expected: choose.sentence, correct: false)
        }
    }

    func appendTile(_ tile: String) {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        input = trimmed.isEmpty ? tile : trimmed + " " + tile
    }

    /// Removes the last word (⌫ on the tile row).
    func removeLastTile() {
        var words = input.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return }
        words.removeLast()
        input = words.joined(separator: " ")
    }

    // MARK: Choices

    func choose(_ option: Int) {
        guard phase == .question, case .grammar(let topicID, let number) = question,
            let exercise = exercise(topicID, number), case .choose(let choose) = exercise,
            choose.options.indices.contains(option)
        else { return }
        record(
            prompt: choose.prompt, given: choose.options[option], expected: choose.sentence,
            correct: option == choose.answer)
    }

    // MARK: Match pairs (not scored)

    func selectLeft(_ id: String) {
        guard !matched.contains(id) else { return }
        selectedLeft = selectedLeft == id ? nil : id
        wrongFlash = nil
    }

    func selectRight(_ id: String) {
        guard let left = selectedLeft, !matched.contains(id) else { return }
        if left == id {
            matched.insert(id)
            selectedLeft = nil
            wrongFlash = nil
            if case .matchPairs(let ids) = question, matched.isSuperset(of: ids) {
                advance()
            }
        } else {
            wrongFlash = id
            selectedLeft = nil
        }
    }

    // MARK: Flow

    func close() {
        model?.quiz = nil
    }

    func again() {
        switch kind {
        case .unit(let unit): model?.startUnitReview(unit)
        case .checkpoint(let level): model?.startCheckpoint(level)
        }
    }

    func speak(_ text: String) {
        model?.speak(text)
    }

    // MARK: UI tests

    /// "type|<answer>", "choose|optionN", "pairs|" or "summary|".
    var testAnswer: String {
        guard phase == .question, let question else { return "summary|" }
        switch question {
        case .matchPairs: return "pairs|"
        case .grammar(let topicID, let number):
            if case .choose(let choose) = exercise(topicID, number) { return "choose|option\(choose.answer + 1)" }
            return "type|" + (typedTarget(for: question)?.accepted.first ?? "")
        default:
            return "type|" + (typedTarget(for: question)?.accepted.first ?? "")
        }
    }

    func fillTestAnswer(wrong: Bool) {
        guard phase == .question, let question else { return }
        if case .matchPairs(let ids) = question {
            for id in ids where !matched.contains(id) {
                selectLeft(id)
                selectRight(id)
            }
            return
        }
        guard let target = typedTarget(for: question) else { return }
        input = wrong ? "xyz" : target.accepted.first ?? ""
    }

    // MARK: Internals

    private struct TypedTarget {
        var prompt: String
        var accepted: [String]
        var synonyms: [String] = []
        var checker: AnswerChecker
    }

    private func exercise(_ topicID: String, _ number: Int) -> GrammarExercise? {
        guard let topic = topic(topicID), topic.exercises.indices.contains(number) else { return nil }
        return topic.exercises[number]
    }

    private func typedTarget(for question: QuizQuestion) -> TypedTarget? {
        switch question {
        case .typeEnglish(let id):
            guard let word = word(id) else { return nil }
            return TypedTarget(
                prompt: word.mainMeaning?.ru ?? "", accepted: word.typedAnswers,
                synonyms: model?.library.acceptableSynonyms(for: word) ?? [], checker: checker)
        case .cloze(let id, let cloze):
            let strict = word(id)?.isContraction == true
            return TypedTarget(
                prompt: cloze.sentence, accepted: [cloze.answer], checker: strict ? strictChecker : checker)
        case .tiles(let tiles):
            return TypedTarget(prompt: tiles.russian, accepted: [tiles.english], checker: checker)
        case .grammar(let topicID, let number):
            guard case .fix(let fix) = exercise(topicID, number) else { return nil }
            return TypedTarget(prompt: fix.wrong, accepted: fix.accepted, checker: checker)
        case .matchPairs:
            return nil
        }
    }

    private func record(prompt: String, given: String, expected: String, correct: Bool) {
        answers.append(Answer(prompt: prompt, given: given, expected: expected, correct: correct))
        advance()
    }

    private func advance() {
        index += 1
        if index >= questions.count {
            finish()
        } else {
            prepare()
        }
    }

    private func prepare() {
        note = nil
        matched = []
        selectedLeft = nil
        wrongFlash = nil
        if case .grammar(let topicID, let number) = question, case .fix(let fix) = exercise(topicID, number) {
            input = fix.wrong
        } else {
            input = ""
        }
    }

    private func finish() {
        phase = .summary
        switch kind {
        case .unit(let unit):
            model?.recordUnitTest(
                UnitTested(unit: unit.id, score: score, passed: passed, perfect: correctCount == scoredTotal))
        case .checkpoint(let level):
            model?.recordCheckpoint(CheckpointTested(level: level, score: score, passed: passed))
        }
    }
}
