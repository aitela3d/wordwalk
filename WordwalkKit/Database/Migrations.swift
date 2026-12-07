import Foundation
import GRDB

extension AppDatabase {
    /// The versioned schema. Rules:
    /// - migrations are only ever appended, never edited after a release;
    /// - a migration never drops or rewrites user data (the `events` table above all);
    /// - `eraseDatabaseOnSchemaChange` is never used.
    public static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1-event-log") { db in
            try db.create(table: "events") { table in
                table.autoIncrementedPrimaryKey("seq")
                table.column("uuid", .text).notNull().unique()
                table.column("ts", .integer).notNull()
                table.column("tz", .integer).notNull()
                table.column("type", .text).notNull()
                table.column("payload", .text).notNull()
                table.column("device", .text).notNull()
            }
            try db.execute(
                sql: """
                    CREATE INDEX events_by_type_and_time ON events(type, ts);
                    CREATE TRIGGER events_are_append_only_update BEFORE UPDATE ON events
                    BEGIN SELECT RAISE(ABORT, 'events are append-only'); END;
                    CREATE TRIGGER events_are_append_only_delete BEFORE DELETE ON events
                    BEGIN SELECT RAISE(ABORT, 'events are append-only'); END;
                    """)
            try db.create(table: "meta") { table in
                table.primaryKey("key", .text)
                table.column("value", .text).notNull()
            }
        }

        return migrator
    }

    /// Identifiers of every migration this version of the app knows.
    public static var knownMigrations: Set<String> { Set(migrator.migrations) }
}
