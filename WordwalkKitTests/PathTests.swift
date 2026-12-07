import Foundation
import Testing

@testable import WordwalkKit

private func event(_ type: String, _ payload: some Encodable, day: Int, minute: Int = 0) throws -> Event {
    let data = try JSONCoding.encoder.encode(payload)
    return Event(
        uuid: UUID().uuidString, ts: noon(ofDay: day) + Int64(minute) * 60_000, tz: 0, type: type,
        payload: String(decoding: data, as: UTF8.self), device: "test")
}

/// The bundled content, loaded once for all Path tests.
private let bundled: ContentLibrary? = {
    let content = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("content")
    return try? ContentLibrary.load(from: content)
}()

struct PathTests {
    @Test func planCoversTheQueueOncePerLevel() throws {
        let library = try #require(bundled)
        let plan = PathPlan.make(library: library)
        #expect(plan.units.count == library.grammar.count)
        let all = plan.units.flatMap(\.itemIDs)
        #expect(all.count == library.words.count)
        #expect(Set(all).count == all.count)
        for unit in plan.units {
            #expect(!unit.itemIDs.isEmpty)
            #expect(library.grammarTopic(unit.topicID)?.level == unit.level)
            #expect(unit.itemIDs.allSatisfy { library.word($0)?.level == unit.level })
            #expect(plan.unit(unit.id) == unit)
        }
        #expect(plan.units.first?.id == "u.a1.to-be")
        #expect(plan.units.map(\.number) == Array(1...plan.units.count))
    }

    @Test func aNewLearnerStartsAtTheFirstUnit() throws {
        let library = try #require(bundled)
        let plan = PathPlan.make(library: library)
        let progress = PathProgress(plan: plan, library: library, state: LearnerState())
        #expect(progress.currentIndex == 0)
        #expect(progress.progress(plan.units[0]).status == .available)
        #expect(progress.progress(plan.units[1]).status == .locked)
        #expect(progress.nextStep == .learnWords(plan.units[0]))
        #expect(progress.checkpointAvailable(.a1))
        #expect(!progress.checkpointAvailable(.a2))
    }

    @Test func finishingAUnitMovesOnAndGivesXPOnce() throws {
        let library = try #require(bundled)
        let plan = PathPlan.make(library: library)
        let unit = plan.units[0]
        let topic = try #require(library.grammarTopic(unit.topicID))
        var events = try unit.itemIDs.map { try reviewEvent($0, .good, day: 1) }
        for index in topic.exercises.indices {
            events.append(try grammarEvent(topic.id, exercise: index, correct: true, day: 1, minute: index))
        }
        var state = LearnerState(replaying: events)
        var progress = PathProgress(plan: plan, library: library, state: state)
        #expect(progress.progress(unit).canTakeReview)
        if let story = library.story(forUnit: unit.id) {
            // The story is suggested before the review, but does not lock it.
            #expect(progress.nextStep == .readStory(unit))
            state.apply(try event(EventType.storyRead, StoryRead(story: story.id, correct: 3, total: 3), day: 1))
            progress = PathProgress(plan: plan, library: library, state: state)
        }
        #expect(progress.nextStep == .review(unit))

        let before = state.xp(on: 2)
        state.apply(
            try event(EventType.unitTested, UnitTested(unit: unit.id, score: 1, passed: true, perfect: true), day: 2))
        #expect(state.xp(on: 2) - before == PathRecord.xpUnitCompleted + PathRecord.xpPerfectUnit)
        state.apply(
            try event(
                EventType.unitTested, UnitTested(unit: unit.id, score: 1, passed: true, perfect: true), day: 2,
                minute: 1))
        #expect(state.xp(on: 2) - before == PathRecord.xpUnitCompleted + PathRecord.xpPerfectUnit)

        progress = PathProgress(plan: plan, library: library, state: state)
        #expect(progress.progress(unit).status == .completed)
        #expect(progress.currentIndex == 1)
        #expect(progress.progress(plan.units[1]).status == .available)
    }

    @Test func knownWordsAndCheckpointsSkipAhead() throws {
        let library = try #require(bundled)
        let plan = PathPlan.make(library: library)
        // Placement knew the words of the first three units.
        let known = try plan.units.prefix(3).flatMap(\.itemIDs).map { try knownEvent($0, day: 1) }
        var state = LearnerState(replaying: known)
        var progress = PathProgress(plan: plan, library: library, state: state)
        #expect(progress.currentIndex == 3)
        #expect(progress.progress(plan.units[0]).status == .available)
        #expect(progress.progress(plan.units[4]).status == .locked)

        state.apply(
            try event(EventType.checkpointTested, CheckpointTested(level: .a1, score: 0.9, passed: true), day: 2))
        progress = PathProgress(plan: plan, library: library, state: state)
        #expect(progress.currentUnit?.level == .a2)
        #expect(progress.currentUnit == plan.units(at: .a2).first)
        #expect(state.xp(on: 2) == PathRecord.xpCheckpointPassed)
        #expect(progress.chestState(PathPlan.checkpointChest(.a1)) == .ready)
        #expect(progress.readyChests == [PathPlan.checkpointChest(.a1)])
    }

    @Test func chestsGiveXPAndUnlockAccents() throws {
        var state = LearnerState()
        #expect(state.path.unlockedAccents == [.sky, .biscuit])
        state.apply(try event(EventType.chestOpened, ChestOpened(chest: "chest.u.a1.this-that"), day: 1))
        state.apply(try event(EventType.chestOpened, ChestOpened(chest: "chest.u.a1.this-that"), day: 1, minute: 1))
        #expect(state.xp(on: 1) == PathRecord.xpChest)
        #expect(state.path.unlockedAccents == [.sky, .biscuit, .honey])
    }

    @Test func reviewsAndCheckpointsHaveTheRightMix() throws {
        let library = try #require(bundled)
        let plan = PathPlan.make(library: library)
        for unit in [plan.units[0], plan.units[20], plan.units[50]] {
            let quiz = QuizBuilder.unitReview(unit, library: library, seed: 42)
            #expect(quiz == QuizBuilder.unitReview(unit, library: library, seed: 42))
            #expect(quiz.filter(\.isScored).count == QuizBuilder.unitMix.total, "\(unit.id)")
            #expect(quiz.first.map { !$0.isScored } == true)
            for case .tiles(let tiles) in quiz {
                let words = tiles.english.split(separator: " ").count
                #expect(tiles.tiles.count >= words)
                #expect(unit.level == .a1 ? tiles.tiles.count == words : tiles.tiles.count == words + 2)
            }
        }
        for level in plan.levels {
            let quiz = QuizBuilder.checkpoint(level, plan: plan, library: library, seed: 7)
            #expect(quiz.count == QuizBuilder.checkpointMix.total, "\(level)")
        }
    }
}
