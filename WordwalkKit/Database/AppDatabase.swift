import Foundation
import GRDB

/// The app's SQLite database.
///
/// The append-only `events` table is the source of truth (SPEC §15). Everything else is derived
/// from it and can be rebuilt. All access goes through GRDB queues, never on the main thread.
public final class AppDatabase: Sendable {
    public let writer: any DatabaseWriter

    /// Wraps an open connection and migrates it to the current schema.
    public init(writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// Opens (or creates) the database file in WAL mode.
    public static func open(at url: URL) throws -> AppDatabase {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let pool = try DatabasePool(path: url.path, configuration: makeConfiguration())
        return try AppDatabase(writer: pool)
    }

    /// An empty in-memory database, for tests.
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(writer: DatabaseQueue(configuration: makeConfiguration()))
    }

    static func makeConfiguration() -> Configuration {
        var config = Configuration()
        config.label = "Wordwalk"
        config.foreignKeysEnabled = true
        config.busyMode = .timeout(5)
        return config
    }
}

// MARK: - Meta

extension AppDatabase {
    /// A random identifier of this installation, stored in the database and written into every event.
    public func deviceID() async throws -> String {
        try await writer.write { db in
            if let existing = try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = 'deviceID'") {
                return existing
            }
            let created = UUID().uuidString
            try db.execute(sql: "INSERT INTO meta (key, value) VALUES ('deviceID', ?)", arguments: [created])
            return created
        }
    }
}
