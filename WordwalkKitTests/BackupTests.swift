import Foundation
import GRDB
import Testing

@testable import WordwalkKit

struct BackupTests {
    let folder: TemporaryFolder
    let database: AppDatabase
    let service: BackupService

    init() throws {
        folder = try TemporaryFolder()
        database = try AppDatabase.open(at: folder.file("wordwalk.sqlite"))
        var service = BackupService(database: database, directory: folder.file("Backups"))
        service.timeZone = utc
        self.service = service
    }

    @Test func noDailyBackupWithoutData() throws {
        #expect(try service.dailyBackupIfNeeded(now: referenceDate) == nil)
        #expect(try service.list().isEmpty)
    }

    @Test func dailyBackupHappensOncePerStudyDay() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        #expect(try service.dailyBackupIfNeeded(now: referenceDate) != nil)
        // Later the same study day: no new backup.
        #expect(try service.dailyBackupIfNeeded(now: referenceDate.addingTimeInterval(10 * 3600)) == nil)
        // Next study day (after 04:00): a new backup.
        #expect(try service.dailyBackupIfNeeded(now: referenceDate.addingTimeInterval(17 * 3600)) != nil)
        #expect(try service.list().count == 2)
    }

    @Test func backupIsAVerifiedSelfContainedCopy() async throws {
        let event = try settingEvent(.newItemsPerDay, .int(20), ts: 1_000)
        try await database.append([event])
        let result = try service.makeBackup(kind: .manual, now: referenceDate)
        #expect(result.backup.url.lastPathComponent == "wordwalk-2026-12-06-120000-manual.sqlite")
        #expect(!FileManager.default.fileExists(atPath: result.backup.url.path + "-wal"))
        let copy = try DatabaseQueue(path: result.backup.url.path)
        let events = try await copy.read { db in try Event.fetchAll(db) }
        #expect(events == [event])
    }

    @Test func pruningKeepsTheNewestBackupsOfEachGroup() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        var limited = service
        limited.keepDaily = 3
        limited.keepOther = 2
        for day in 0..<5 {
            let date = referenceDate.addingTimeInterval(Double(day) * 86_400)
            try limited.makeBackup(kind: .daily, now: date)
            try limited.makeBackup(kind: .manual, now: date)
        }
        let all = try limited.list()
        #expect(all.filter { $0.kind == .daily }.count == 3)
        #expect(all.filter { $0.kind == .manual }.count == 2)
        #expect(all.first?.date == referenceDate.addingTimeInterval(4 * 86_400))
    }

    @Test func sameSecondBackupsGetDistinctNames() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        let first = try service.makeBackup(kind: .manual, now: referenceDate)
        let second = try service.makeBackup(kind: .manual, now: referenceDate)
        #expect(first.backup.url != second.backup.url)
        #expect(try service.list().count == 2)
    }

    @Test func restoreBringsBackTheOldDataAndSavesTheCurrentData() async throws {
        let old = try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)
        try await database.append([old])
        let backup = try service.makeBackup(kind: .manual, now: referenceDate)
        let newer = try settingEvent(.dailyGoalXP, .int(100), ts: 2_000)
        try await database.append([newer])

        let safety = try service.restore(
            from: backup.backup.url, now: referenceDate.addingTimeInterval(60))
        #expect(try await database.allEvents() == [old])
        #expect(safety.backup.kind == .beforeRestore)

        // The data that was replaced is still available in the safety backup.
        let saved = try DatabaseQueue(path: safety.backup.url.path)
        #expect(try await saved.read { db in try Event.fetchCount(db) } == 2)

        // The restored database keeps working after reopening.
        try await database.append([try settingEvent(.dailyGoalXP, .int(50), ts: 3_000)])
        let reopened = try AppDatabase.open(at: folder.file("wordwalk.sqlite"))
        #expect(try await reopened.eventCount() == 2)
    }

    @Test func restoreRejectsFilesThatAreNotBackups() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        let junk = folder.file("junk.sqlite")
        try Data("not a database".utf8).write(to: junk)
        #expect(throws: BackupError.notAWordwalkDatabase) { try service.restore(from: junk) }

        let otherDB = folder.file("other.sqlite")
        let other = try DatabaseQueue(path: otherDB.path)
        try await other.write { db in try db.execute(sql: "CREATE TABLE notes (text TEXT)") }
        try other.close()
        #expect(throws: BackupError.notAWordwalkDatabase) { try service.restore(from: otherDB) }

        #expect(try await database.eventCount() == 1)
        #expect(try service.list().isEmpty)
    }

    @Test func restoreRejectsBackupsFromNewerVersions() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        let backup = try service.makeBackup(kind: .manual, now: referenceDate)
        let future = try DatabaseQueue(path: backup.backup.url.path)
        try await future.write { db in
            try db.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v999-from-the-future')")
        }
        try future.close()
        #expect(throws: BackupError.madeByNewerVersion) { try service.restore(from: backup.backup.url) }
    }

    @Test func secondaryFolderGetsACopy() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        let secondary = folder.file("iCloud/Wordwalk")
        let result = try service.makeBackup(kind: .daily, now: referenceDate, secondaryFolder: secondary)
        #expect(result.secondaryFolderError == nil)
        #expect(try BackupService.list(in: secondary, timeZone: utc).count == 1)
    }

    @Test func unavailableSecondaryFolderDoesNotFailTheBackup() async throws {
        try await database.append([try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)])
        let blocker = folder.file("file-not-folder")
        try Data().write(to: blocker)
        let result = try service.makeBackup(kind: .daily, now: referenceDate, secondaryFolder: blocker)
        #expect(result.secondaryFolderError != nil)
        #expect(try service.list().count == 1)
    }

    @Test func brokenDatabaseIsMovedAsideAndReplaced() async throws {
        let event = try settingEvent(.dailyGoalXP, .int(30), ts: 1_000)
        try await database.append([event])
        let backup = try service.makeBackup(kind: .manual, now: referenceDate)

        let brokenFolder = try TemporaryFolder()
        let brokenDB = brokenFolder.file("wordwalk.sqlite")
        try Data("garbage".utf8).write(to: brokenDB)
        let movedTo = try BackupService.replaceBrokenDatabase(
            at: brokenDB, with: backup.backup.url, now: referenceDate, timeZone: utc)

        #expect(try Data(contentsOf: movedTo) == Data("garbage".utf8))
        let recovered = try AppDatabase.open(at: brokenDB)
        #expect(try await recovered.allEvents() == [event])
    }

    @Test func fileNamesRoundTrip() {
        for kind in BackupKind.allCases {
            let name = BackupFileName.make(date: referenceDate, timeZone: moscow, kind: kind, suffix: 3)
            let parsed = BackupFileName.parse(name, timeZone: moscow)
            #expect(parsed?.kind == kind)
            #expect(parsed?.date == referenceDate)
        }
        #expect(BackupFileName.parse("wordwalk.sqlite") == nil)
        #expect(BackupFileName.parse("wordwalk-2026-12-06-120000-unknown.sqlite") == nil)
    }
}
