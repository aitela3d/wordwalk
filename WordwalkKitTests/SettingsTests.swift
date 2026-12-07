import Foundation
import Testing

@testable import WordwalkKit

struct SettingsTests {
    @Test func defaultsMatchTheSpec() {
        let settings = AppSettings()
        #expect(settings.newItemsPerDay == 10)
        #expect(settings.dailyGoalXP == 50)
        #expect(settings.desiredRetention == 0.90)
        #expect(settings.language == .ru)
    }

    @Test func invalidValuesAreIgnored() {
        var settings = AppSettings()
        #expect(!apply(&settings, key: "newItemsPerDay", value: .int(7)))
        #expect(!apply(&settings, key: "dailyGoalXP", value: .string("lots")))
        #expect(!apply(&settings, key: "desiredRetention", value: .double(0.99)))
        #expect(!apply(&settings, key: "somethingFromTheFuture", value: .bool(true)))
        #expect(settings == AppSettings())
    }

    @Test func validValuesApply() {
        var settings = AppSettings()
        #expect(apply(&settings, key: "newItemsPerDay", value: .int(20)))
        #expect(apply(&settings, key: "desiredRetention", value: .double(0.85)))
        #expect(apply(&settings, key: "language", value: .string("en")))
        #expect(apply(&settings, key: "voiceIdentifier", value: .string("com.apple.voice.premium.en-US.Zoe")))
        #expect(apply(&settings, key: "voiceIdentifier", value: .null))
        #expect(settings.newItemsPerDay == 20)
        #expect(settings.language == .en)
        #expect(settings.voiceIdentifier == nil)
    }

    @Test func everyKeyRoundTripsThroughItsValue() {
        var changed = AppSettings()
        changed.language = .en
        changed.newItemsPerDay = 30
        changed.dailyGoalXP = 100
        changed.desiredRetention = 0.93
        changed.soundsEnabled = false
        changed.soundVolume = 0.2
        changed.voiceIdentifier = "voice"
        changed.speechRate = .slow
        changed.accent = .mint
        changed.appearance = .light
        var rebuilt = AppSettings()
        for key in AppSettings.Key.allCases {
            rebuilt.apply(key: key.rawValue, value: changed.value(for: key))
        }
        #expect(rebuilt == changed)
    }

    @Test func replayUsesTheLastChangeRegardlessOfInsertOrder() async throws {
        let events = [
            try settingEvent(.dailyGoalXP, .int(30), ts: 1_000),
            try settingEvent(.dailyGoalXP, .int(100), ts: 3_000),
            try settingEvent(.dailyGoalXP, .int(50), ts: 2_000),
        ]
        let forward = try AppDatabase.inMemory()
        try await forward.append(events)
        let backward = try AppDatabase.inMemory()
        try await backward.append(events.reversed())
        #expect(try await forward.loadSettings().dailyGoalXP == 100)
        #expect(try await backward.loadSettings() == forward.loadSettings())
    }
}

/// `#expect` cannot call mutating methods directly.
private func apply(_ settings: inout AppSettings, key: String, value: JSONValue) -> Bool {
    settings.apply(key: key, value: value)
}
