import Foundation
import GRDB

public enum BackupKind: String, Sendable, CaseIterable {
    /// Made automatically once per study day on launch.
    case daily
    /// Made by the learner with "Back up now".
    case manual
    /// Made automatically right before a restore replaces the data.
    case beforeRestore = "before-restore"
    /// Made automatically right before an import merges new events.
    case beforeImport = "before-import"
    /// Made automatically right before sync with the phone is turned on.
    case beforeSync = "before-sync"
}

public struct BackupInfo: Sendable, Hashable, Identifiable {
    public var url: URL
    public var date: Date
    public var kind: BackupKind
    public var sizeBytes: Int64

    public var id: URL { url }
}

/// The result of one backup. A failure to copy into the second folder does not fail the backup.
public struct BackupResult: Sendable {
    public var backup: BackupInfo
    public var secondaryFolderError: String?
}

public enum BackupError: Error, Equatable, Sendable {
    /// The file is not a readable Wordwalk database.
    case notAWordwalkDatabase
    /// The file was made by a newer version of the app.
    case madeByNewerVersion
    /// SQLite reported damage in the file.
    case damaged(String)
}

/// Automatic and manual backups (SPEC §15). Every method blocks, so call them off the main thread.
public struct BackupService: Sendable {
    public let database: AppDatabase
    public let directory: URL
    public var keepDaily = 30
    public var keepOther = 10
    /// Used for file names and study days. Tests pin it; the app uses the current time zone.
    public var timeZone: TimeZone = .current

    public init(database: AppDatabase, directory: URL) {
        self.database = database
        self.directory = directory
    }

    // MARK: Listing

    /// Backups in the main folder, newest first.
    public func list() throws -> [BackupInfo] {
        try Self.list(in: directory, timeZone: timeZone)
    }

    static func list(in folder: URL, timeZone: TimeZone = .current) throws -> [BackupInfo] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let urls = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])
        return
            urls
            .compactMap { url -> BackupInfo? in
                guard let parsed = BackupFileName.parse(url.lastPathComponent, timeZone: timeZone) else { return nil }
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0
                return BackupInfo(url: url, date: parsed.date, kind: parsed.kind, sizeBytes: Int64(size))
            }
            .sorted { $0.date == $1.date ? $0.url.lastPathComponent > $1.url.lastPathComponent : $0.date > $1.date }
    }

    // MARK: Making backups

    /// Makes the daily backup unless one already exists for the current study day, or there is no data yet.
    public func dailyBackupIfNeeded(now: Date = Date(), secondaryFolder: URL? = nil) throws -> BackupResult? {
        let hasData = try database.writer.read { db in try Event.fetchCount(db) > 0 }
        guard hasData else { return nil }
        let today = StudyDay.number(for: now, timeZone: timeZone)
        let latestDaily = try list().first { $0.kind == .daily }
        if let latestDaily, StudyDay.number(for: latestDaily.date, timeZone: timeZone) == today {
            return nil
        }
        return try makeBackup(kind: .daily, now: now, secondaryFolder: secondaryFolder)
    }

    /// Writes a consistent copy of the database, verifies it and prunes old copies of the same group.
    @discardableResult
    public func makeBackup(kind: BackupKind, now: Date = Date(), secondaryFolder: URL? = nil) throws -> BackupResult {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let name = BackupFileName.make(date: now, timeZone: timeZone, kind: kind)
        var destination = directory.appendingPathComponent(name)
        var suffix = 2
        while fileManager.fileExists(atPath: destination.path) {
            destination = directory.appendingPathComponent(
                BackupFileName.make(date: now, timeZone: timeZone, kind: kind, suffix: suffix))
            suffix += 1
        }

        // Write to a temporary file first, so a crash never leaves a half-written backup behind.
        let temporary = directory.appendingPathComponent(".partial-\(UUID().uuidString).sqlite")
        defer { Self.removeDatabaseFiles(at: temporary) }
        try Self.copyDatabase(from: database.writer, to: temporary)
        try fileManager.moveItem(at: temporary, to: destination)

        let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0
        let info = BackupInfo(url: destination, date: now, kind: kind, sizeBytes: Int64(size))
        try prune(in: directory)

        var secondaryError: String?
        if let secondaryFolder {
            do {
                try fileManager.createDirectory(at: secondaryFolder, withIntermediateDirectories: true)
                let copy = secondaryFolder.appendingPathComponent(destination.lastPathComponent)
                if !fileManager.fileExists(atPath: copy.path) {
                    try fileManager.copyItem(at: destination, to: copy)
                }
                try prune(in: secondaryFolder)
            } catch {
                secondaryError = error.localizedDescription
            }
        }
        return BackupResult(backup: info, secondaryFolderError: secondaryError)
    }

    /// Keeps the newest `keepDaily` daily backups and the newest `keepOther` of all other kinds.
    /// Only files that match the backup naming pattern are ever removed.
    func prune(in folder: URL) throws {
        let all = try Self.list(in: folder, timeZone: timeZone)
        let daily = all.filter { $0.kind == .daily }
        let other = all.filter { $0.kind != .daily }
        for backup in daily.dropFirst(keepDaily) + other.dropFirst(keepOther) {
            try FileManager.default.removeItem(at: backup.url)
        }
    }

    // MARK: Restoring

    /// Replaces the current data with a backup.
    ///
    /// The backup is first copied, checked and migrated to the current schema in a temporary file.
    /// Only then is the current data saved as a `before-restore` backup and replaced.
    @discardableResult
    public func restore(from source: URL, now: Date = Date()) throws -> BackupResult {
        let staging = FileManager.default.temporaryDirectory
            .appendingPathComponent("wordwalk-restore-\(UUID().uuidString).sqlite")
        defer { Self.removeDatabaseFiles(at: staging) }
        try FileManager.default.copyItem(at: source, to: staging)

        let candidate = try Self.openAndVerify(staging)
        let safety = try makeBackup(kind: .beforeRestore, now: now)
        try candidate.backup(to: database.writer)
        try AppDatabase.migrator.migrate(database.writer)
        return safety
    }

    /// Opens a candidate database file, checks it and migrates it to the current schema.
    static func openAndVerify(_ url: URL) throws -> DatabaseQueue {
        let queue: DatabaseQueue
        do {
            queue = try DatabaseQueue(path: url.path, configuration: AppDatabase.makeConfiguration())
        } catch {
            throw BackupError.notAWordwalkDatabase
        }
        let superseded: Bool
        do {
            superseded = try queue.read { db -> Bool in
                let check = try String.fetchOne(db, sql: "PRAGMA quick_check") ?? ""
                guard check == "ok" else { throw BackupError.damaged(check) }
                guard try db.tableExists("events") else { throw BackupError.notAWordwalkDatabase }
                return try AppDatabase.migrator.hasBeenSuperseded(db)
            }
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.notAWordwalkDatabase
        }
        guard !superseded else { throw BackupError.madeByNewerVersion }
        try AppDatabase.migrator.migrate(queue)
        return queue
    }

    /// Recovery when the main database cannot be opened at all.
    ///
    /// The broken file is moved aside (never deleted) and a verified copy of the backup takes its place.
    /// Returns where the broken file was moved.
    @discardableResult
    public static func replaceBrokenDatabase(
        at databaseURL: URL, with source: URL, now: Date = Date(), timeZone: TimeZone = .current
    ) throws -> URL {
        let fileManager = FileManager.default
        let staging = fileManager.temporaryDirectory
            .appendingPathComponent("wordwalk-recover-\(UUID().uuidString).sqlite")
        defer { removeDatabaseFiles(at: staging) }
        try fileManager.copyItem(at: source, to: staging)
        let candidate = try openAndVerify(staging)
        try candidate.writeWithoutTransaction { db in try db.execute(sql: "PRAGMA journal_mode = DELETE") }
        try candidate.close()

        let stamp = BackupFileName.stamp(date: now, timeZone: timeZone)
        let brokenURL = databaseURL.deletingLastPathComponent()
            .appendingPathComponent("wordwalk-broken-\(stamp)-\(UUID().uuidString.prefix(8)).sqlite")
        for suffix in ["", "-wal", "-shm"] where fileManager.fileExists(atPath: databaseURL.path + suffix) {
            try fileManager.moveItem(atPath: databaseURL.path + suffix, toPath: brokenURL.path + suffix)
        }
        try fileManager.copyItem(at: staging, to: databaseURL)
        return brokenURL
    }

    /// Backups in any folder, newest first.
    public static func listBackups(in folder: URL, timeZone: TimeZone = .current) throws -> [BackupInfo] {
        try list(in: folder, timeZone: timeZone)
    }

    // MARK: Helpers

    /// Copies a live database into a single self-contained file (no WAL) and verifies the copy.
    static func copyDatabase(from source: any DatabaseReader, to url: URL) throws {
        let destination = try DatabaseQueue(path: url.path)
        try source.backup(to: destination)
        try destination.writeWithoutTransaction { db in
            try db.execute(sql: "PRAGMA journal_mode = DELETE")
        }
        let check = try destination.read { db in try String.fetchOne(db, sql: "PRAGMA quick_check") ?? "" }
        try destination.close()
        guard check == "ok" else { throw BackupError.damaged(check) }
    }

    static func removeDatabaseFiles(at url: URL) {
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
    }
}

/// Backup file names look like `wordwalk-2026-12-06-193005-daily.sqlite` (local time).
enum BackupFileName {
    static let prefix = "wordwalk-"
    static let fileExtension = ".sqlite"

    static func stamp(date: Date, timeZone: TimeZone) -> String {
        formatter(timeZone: timeZone).string(from: date)
    }

    static func make(date: Date, timeZone: TimeZone, kind: BackupKind, suffix: Int? = nil) -> String {
        let stamp = stamp(date: date, timeZone: timeZone)
        let extra = suffix.map { "-\($0)" } ?? ""
        return "\(prefix)\(stamp)-\(kind.rawValue)\(extra)\(fileExtension)"
    }

    static func parse(_ name: String, timeZone: TimeZone = .current) -> (date: Date, kind: BackupKind)? {
        guard name.hasPrefix(prefix), name.hasSuffix(fileExtension) else { return nil }
        let body = name.dropFirst(prefix.count).dropLast(fileExtension.count)
        // yyyy-MM-dd-HHmmss is 17 characters, followed by "-<kind>" and an optional "-<n>".
        guard body.count > 18 else { return nil }
        let stamp = String(body.prefix(17))
        var rest = String(body.dropFirst(18))
        if let dash = rest.lastIndex(of: "-"), Int(rest[rest.index(after: dash)...]) != nil {
            rest = String(rest[..<dash])
        }
        guard let kind = BackupKind(rawValue: rest),
            let date = formatter(timeZone: timeZone).date(from: stamp)
        else { return nil }
        return (date, kind)
    }

    private static func formatter(timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter
    }
}
