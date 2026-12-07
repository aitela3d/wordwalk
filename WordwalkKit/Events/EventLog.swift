import Foundation
import GRDB

extension AppDatabase {
    /// Appends events. Existing events are never touched; an event whose uuid is already
    /// present is skipped. Returns how many events were actually added.
    @discardableResult
    public func append(_ events: [Event]) async throws -> Int {
        try await writer.write { db in
            try Self.insertIgnoringDuplicates(events, db: db)
        }
    }

    /// All events in replay order.
    public func allEvents() async throws -> [Event] {
        try await writer.read { db in
            try Event.order(Event.Columns.ts, Event.Columns.uuid).fetchAll(db)
        }
    }

    /// Events of one type in replay order.
    public func events(ofType type: String) async throws -> [Event] {
        try await writer.read { db in
            try Event.filter(Event.Columns.type == type).order(Event.Columns.ts, Event.Columns.uuid).fetchAll(db)
        }
    }

    public func eventCount() async throws -> Int {
        try await writer.read { db in try Event.fetchCount(db) }
    }

    static func insertIgnoringDuplicates(_ events: [Event], db: Database) throws -> Int {
        var added = 0
        for event in events {
            try event.insert(db, onConflict: .ignore)
            if db.changesCount > 0 {
                added += 1
            }
        }
        return added
    }
}
