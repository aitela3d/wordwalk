import Foundation
import GRDB
import Testing

@testable import WordwalkKit

struct MigrationTests {
    @Test func freshDatabaseHasEveryMigration() async throws {
        let db = try AppDatabase.inMemory()
        let applied = try await db.writer.read { db in try AppDatabase.migrator.appliedIdentifiers(db) }
        #expect(applied == AppDatabase.knownMigrations)
        #expect(try await db.writer.read { db in try db.tableExists("events") && db.tableExists("meta") })
    }

    @Test func everyMigrationKeepsExistingEvents() async throws {
        // Apply migrations one at a time, adding an event after each step,
        // and check that no step loses what was written before it.
        let queue = try DatabaseQueue()
        var expected: [String] = []
        for identifier in AppDatabase.migrator.migrations {
            try AppDatabase.migrator.migrate(queue, upTo: identifier)
            let event = try settingEvent(.dailyGoalXP, .int(30), ts: Int64(expected.count + 1))
            try await queue.write { db in try event.insert(db) }
            expected.append(event.uuid)
            let stored = try await queue.read { db in
                try String.fetchAll(db, sql: "SELECT uuid FROM events ORDER BY ts")
            }
            #expect(stored == expected)
        }
        let db = try AppDatabase(writer: queue)
        #expect(try await db.allEvents().map(\.uuid) == expected)
    }

    @Test func onDiskDatabaseSurvivesReopening() async throws {
        let folder = try TemporaryFolder()
        let url = folder.file("wordwalk.sqlite")
        let event = try settingEvent(.newItemsPerDay, .int(15), ts: 1_000)
        do {
            let db = try AppDatabase.open(at: url)
            try await db.append([event])
        }
        let reopened = try AppDatabase.open(at: url)
        #expect(try await reopened.allEvents() == [event])
        let mode = try await reopened.writer.read { db in try String.fetchOne(db, sql: "PRAGMA journal_mode") }
        #expect(mode == "wal")
    }

    @Test func migrationIdentifiersAreUnique() {
        let identifiers = AppDatabase.migrator.migrations
        #expect(Set(identifiers).count == identifiers.count)
    }
}
