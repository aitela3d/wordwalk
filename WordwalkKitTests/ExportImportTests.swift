import Foundation
import Testing

@testable import WordwalkKit

struct ExportImportTests {
    func database(with events: [Event]) async throws -> AppDatabase {
        let db = try AppDatabase.inMemory()
        try await db.append(events)
        return db
    }

    @Test func exportThenImportReproducesTheEvents() async throws {
        let events = [
            try settingEvent(.dailyGoalXP, .int(100), ts: 1_000),
            try settingEvent(.language, .string("en"), ts: 2_000),
            try settingEvent(.desiredRetention, .double(0.87), ts: 3_000),
        ]
        let source = try await database(with: events)
        let data = try await source.exportData(appVersion: "test", now: referenceDate)

        let target = try AppDatabase.inMemory()
        #expect(try await target.importData(data) == ImportResult(added: 3, alreadyPresent: 0))
        #expect(try await target.allEvents() == events)
        #expect(try await target.loadSettings() == source.loadSettings())
    }

    @Test func importIsIdempotent() async throws {
        let source = try await database(with: [try settingEvent(.dailyGoalXP, .int(100), ts: 1_000)])
        let data = try await source.exportData(appVersion: "test")
        let target = try AppDatabase.inMemory()
        _ = try await target.importData(data)
        #expect(try await target.importData(data) == ImportResult(added: 0, alreadyPresent: 1))
        #expect(try await target.eventCount() == 1)
    }

    @Test func mergeDoesNotDependOnOrder() async throws {
        // Two Macs with overlapping histories.
        let shared = try settingEvent(.newItemsPerDay, .int(15), ts: 1_000)
        let onMacA = [shared, try settingEvent(.dailyGoalXP, .int(100), ts: 3_000)]
        let onMacB = [
            shared, try settingEvent(.dailyGoalXP, .int(30), ts: 2_000),
            try settingEvent(.language, .string("en"), ts: 4_000),
        ]
        let exportA = try await database(with: onMacA).exportData(appVersion: "test")
        let exportB = try await database(with: onMacB).exportData(appVersion: "test")

        let aThenB = try AppDatabase.inMemory()
        _ = try await aThenB.importData(exportA)
        _ = try await aThenB.importData(exportB)
        let bThenA = try AppDatabase.inMemory()
        _ = try await bThenA.importData(exportB)
        _ = try await bThenA.importData(exportA)

        #expect(try await aThenB.allEvents() == bThenA.allEvents())
        #expect(try await aThenB.eventCount() == 4)
        let settings = try await aThenB.loadSettings()
        #expect(settings == (try await bThenA.loadSettings()))
        #expect(settings.dailyGoalXP == 100)
        #expect(settings.language == .en)
        #expect(settings.newItemsPerDay == 15)
    }

    @Test func unknownEventTypesSurviveTheRoundTrip() async throws {
        let future = Event(
            uuid: UUID().uuidString, ts: 5_000, tz: 3600, type: "something.new",
            payload: #"{"nested":{"list":[1,2.5,"x"]}}"#, device: "future-mac")
        let source = try await database(with: [future])
        let target = try AppDatabase.inMemory()
        _ = try await target.importData(try await source.exportData(appVersion: "test"))
        #expect(try await target.allEvents() == [future])
    }

    @Test func rejectsFilesThatAreNotExports() async throws {
        let target = try AppDatabase.inMemory()
        await #expect(throws: ImportError.notAnExportFile) { try await target.importData(Data("hello".utf8)) }
        await #expect(throws: ImportError.notAnExportFile) {
            try await target.importData(Data(#"{"format":"something-else","version":1}"#.utf8))
        }
    }

    @Test func rejectsFilesFromNewerVersions() async throws {
        let target = try AppDatabase.inMemory()
        let data = Data(#"{"format":"wordwalk-export","version":99}"#.utf8)
        await #expect(throws: ImportError.madeByNewerVersion) { try await target.importData(data) }
    }

    @Test func oneBrokenEventRejectsTheWholeFile() async throws {
        let good = try settingEvent(.dailyGoalXP, .int(100), ts: 1_000)
        let source = try await database(with: [good])
        var file = try JSONDecoder().decode(ExportFile.self, from: try await source.exportData(appVersion: "test"))
        file.events.append(ExportedEvent(uuid: "not-a-uuid", ts: 1, tz: 0, type: "x", device: "d", payload: .null))
        let data = try JSONEncoder().encode(file)

        let target = try AppDatabase.inMemory()
        await #expect(throws: ImportError.self) { try await target.importData(data) }
        #expect(try await target.eventCount() == 0)
    }

    @Test func lowercaseUUIDsAreCanonicalized() async throws {
        let event = try settingEvent(.dailyGoalXP, .int(100), ts: 1_000)
        let source = try await database(with: [event])
        var file = try JSONDecoder().decode(ExportFile.self, from: try await source.exportData(appVersion: "test"))
        file.events[0].uuid = file.events[0].uuid.lowercased()
        let target = try await database(with: [event])
        #expect(
            try await target.importData(try JSONEncoder().encode(file)) == ImportResult(added: 0, alreadyPresent: 1))
    }
}
