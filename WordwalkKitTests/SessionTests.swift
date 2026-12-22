import Foundation
import Testing

@testable import WordwalkKit

struct SessionPlannerTests {
    let library = testLibrary(count: 40)
    var settings: AppSettings {
        var settings = AppSettings()
        settings.newItemsPerDay = 5
        return settings
    }

    @Test func aFirstWalkIntroducesNewWordsInFrequencyOrder() {
        let plan = SessionPlanner.plan(
            mode: .walk, library: library, state: LearnerState(), today: 100, settings: settings)
        #expect(plan.map(\.wordID) == ["w.word1", "w.word2", "w.word3", "w.word4", "w.word5"])
        #expect(plan.allSatisfy { $0.stage == .fresh })
    }

    @Test func dueReviewsComeFirstAndNewItemsRespectTheDailyQuota() throws {
        let events = [
            try reviewEvent("w.word1", .good, day: 90),
            try reviewEvent("w.word2", .good, day: 100),
            try reviewEvent("w.word2", .good, day: 100, minute: 3),
            try reviewEvent("w.word3", .again, day: 100, minute: 4),
        ]
        let state = LearnerState(replaying: events)
        let plan = SessionPlanner.plan(mode: .walk, library: library, state: state, today: 100, settings: settings)
        #expect(plan.first == PlannedItem(wordID: "w.word1", stage: .review))
        #expect(plan.contains(PlannedItem(wordID: "w.word3", stage: .continuing(correct: 0, lastCorrect: false))))
        #expect(!plan.contains { $0.wordID == "w.word2" })
        // 2 of 5 new items were introduced today, so 3 fresh ones remain.
        #expect(plan.filter { $0.stage == .fresh }.map(\.wordID) == ["w.word4", "w.word5", "w.word6"])
    }

    @Test func reviewsAreNeverCapped() throws {
        var events: [Event] = []
        for index in 1...30 {
            events.append(try reviewEvent("w.word\(index)", .good, day: 10, minute: index))
        }
        let state = LearnerState(replaying: events)
        let plan = SessionPlanner.plan(
            mode: .reviewsOnly, library: library, state: state, today: 200, settings: settings)
        #expect(plan.count == 30)
        #expect(plan.allSatisfy { $0.stage == .review })
    }

    /// A word and a contraction can share a rank; without a rule for that the order changed from run to run.
    @Test func equallyUrgentReviewsAlwaysComeInTheSameOrder() throws {
        let words = (1...12).map { testWord("tie\($0)", rank: 7, ru: russianName($0)) }
        let ids = words.map(\.id).sorted()
        let events = try ids.reversed().map { try reviewEvent($0, .good, day: 10) }
        let plan = SessionPlanner.plan(
            mode: .reviewsOnly, library: ContentLibrary(words: words), state: LearnerState(replaying: events),
            today: 200, settings: settings)
        #expect(plan.map(\.wordID) == ids)
    }

    @Test func learnNewUsesTheChosenBand() {
        let big = testLibrary(count: 400)
        let plan = SessionPlanner.plan(
            mode: .learnNew(.band(.to300)), library: big, state: LearnerState(), today: 1, settings: settings)
        #expect(plan.first?.wordID == "w.word101")
        #expect(plan.count == 5)
    }

    @Test func weakWordsComeFirstInTheWeakSession() throws {
        var events = [try reviewEvent("w.word2", .good, day: 1), try reviewEvent("w.word1", .good, day: 1)]
        for lapse in 1...6 {
            events.append(try reviewEvent("w.word1", .again, day: 1 + lapse * 2))
            events.append(try reviewEvent("w.word1", .good, day: 1 + lapse * 2, minute: 1))
        }
        let state = LearnerState(replaying: events)
        let plan = SessionPlanner.plan(mode: .weakWords, library: library, state: state, today: 50, settings: settings)
        #expect(plan.first?.wordID == "w.word1")
    }
}

struct SessionEngineTests {
    let library = testLibrary(count: 10)

    @Test func aNewItemNeedsTwoCorrectAnswersEndingCorrect() {
        var engine = SessionEngine(
            items: [PlannedItem(wordID: "w.word1", stage: .fresh)], library: library, memory: Memory())
        #expect(engine.current?.kind == .intro)
        engine.introSeen()
        #expect(engine.current?.kind == .chooseMeaning)
        engine.answer(correct: true)
        #expect(!engine.isFinished)
        engine.answer(correct: false)
        #expect(engine.current?.kind == .typeEnglish)
        engine.answer(correct: true)
        #expect(engine.isFinished)
        #expect(engine.newLearned == ["w.word1"])
        #expect(engine.fractionDone == 1)
        #expect(engine.answerCount == 3)
        #expect(engine.correctCount == 2)
    }

    @Test func aWrongReviewComesBackAfterOtherCards() {
        let items = (1...5).map { PlannedItem(wordID: "w.word\($0)", stage: .review) }
        var engine = SessionEngine(items: items, library: library, memory: Memory())
        #expect(engine.current?.wordID == "w.word1")
        engine.answer(correct: false)
        #expect(engine.queue.map(\.wordID) == ["w.word2", "w.word3", "w.word4", "w.word1", "w.word5"])
        for _ in 0..<3 { engine.answer(correct: true) }
        #expect(engine.current?.wordID == "w.word1")
        #expect(engine.current?.kind == .typeEnglish)
        engine.answer(correct: true)
        engine.answer(correct: true)
        #expect(engine.isFinished)
        #expect(engine.doneCount == 5)
    }

    @Test func iKnowThisRemovesTheItem() {
        var engine = SessionEngine(
            items: [PlannedItem(wordID: "w.word1", stage: .fresh), PlannedItem(wordID: "w.word2", stage: .fresh)],
            library: library, memory: Memory())
        engine.markKnown()
        #expect(engine.current?.wordID == "w.word2")
        #expect(engine.doneCount == 1)
    }

    @Test func continuingItemsResumeWithTyping() {
        var engine = SessionEngine(
            items: [PlannedItem(wordID: "w.word1", stage: .continuing(correct: 1, lastCorrect: true))],
            library: library, memory: Memory())
        #expect(engine.current?.kind == .typeEnglish)
        engine.answer(correct: true)
        #expect(engine.isFinished)
    }
}

struct LearnerStateTests {
    @Test func xpCountsCorrectAnswersAndLearnedItems() throws {
        let state = LearnerState(replaying: [
            try reviewEvent("w.a", .good, day: 5),
            try reviewEvent("w.a", .again, day: 5, minute: 1),
            try reviewEvent("w.a", .good, day: 5, minute: 2),
            try reviewEvent("w.b", .hard, day: 5, minute: 3),
        ])
        // 3 correct answers × 2 XP + 1 item learned (2 correct on its first day) × 5 XP.
        #expect(state.xp(on: 5) == 11)
        #expect(state.isLearnedToday("w.a", today: 5))
        #expect(!state.isLearnedToday("w.b", today: 5))
        #expect(state.accuracy(lastDays: 7, today: 5) == 0.75)
        #expect(state.totalReviews == 4)
    }

    @Test func streakCountsGoalDaysAndResetsAfterAMiss() throws {
        var events: [Event] = [try settingEvent(.dailyGoalXP, .int(30), ts: noon(ofDay: 1) - 1000)]
        for day in [10, 11, 12, 14, 15] {
            for index in 0..<15 {
                events.append(try reviewEvent("w.r\(index)", .good, day: day, minute: index))
            }
        }
        let state = LearnerState(replaying: events)
        #expect(state.goalMet(on: 10))
        #expect(state.currentStreak(today: 15) == 2)
        #expect(state.currentStreak(today: 16) == 2)
        #expect(state.currentStreak(today: 17) == 0)
        #expect(state.bestStreak == 3)
        #expect(state.streakWasLost(today: 17))
        #expect(!state.streakWasLost(today: 16))
    }

    @Test func theGoalOfEachDayIsTheOneInEffectThatDay() throws {
        var events: [Event] = []
        for index in 0..<15 {
            events.append(try reviewEvent("w.r\(index)", .good, day: 3, minute: index))
        }
        events.append(try settingEvent(.dailyGoalXP, .int(100), ts: noon(ofDay: 4)))
        let state = LearnerState(replaying: events)
        #expect(!state.goalMet(on: 3))
        let lowGoal = LearnerState(
            replaying: [try settingEvent(.dailyGoalXP, .int(30), ts: noon(ofDay: 2))] + events.dropLast())
        #expect(lowGoal.goalMet(on: 3))
    }
}

struct PlacementTests {
    let library = testLibrary(count: 2809)

    @Test func knowingEverythingMarksWholeBands() {
        var test = PlacementTest(library: library, seed: 7)
        var steps = 0
        while test.step != .finished, steps < 500 {
            steps += 1
            switch test.step {
            case .ask: test.answer(know: true)
            case .verify: test.verification(correct: true)
            case .finished: break
            }
        }
        #expect(test.testedBands == Band.allCases)
        #expect(test.knownWordIDs.count == 2809)
        #expect(test.answeredCount == Band.allCases.count * PlacementTest.wordsPerBand)
    }

    @Test func theTestStopsAfterAMostlyUnknownBand() {
        var test = PlacementTest(library: library, seed: 3)
        var asked: [Band] = []
        while test.step != .finished {
            switch test.step {
            case .ask(let question):
                asked.append(question.band)
                test.answer(know: question.band <= .to300)
            case .verify: test.verification(correct: true)
            case .finished: break
            }
        }
        #expect(test.testedBands == [.top100, .to300, .to500])
        #expect(test.knownWordIDs.count == 300)
        #expect(test.summary.scores["3"] == 0)
    }

    @Test func refutedWordsAreNotKnown() {
        var test = PlacementTest(library: library, seed: 1)
        var refuted: [String] = []
        while test.step != .finished {
            switch test.step {
            case .ask(let question):
                test.answer(know: question.band == .top100)
            case .verify(let question):
                refuted.append(question.wordID)
                test.verification(correct: false)
            case .finished: break
            }
        }
        // 3 of 8 "Know" answers in Top 100 are checked and refuted: 5/8 < 85%, so only the rest count.
        #expect(test.share(of: .top100) == 5.0 / 8.0)
        #expect(test.knownWordIDs.count == 5)
        #expect(refuted.allSatisfy { !test.knownWordIDs.contains($0) })
    }
}

struct ExerciseDataTests {
    @Test func clozeBlanksAWholeWordForm() throws {
        let word = testWord("cat", rank: 5, example: "My cats like milk.")
        let cloze = try #require(Cloze.make(for: word))
        #expect(cloze.sentence == "My _____ like milk.")
        #expect(cloze.answer == "cats")
        #expect(Cloze.make(for: testWord("dog", rank: 6, example: "No match here.")) == nil)
    }

    @Test func clozeSkipsPiecesOfContractions() {
        let word = testWord("t", rank: 5, example: "I don't know.")
        #expect(Cloze.make(for: word) == nil)
    }

    @Test func meaningChoicesHaveFourDistinctOptions() throws {
        let library = testLibrary(count: 50)
        let word = try #require(library.word("w.word20"))
        let choice = Choices.meanings(for: word, in: library, seed: 42)
        #expect(choice.options.count == 4)
        #expect(Set(choice.options).count == 4)
        #expect(choice.options[choice.correct] == russianName(20))
        #expect(Choices.meanings(for: word, in: library, seed: 42).options == choice.options)
    }

    @Test func homophones() {
        #expect(Homophones.areHomophones("no", "know"))
        #expect(Homophones.areHomophones("Write", "right"))
        #expect(!Homophones.areHomophones("know", "know"))
        #expect(!Homophones.areHomophones("cat", "dog"))
    }
}
