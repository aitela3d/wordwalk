import Foundation
import SwiftUI
import WordwalkKit

/// Drives one study session on screen: the current exercise, the typed answer, feedback and grading.
/// Every graded answer becomes a `review.graded` event when the learner moves on (or leaves), so the
/// session can stop at any moment without losing progress.
@Observable
final class SessionController {
    enum Phase: Equatable {
        case question
        case feedback(Feedback)
        case summary
    }

    struct Feedback: Equatable {
        var correct: Bool
        /// The answer the learner should have given (typed exercises).
        var expected: String
        var diff: [DiffSegment]
        /// An informal reduction was typed for the written form.
        var informalNote: String?
        /// The option picked in "choose the meaning".
        var chosen: Int?
    }

    private struct PendingAnswer {
        var review: ReviewGraded
        var correct: Bool
    }

    let mode: SessionMode
    private(set) var engine: SessionEngine
    private(set) var phase: Phase = .question
    var input = ""
    /// A short note under the input that does not grade the answer (layout, synonym, homophone).
    private(set) var note: LocalizedStringKey?
    private(set) var hintLetters = 0
    private(set) var choice: (options: [String], correct: Int) = ([], 0)
    private(set) var cloze: Cloze?
    private(set) var streak = 0
    /// Biscuit's reactions to the answers (SPEC §13).
    private(set) var reactions = MascotReactions()
    private(set) var startXP: Int
    /// The session's items, for "Repeat aloud" on the summary.
    let wordIDs: [String]

    @ObservationIgnored private var usedHelp = false
    @ObservationIgnored private var shownAt = Date()
    @ObservationIgnored private var pending: PendingAnswer?
    @ObservationIgnored private weak var model: AppModel?
    /// Knows every contraction from the content (SPEC §7.3).
    @ObservationIgnored private let checker: AnswerChecker
    /// For contraction items: "I am" is not the answer when the exercise asks for "I'm".
    @ObservationIgnored private let strictChecker = AnswerChecker()

    init(mode: SessionMode, items: [PlannedItem], model: AppModel) {
        self.mode = mode
        self.model = model
        wordIDs = items.map(\.wordID)
        checker = AnswerChecker(contractions: model.library.contractions)
        engine = SessionEngine(items: items, library: model.library, memory: model.learner.memory)
        startXP = model.learner.xp(on: model.today)
        prepareCurrent()
    }

    var exercise: Exercise? { engine.current }

    /// The item's memory state for the card after the answer: status, the `weak` tag and, for a leech,
    /// an extra example and its collocations (SPEC §7.1).
    func card(for wordID: String) -> CardState? { model?.learner.memory[wordID] }

    /// The current step and its right answer for UI tests: "kind|answer", where the answer is
    /// an option number or the text to type; an intro card gives its item id instead.
    var testAnswer: String {
        guard phase == .question, let exercise else { return phase == .summary ? "summary|" : "feedback|" }
        switch exercise.kind {
        case .intro: return "intro|\(exercise.wordID)"
        case .chooseMeaning: return "chooseMeaning|option\(choice.correct + 1)"
        default: return "\(exercise.kind.rawValue)|\(accepted.first ?? "")"
        }
    }

    /// UI tests: fills in the right answer or a near miss, whatever the keyboard layout is.
    func fillTestAnswer(wrong: Bool) {
        guard phase == .question, let answer = accepted.first else { return }
        input = wrong ? String(answer.dropLast()) + "q" : answer
    }
    var word: Word? { exercise.flatMap { model?.library.word($0.wordID) } }
    var earnedXP: Int { max(0, (model?.learner.xp(on: model?.today ?? 0) ?? 0) - startXP) }

    /// The hint: the first letters of the expected answer.
    var hintText: String? {
        guard hintLetters > 0, let answer = accepted.first else { return nil }
        return String(answer.prefix(hintLetters)) + (hintLetters < answer.count ? "…" : "")
    }

    // MARK: Actions

    func introGotIt() {
        engine.introSeen()
        prepareCurrent()
    }

    func introKnown() {
        guard let exercise, exercise.kind == .intro else { return }
        model?.recordKnown(exercise.wordID)
        engine.markKnown()
        afterAdvance()
    }

    func submit() {
        guard phase == .question, let exercise, let word else { return }
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let synonyms = exercise.kind == .typeEnglish ? model?.library.acceptableSynonyms(for: word) ?? [] : []
        let activeChecker = word.isContraction ? strictChecker : checker
        let verdict = activeChecker.check(typed, accepted: accepted, synonyms: synonyms)
        switch verdict {
        case .wrongLayout:
            note = "session.switchLayout"
            return
        case .synonym(let target):
            note = "session.synonym \(target)"
            input = ""
            return
        default:
            break
        }
        if exercise.kind == .listenType, !verdict.isCorrect,
            let main = accepted.first, Homophones.areHomophones(AnswerChecker.normalize(typed), main.lowercased())
        {
            note = "session.homophone"
            input = ""
            return
        }
        switch verdict {
        case .correct:
            grade(correct: true, feedback: Feedback(correct: true, expected: accepted.first ?? "", diff: []))
        case .correctInformal(let written):
            grade(
                correct: true,
                feedback: Feedback(correct: true, expected: written, diff: [], informalNote: written))
        case .wrong(let expected, let diff):
            grade(correct: false, feedback: Feedback(correct: false, expected: expected, diff: diff))
        default:
            break
        }
    }

    /// "I don't know": counts as a wrong answer and shows the right one.
    func giveUp() {
        guard phase == .question, let exercise, exercise.kind.isGraded else { return }
        let expected = exercise.kind == .chooseMeaning ? "" : accepted.first ?? ""
        grade(correct: false, feedback: Feedback(correct: false, expected: expected, diff: []))
    }

    func choose(_ index: Int) {
        guard phase == .question, exercise?.kind == .chooseMeaning, choice.options.indices.contains(index) else {
            return
        }
        let correct = index == choice.correct
        grade(correct: correct, feedback: Feedback(correct: correct, expected: "", diff: [], chosen: index))
    }

    func revealHint() {
        guard phase == .question, let answer = accepted.first, hintLetters < answer.count else { return }
        hintLetters += 1
        usedHelp = true
    }

    func replay() {
        guard let word else { return }
        if phase == .question, exercise?.kind == .listenType { usedHelp = true }
        if exercise?.kind == .cloze, phase == .question { return }
        model?.speak(word.lemma)
    }

    func speak(_ text: String) {
        model?.speak(text)
    }

    /// Moves on from feedback. "Too easy" turns a correct answer into Easy (SPEC §7.1).
    func next(tooEasy: Bool = false) {
        guard case .feedback = phase else { return }
        commitPending(tooEasy: tooEasy)
        afterAdvance()
    }

    /// Leaves the session; a graded answer still waiting for "Continue" is saved first.
    /// Up to six example sentences of this session's items, for shadowing (SPEC §8).
    var shadowingLines: [ShadowLine] {
        guard let library = model?.library else { return [] }
        let examples = wordIDs.compactMap { library.word($0)?.examples.first }
        return examples.prefix(6).enumerated().map { ShadowLine(id: $0.offset, en: $0.element.en, ru: $0.element.ru) }
    }

    func startShadowing() {
        let lines = shadowingLines
        close()
        model?.startShadowing(lines)
    }

    func close() {
        commitPending(tooEasy: false, advance: false)
        model?.activeSession = nil
    }

    // MARK: Internals

    private var accepted: [String] {
        guard let exercise, let word else { return [] }
        switch exercise.kind {
        case .cloze:
            return [cloze?.answer ?? word.lemma]
        case .typeEnglish:
            let answers = [word.lemma] + (word.accepted ?? [])
            return word.pos.contains(.verb) ? answers + answers.map { "to " + $0 } : answers
        default:
            return [word.lemma] + (word.accepted ?? [])
        }
    }

    private func grade(correct: Bool, feedback: Feedback) {
        guard let exercise else { return }
        let seconds = Date().timeIntervalSince(shownAt)
        let grade = Grade.from(correct: correct, usedHelp: usedHelp, seconds: seconds)
        pending = PendingAnswer(
            review: ReviewGraded(
                item: exercise.wordID, grade: grade, exercise: exercise.kind.rawValue, ms: Int(seconds * 1000)),
            correct: correct)
        streak = correct ? streak + 1 : 0
        reactions.answered(correct: correct)
        model?.play(correct ? .correct : .wrong)
        note = nil
        phase = .feedback(feedback)
        if let word, exercise.kind != .chooseMeaning || correct {
            model?.speak(word.lemma)
        }
    }

    /// Saves the graded answer. `advance: false` keeps the screen as it is (the session is closing).
    private func commitPending(tooEasy: Bool, advance: Bool = true) {
        guard let answer = pending else { return }
        pending = nil
        var review = answer.review
        if tooEasy, answer.correct { review.grade = .easy }
        model?.recordReview(review)
        if advance { engine.answer(correct: answer.correct) }
    }

    private func afterAdvance() {
        if engine.isFinished {
            phase = .summary
        } else {
            prepareCurrent()
        }
    }

    private func prepareCurrent() {
        phase = engine.isFinished ? .summary : .question
        reactions.waiting()
        input = ""
        note = nil
        hintLetters = 0
        usedHelp = false
        shownAt = Date()
        cloze = nil
        guard let exercise, let word, let library = model?.library else { return }
        switch exercise.kind {
        case .chooseMeaning:
            choice = Choices.meanings(for: word, in: library, seed: word.rank &* 31 &+ exercise.id)
            model?.speak(word.lemma)
        case .cloze:
            cloze = Cloze.make(for: word)
        case .listenType, .intro:
            model?.speak(word.lemma)
        case .typeEnglish:
            break
        }
    }
}
