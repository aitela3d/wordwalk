import Foundation
import WordwalkKit

/// Runs the placement test on screen (SPEC §7.2).
@Observable
final class PlacementController {
    enum Phase: Equatable {
        case intro
        case testing
        case result
    }

    private(set) var test: PlacementTest
    private(set) var phase: Phase = .intro
    private(set) var choice: (options: [String], correct: Int) = ([], 0)
    /// The option picked in a check, shown for a moment before moving on.
    private(set) var picked: Int?
    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private let seed = Int.random(in: 1...1_000_000)

    init(model: AppModel) {
        self.model = model
        test = PlacementTest(library: model.library, seed: seed)
    }

    var word: Word? {
        switch test.step {
        case .ask(let question), .verify(let question): model?.library.word(question.wordID)
        case .finished: nil
        }
    }

    var isVerifying: Bool {
        if case .verify = test.step { return true }
        return false
    }

    func begin() {
        phase = .testing
        prepare()
    }

    func answer(know: Bool) {
        guard phase == .testing, !isVerifying else { return }
        test.answer(know: know)
        prepare()
    }

    func pick(_ index: Int) {
        guard phase == .testing, isVerifying, picked == nil, choice.options.indices.contains(index) else { return }
        picked = index
        let correct = index == choice.correct
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            picked = nil
            test.verification(correct: correct)
            prepare()
        }
    }

    func speak() {
        if let word { model?.speak(word.lemma) }
    }

    func finish() {
        model?.finishPlacement(knownWordIDs: test.knownWordIDs, summary: test.summary)
    }

    func skip() {
        model?.skipPlacement()
    }

    func close() {
        model?.placement = nil
    }

    private func prepare() {
        if test.step == .finished {
            phase = .result
            return
        }
        if isVerifying, let word, let library = model?.library {
            choice = Choices.meanings(for: word, in: library, seed: seed &+ word.rank)
        }
    }
}
