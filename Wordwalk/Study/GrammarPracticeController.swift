import Foundation
import SwiftUI
import WordwalkKit

/// Drives a grammar practice over the whole window (SPEC §8, type 6): pick the correct form with 1–4,
/// or edit the sentence until the mistake is gone. Every answer becomes a `grammar.answered` event at
/// once, so leaving in the middle loses nothing.
@Observable
final class GrammarPracticeController {
    enum Phase: Equatable {
        case question
        case feedback(Feedback)
        case summary
    }

    struct Feedback: Equatable {
        var correct: Bool
        /// The option picked in a choose exercise.
        var chosen: Int?
        /// The typed sentence against the right one (fix exercises, wrong answers).
        var diff: [DiffSegment] = []
        /// An informal reduction was typed for the written form.
        var informalNote: String?
        /// The accepted sentence closest to a wrong typed answer (what the diff compares with).
        var expected: String?
    }

    let topic: GrammarTopic
    private(set) var practice: GrammarPractice
    private(set) var phase: Phase = .question
    /// Biscuit's reactions to the answers (SPEC §13).
    private(set) var reactions = MascotReactions()
    var input = ""
    /// A note under the input that does not grade the answer (keyboard layout).
    private(set) var note: LocalizedStringKey?
    private(set) var startXP: Int

    @ObservationIgnored private weak var model: AppModel?
    /// Knows every contraction from the content, so "He's tired" equals "He is tired" (SPEC §7.3).
    @ObservationIgnored private let checker: AnswerChecker

    init(topic: GrammarTopic, model: AppModel) {
        self.topic = topic
        self.model = model
        practice = GrammarPractice(topic: topic, seed: UInt64.random(in: 0...UInt64.max))
        checker = AnswerChecker(contractions: model.library.contractions)
        startXP = model.learner.xp(on: model.today)
        prepareCurrent()
    }

    var exercise: GrammarExercise? { practice.exercise }

    var earnedXP: Int {
        guard let model else { return 0 }
        return max(0, model.learner.xp(on: model.today) - startXP)
    }

    /// The share of exercises behind us, for the progress bar.
    var fractionDone: Double {
        guard !practice.queue.isEmpty else { return 1 }
        let done = practice.position + (phase == .question ? 0 : 1)
        return min(1, Double(done) / Double(practice.queue.count))
    }

    var topicCompletion: Double {
        model?.learner.grammarProgress(topic.id)?.completion(of: topic) ?? 0
    }

    // MARK: Answers

    func choose(_ index: Int) {
        guard phase == .question, case .choose(let choose) = exercise else { return }
        let correct = index == choose.answer
        finish(correct: correct, feedback: Feedback(correct: correct, chosen: index))
    }

    func submit() {
        guard phase == .question, case .fix(let fix) = exercise else { return }
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        switch checker.check(typed, accepted: fix.accepted) {
        case .wrongLayout:
            note = "session.switchLayout"
        case .correct:
            finish(correct: true, feedback: Feedback(correct: true))
        case .correctInformal(let written):
            finish(correct: true, feedback: Feedback(correct: true, informalNote: written))
        case .synonym:
            finish(correct: false, feedback: Feedback(correct: false))
        case .wrong(let expected, let diff):
            finish(correct: false, feedback: Feedback(correct: false, diff: diff, expected: expected))
        }
    }

    /// "I don't know": shows the answer and counts as a wrong answer.
    func giveUp() {
        guard phase == .question, exercise != nil else { return }
        finish(correct: false, feedback: Feedback(correct: false))
    }

    func next() {
        guard case .feedback = phase else { return }
        practice.next()
        if practice.isFinished {
            phase = .summary
        } else {
            phase = .question
            prepareCurrent()
        }
    }

    /// A new round over all exercises in a new order.
    func again() {
        practice = GrammarPractice(topic: topic, seed: UInt64.random(in: 0...UInt64.max))
        phase = .question
        prepareCurrent()
    }

    func close() {
        model?.grammarPractice = nil
    }

    func speak(_ text: String) {
        model?.speak(text)
    }

    // MARK: UI tests

    /// "choose|optionN" or "fix|<sentence>", for UI tests.
    var testAnswer: String {
        guard phase == .question, let exercise else { return phase == .summary ? "summary|" : "feedback|" }
        switch exercise {
        case .choose(let choose): return "choose|option\(choose.answer + 1)"
        case .fix(let fix): return "fix|\(fix.accepted.first ?? "")"
        }
    }

    func fillTestAnswer(wrong: Bool) {
        guard phase == .question, case .fix(let fix) = exercise else { return }
        input = wrong ? fix.wrong : fix.accepted.first ?? ""
    }

    // MARK: Internals

    private func prepareCurrent() {
        note = nil
        reactions.waiting()
        // The learner edits the wrong sentence instead of typing it all again.
        if case .fix(let fix) = exercise {
            input = fix.wrong
        } else {
            input = ""
        }
    }

    private func finish(correct: Bool, feedback: Feedback) {
        guard let index = practice.current else { return }
        model?.recordGrammar(GrammarAnswered(topic: topic.id, exercise: index, correct: correct))
        practice.answer(correct: correct)
        reactions.answered(correct: correct)
        model?.play(correct ? .correct : .wrong)
        note = nil
        phase = .feedback(feedback)
        if let sentence = feedback.expected ?? exercise?.rightSentence {
            model?.speak(sentence)
        }
    }
}
