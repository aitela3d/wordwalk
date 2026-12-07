import Foundation
import GRDB
import Testing

@testable import WordwalkKit

struct EventLogTests {
    @Test func appendsAndReadsInReplayOrder() async throws {
        let db = try AppDatabase.inMemory()
        let late = try settingEvent(.dailyGoalXP, .int(100), ts: 2_000)
        let early = try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)
        #expect(try await db.append([late, early]) == 2)
        let all = try await db.allEvents()
        #expect(all.map(\.ts) == [1_000, 2_000])
    }

    @Test func duplicateUUIDsAreIgnored() async throws {
        let db = try AppDatabase.inMemory()
        let event = try settingEvent(.newItemsPerDay, .int(20), ts: 1_000)
        #expect(try await db.append([event]) == 1)
        #expect(try await db.append([event, event]) == 0)
        #expect(try await db.eventCount() == 1)
    }

    @Test func eventsCannotBeUpdatedOrDeleted() async throws {
        let db = try AppDatabase.inMemory()
        try await db.append([try settingEvent(.newItemsPerDay, .int(20), ts: 1_000)])
        await #expect(throws: DatabaseError.self) {
            try await db.writer.write { db in try db.execute(sql: "UPDATE events SET ts = 5") }
        }
        await #expect(throws: DatabaseError.self) {
            try await db.writer.write { db in try db.execute(sql: "DELETE FROM events") }
        }
        #expect(try await db.eventCount() == 1)
    }

    @Test func factoryMakesStrictlyIncreasingTimestamps() throws {
        var factory = EventFactory(device: "test")
        let change = SettingChange(key: .language, value: .string("en"))
        let first = try factory.make(
            type: EventType.settingChanged, payload: change, at: referenceDate, timeZone: moscow)
        let second = try factory.make(
            type: EventType.settingChanged, payload: change, at: referenceDate, timeZone: moscow)
        #expect(second.ts == first.ts + 1)
        #expect(first.tz == 3 * 3600)
        #expect(first.uuid != second.uuid)
        #expect(try first.decodePayload(SettingChange.self) == change)
    }

    @Test func deviceIDIsStable() async throws {
        let db = try AppDatabase.inMemory()
        let first = try await db.deviceID()
        #expect(try await db.deviceID() == first)
    }

    @Test func jsonValueRoundTrip() throws {
        let value: JSONValue = .object([
            "a": .array([.int(1), .double(0.5), .bool(true), .null]), "b": .string("привет"),
        ])
        #expect(try JSONValue.parse(value.jsonText()) == value)
        #expect(try value.jsonText() == #"{"a":[1,0.5,true,null],"b":"привет"}"#)
    }
}
