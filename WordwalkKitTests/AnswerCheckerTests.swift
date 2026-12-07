import Foundation
import Testing

@testable import WordwalkKit

struct AnswerCheckerTests {
    let checker = AnswerChecker(contractions: [
        Contraction(short: "don't", full: ["do not"], register: .neutral),
        Contraction(short: "I'm", full: ["I am"], register: .neutral),
        Contraction(short: "he's", full: ["he is", "he has"], register: .neutral),
        Contraction(short: "wanna", full: ["want to"], register: .informal),
        Contraction(short: "gonna", full: ["going to"], register: .informal),
    ])

    @Test func normalizationIgnoresCaseSpacesAndPunctuation() {
        #expect(AnswerChecker.normalize("  Hello   World! ") == "hello world")
        #expect(AnswerChecker.normalize("I\u{2019}m fine.") == "i'm fine")
        #expect(AnswerChecker.normalize("Yes, I do?!") == "yes i do")
        #expect(AnswerChecker.normalize("well-known") == "well-known")
        #expect(AnswerChecker.normalize("'quoted'") == "quoted")
    }

    @Test func exactAndNormalizedAnswersAreCorrect() {
        #expect(checker.check("House", accepted: ["house"]) == .correct)
        #expect(checker.check(" house. ", accepted: ["house"]) == .correct)
        #expect(checker.check("Make sure", accepted: ["make sure"]) == .correct)
    }

    @Test func anyLetterDifferenceIsAnError() {
        guard case .wrong(let expected, let diff) = checker.check("hous", accepted: ["house"]) else {
            Issue.record("expected wrong")
            return
        }
        #expect(expected == "house")
        #expect(diff == [.same("hous"), .missing("e")])
        #expect(!checker.check("houze", accepted: ["house"]).isCorrect)
    }

    @Test func standardContractionsEqualTheirFullForm() {
        #expect(checker.check("I don't know", accepted: ["I do not know"]) == .correct)
        #expect(checker.check("I do not know", accepted: ["I don't know"]) == .correct)
        #expect(checker.check("I\u{2019}m here", accepted: ["I am here"]) == .correct)
        #expect(checker.check("he's gone", accepted: ["he has gone"]) == .correct)
        #expect(checker.check("he's tired", accepted: ["he is tired"]) == .correct)
    }

    @Test func informalReductionsAreAcceptedWithANote() {
        #expect(checker.check("I wanna go", accepted: ["I want to go"]) == .correctInformal(written: "I want to go"))
        #expect(checker.check("wanna", accepted: ["wanna"]) == .correct)
    }

    @Test func synonymsAreNotErrors() {
        #expect(checker.check("big", accepted: ["large"], synonyms: ["big", "huge"]) == .synonym("large"))
        #expect(checker.check("Huge!", accepted: ["large"], synonyms: ["big", "huge"]) == .synonym("large"))
        #expect(!checker.check("small", accepted: ["large"], synonyms: ["big"]).isCorrect)
    }

    @Test func cyrillicIsNotGraded() {
        #expect(checker.check("рщгыу", accepted: ["house"]) == .wrongLayout)
        #expect(checker.check("hoусе", accepted: ["house"]) == .wrongLayout)
    }

    @Test func theClosestAcceptedVariantIsShown() {
        guard case .wrong(let expected, _) = checker.check("colr", accepted: ["color", "hue"]) else {
            Issue.record("expected wrong")
            return
        }
        #expect(expected == "color")
    }

    @Test func diffMarksExtraAndMissingLetters() {
        #expect(AnswerChecker.diff("helo", "hello") == [.same("hel"), .missing("l"), .same("o")])
        #expect(AnswerChecker.diff("helllo", "hello") == [.same("hell"), .extra("l"), .same("o")])
        #expect(AnswerChecker.diff("", "go") == [.missing("go")])
        #expect(AnswerChecker.diff("go", "") == [.extra("go")])
        #expect(AnswerChecker.distance("kitten", "sitting") == 3)
    }
}
