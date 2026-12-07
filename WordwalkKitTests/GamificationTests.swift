import Foundation
import Testing

@testable import WordwalkKit

private func gameEvent(_ type: String, _ payload: some Encodable, day: Int, minute: Int = 0) throws -> Event {
    let data = try JSONCoding.encoder.encode(payload)
    return Event(
        uuid: UUID().uuidString, ts: noon(ofDay: day) + Int64(minute) * 60_000, tz: 0, type: type,
        payload: String(decoding: data, as: UTF8.self), device: "test")
}

struct GamificationTests {
    @Test func playerLevelFollowsTheCurve() {
        #expect(PlayerLevel(totalXP: 0) == PlayerLevel(totalXP: -5))
        #expect(PlayerLevel(totalXP: 0).level == 1)
        #expect(PlayerLevel(totalXP: 24).level == 1)
        #expect(PlayerLevel(totalXP: 25).level == 2)
        #expect(PlayerLevel(totalXP: 399).level == 4)
        #expect(PlayerLevel(totalXP: 400).level == 5)
        #expect(PlayerLevel(totalXP: 21_025).level == 30)
        let level = PlayerLevel(totalXP: 150)
        #expect(level.level == 3)
        #expect(level.xpIntoLevel == 50)
        #expect(level.xpForLevel == 125)
        // Levels only go up with XP.
        var previous = 1
        for xp in stride(from: 0, through: 50_000, by: 37) {
            let next = PlayerLevel(totalXP: xp).level
            #expect(next >= previous)
            previous = next
        }
    }

    @Test func thereAreAboutTwentyFiveUniqueAchievements() {
        #expect((23...27).contains(Achievement.all.count))
        #expect(Set(Achievement.all.map(\.id)).count == Achievement.all.count)
    }

    @Test func wordMilestonesNeedEveryWordUpToTheRank() throws {
        let library = testLibrary(count: 120)
        var state = LearnerState()
        for rank in 1...99 {
            state.apply(
                try gameEvent(EventType.itemKnown, ItemKnown(item: "w.word\(rank)", source: .placement), day: 1))
        }
        let top100 = try #require(Achievement.byID["words.top100"])
        #expect(
            AchievementMeter(state: state, library: library).progress(top100)
                == AchievementProgress(current: 99, target: 100))
        #expect(AchievementMeter(state: state, library: library).newlyMet().isEmpty)
        state.apply(try gameEvent(EventType.itemKnown, ItemKnown(item: "w.word100", source: .placement), day: 1))
        let meter = AchievementMeter(state: state, library: library)
        #expect(meter.newlyMet().map(\.id) == ["words.top100"])
        // Full NGSL is every word in the library.
        let full = try #require(Achievement.byID["words.ngsl"])
        #expect(meter.progress(full) == AchievementProgress(current: 100, target: 120))
    }

    @Test func unlockedAchievementsStayAndKeepTheFirstDay() throws {
        let library = testLibrary(count: 10)
        var state = LearnerState()
        for day in 1...7 {
            state.apply(try reviewEvent("w.word\(day)", .good, day: day))
        }
        #expect(AchievementMeter(state: state, library: library).newlyMet().map(\.id) == ["days.7"])
        let unlock = AchievementUnlocked(achievement: "days.7")
        let later = try gameEvent(EventType.achievementUnlocked, unlock, day: 9)
        let first = try gameEvent(EventType.achievementUnlocked, unlock, day: 7, minute: 5)
        // Replayed in log order, whichever device recorded it first wins; duplicates are harmless.
        let replayed = LearnerState(replaying: [first, later])
        #expect(replayed.achievements == ["days.7": 7])
        state.apply(first)
        state.apply(later)
        #expect(state.achievements["days.7"] == 7)
        #expect(AchievementMeter(state: state, library: library).newlyMet().isEmpty)
    }

    @Test func pathReadingAndReviewAchievements() throws {
        let library = testLibrary(count: 10)
        var state = LearnerState()
        state.apply(
            try gameEvent(
                EventType.unitTested,
                UnitTested(unit: "u.x", score: 1, passed: true, perfect: true), day: 1))
        state.apply(try gameEvent(EventType.storyRead, StoryRead(story: "s.a1.x", correct: 3, total: 3), day: 1))
        let met = Set(AchievementMeter(state: state, library: library).newlyMet().map(\.id))
        #expect(met == ["unit.first", "unit.perfect", "stories.1"])
        let reviews = try #require(Achievement.byID["reviews.100"])
        for minute in 0..<100 {
            state.apply(try reviewEvent("w.word1", .good, day: 2, minute: minute))
        }
        #expect(AchievementMeter(state: state, library: library).progress(reviews).isMet)
    }
}
