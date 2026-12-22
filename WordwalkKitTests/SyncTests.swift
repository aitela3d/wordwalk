import Foundation
import Testing

@testable import WordwalkKit

/// Sync with the phone (D-051). The same promises are tested for the phone in `web/tests/sync.test.ts`.
struct SyncTests {
    let hub = SyncHub()

    // MARK: Files

    @Test func weeksStartOnMondayAndFoldersAreSafe() {
        #expect(SyncFiles.week(ts: 1_797_897_600_000) == "2026-12-21")  // Tuesday, December 22
        #expect(SyncFiles.week(ts: 1_797_811_199_999) == "2026-12-14")  // Sunday, the last millisecond
        #expect(SyncFiles.week(ts: 1_797_811_200_000) == "2026-12-21")  // Monday 00:00 UTC
        #expect(SyncFiles.week(ts: 1) == "1969-12-29")
        #expect(SyncFiles.folder(of: "MAC-1") == "MAC-1")
        #expect(SyncFiles.folder(of: "../../secret").wholeMatch(of: /x-[0-9a-f]{16}/) != nil)
        #expect(SyncFiles.folder(of: "").hasPrefix("x-"))
        #expect(SyncFiles.isEventFile("devices/MAC-1/2026-12-21.json"))
        for other in [
            "README.md", "devices/a/b/2026-12-21.json", "devices//2026-12-21.json", "devices/a b/2026-12-21.json",
            "devices/a/2026-12.json", "x/a/2026-12-21.json", "devices/é/2026-12-21.json",
        ] { #expect(!SyncFiles.isEventFile(other)) }
    }

    @Test func aFileSurvivesTheRoundTripAndBrokenOnesAreRecognized() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        let events = try await mac.study(3)
        #expect(SyncFiles.decode(try SyncFiles.encode(events)) == .events(events))
        #expect(SyncFiles.decode(Data("no".utf8)) == .broken)
        #expect(SyncFiles.decode(Data(#"{"v":1}"#.utf8)) == .broken)
        #expect(SyncFiles.decode(Data(#"{"v":2,"device":"a","events":[]}"#.utf8)) == .newer)
        let good = events[0]
        let mixed = """
            {"v":1,"device":"MAC-1","events":[["bad",1,0,"a",null],7,["\(UUID().uuidString)",-5,0,"a",null],
            ["\(good.uuid)",\(good.ts),\(good.tz),"\(good.type)",\(good.payload)]]}
            """
        #expect(SyncFiles.decode(Data(mixed.utf8)) == .events([good]))
    }

    // MARK: Exchange

    @Test func withoutAKeyNothingGoesToTheNetwork() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        try await mac.study(2)
        #expect(await !mac.engine.start())
        #expect(await !mac.sync())
        #expect(await mac.engine.status.phase == .off)
        #expect(hub.log.isEmpty)
    }

    @Test func twoDevicesEndUpWithTheSameEvents() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        let phone = try SyncDevice("PHONE-1", client: hub.client)
        try await mac.study(5)
        try await mac.study(4, daysAgo: 20)
        try await phone.study(3)
        await mac.connect()
        await phone.connect()
        #expect(mac.backups.value == 1)
        #expect(await mac.sync())
        #expect(await phone.sync())
        #expect(await mac.sync())
        let all = try await mac.uuids()
        #expect(all.count == 12)
        #expect(try await phone.uuids() == all)
        #expect(hub.files.count == 3)
        #expect(await !mac.engine.hasSomethingToSend())
        // Payloads and times arrive unchanged.
        #expect(try await mac.database.allEvents() == phone.database.allEvents())

        // Nothing new: one conditional request, no reading and no writing.
        hub.log = []
        #expect(await mac.sync())
        #expect(hub.log == ["GET /repos/me/wordwalk-data/git/trees/main"])
        // One more answer: one file.
        hub.log = []
        try await mac.study()
        #expect(await mac.engine.hasSomethingToSend())
        #expect(await mac.sync())
        #expect(hub.log.filter { $0.hasPrefix("PUT") }.count == 1)
        #expect(await phone.engine.sync(force: true) == SyncOutcome(isDone: true, added: 1))
    }

    @Test func whatIsWrittenInTheSameMomentIsReadFirst() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        let copy = try SyncDevice("MAC-1", client: hub.client)  // The same id: a copied database.
        await mac.connect()
        await copy.connect()
        try await mac.study(2)
        #expect(await mac.sync())
        let theirs = try await copy.study(2)
        let ours = try await mac.study(1)
        #expect(await copy.sync())
        #expect(await mac.sync())
        #expect(await copy.sync())
        let all = try await mac.uuids()
        #expect(all.count == 5)
        #expect(all.isSuperset(of: (theirs + ours).map(\.uuid)))
        #expect(try await copy.uuids() == all)
        #expect(Set(hub.events.map(\.uuid)) == all)
    }

    @Test func aRestoredBackupLosesNothing() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        await mac.connect()
        try await mac.study(3)
        #expect(await mac.sync())
        let old = try await mac.database.allEvents()
        try await mac.study(4)
        #expect(await mac.sync())
        let everything = try await mac.uuids()

        // The database goes back in time; sync keeps its own notes.
        let restored = try AppDatabase.inMemory()
        try await restored.append(old)
        let after = try SyncDevice(
            "MAC-1", client: hub.client, database: restored, folder: mac.folder, key: SyncHub.key,
            now: mac.clock.value)
        #expect(await after.engine.start())
        // More new answers than were lost: without the check at the start the old ones would be overwritten.
        try await after.study(6)
        #expect(await after.sync())
        #expect(try await after.uuids().isSuperset(of: everything))
        #expect(hub.events.count == 13)
    }

    @Test func aRestoreWhileTheAppRuns() async throws {
        let folder = try TemporaryFolder()
        let database = try AppDatabase.open(at: folder.file("wordwalk.sqlite"))
        let backups = BackupService(database: database, directory: folder.file("Backups"))
        let mac = try SyncDevice("MAC-1", client: hub.client, database: database)
        await mac.connect()
        try await mac.study(2)
        let backup = try backups.makeBackup(kind: .beforeSync).backup
        #expect(try backups.list().map(\.kind) == [.beforeSync])
        try await mac.study(5)
        #expect(await mac.sync())
        await mac.engine.interrupt()
        try backups.restore(from: backup.url)
        #expect(try await database.eventCount() == 2)
        await mac.engine.dataWasReplaced()
        try await mac.study(9)
        #expect(await mac.sync())
        #expect(try await database.eventCount() == 16)
        #expect(hub.events.count == 16)
    }

    @Test func aClearedRepositoryIsFilledAgain() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        let phone = try SyncDevice("PHONE-1", client: hub.client)
        try await mac.study(3)
        try await phone.study(2)
        await mac.connect()
        await phone.connect()
        #expect(await phone.sync())
        #expect(await mac.sync())
        hub.files = [:]
        #expect(await mac.sync())
        #expect(hub.events.count == 5)  // The Mac knows the phone's events and sends them too.
        hub.files = hub.files.filter { $0.key.contains("PHONE") }
        #expect(await mac.sync())
        #expect(hub.events.count == 5)
    }

    @Test func aBrokenFileDoesNotStopTheOthersAndANewerOneStopsSending() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        let phone = try SyncDevice("PHONE-1", client: hub.client)
        try await phone.study(2)
        await phone.connect()
        #expect(await phone.sync())
        hub.files["devices/OLD/2026-12-07.json"] = Data("{broken".utf8)
        hub.files["README.md"] = Data("hello".utf8)
        await mac.connect()
        #expect(await mac.sync())
        #expect(try await mac.uuids().count == 2)

        hub.files["devices/NEW/2026-12-07.json"] = Data(#"{"v":2}"#.utf8)
        try await mac.study()
        hub.log = []
        #expect(await !mac.sync())
        #expect(await mac.engine.status.error == .newer)
        #expect(await mac.engine.status.needsOwner)
        #expect(!hub.log.contains { $0.hasPrefix("PUT") })
        #expect(await mac.engine.retryDelay() == nil)
    }

    // MARK: Key and troubles

    @Test func aBadKeyOrRepositoryIsRefused() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        #expect(await mac.engine.connect("short") == .token)
        #expect(await mac.engine.connect("ключ-ключ-ключ-ключ-ключ") == .token)
        #expect(hub.log.isEmpty)
        #expect(await mac.engine.connect("wrong-key-0000000000000000") == .token)
        hub.isPrivate = false
        #expect(await mac.engine.connect(SyncHub.key) == .isPublic)
        hub.isPrivate = true
        hub.isOffline = true
        #expect(await mac.engine.connect(SyncHub.key) == .offline)
        #expect(mac.keys.value == nil)
        #expect(mac.backups.value == 0)
        #expect(await mac.engine.status.phase == .off)
    }

    @Test func aRepositoryOpenedToEverybodyStopsSync() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        await mac.connect()
        #expect(await mac.sync())
        hub.isPrivate = false
        try await mac.study()
        mac.clock.value += 2 * 3_600_000
        hub.log = []
        #expect(await !mac.sync())
        #expect(await mac.engine.status.error == .isPublic)
        #expect(!hub.log.contains { $0.hasPrefix("PUT") })
        // While the owner has to act, closing the app does not try to send.
        hub.log = []
        #expect(await !mac.engine.sync(pushOnly: true).isDone)
        #expect(hub.log.isEmpty)
    }

    @Test func troublesThatPassAreRepeatedLater() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        await mac.connect()
        try await mac.study()
        hub.isOffline = true
        #expect(await !mac.sync())
        #expect(await mac.engine.status.error == .offline)
        #expect(await !mac.engine.status.needsOwner)
        #expect(await mac.engine.retryDelay() == 15_500)
        hub.isOffline = false
        hub.log = []
        #expect(await !mac.engine.sync().isDone)  // Too early.
        #expect(hub.log.isEmpty)
        hub.fail(500, on: "GET")
        #expect(await !mac.sync())
        #expect(await mac.engine.retryDelay() == 120_500)
        hub.fail(503, on: "GET")
        #expect(await !mac.sync())
        #expect(await mac.engine.retryDelay() == 240_500)
        hub.fail(403, on: "GET", headers: ["X-RateLimit-Remaining": "0"])
        #expect(await !mac.sync())
        #expect(await mac.engine.status.error == .limit)
        hub.fail(401, on: "GET")
        #expect(await !mac.sync())
        #expect(await mac.engine.status.error == .token)
        #expect(await mac.sync())
        #expect(await mac.engine.status.error == nil)
        #expect(hub.events.count == 1)
    }

    @Test func turningOffForgetsTheKeyAndKeepsTheProgress() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        try await mac.study(2)
        await mac.connect()
        #expect(await mac.sync())
        #expect(
            !String(decoding: try Data(contentsOf: mac.folder.file("state.json")), as: UTF8.self).contains(SyncHub.key))
        await mac.engine.disconnect()
        #expect(mac.keys.value == nil)
        #expect(await mac.engine.status == SyncStatus())
        #expect(!FileManager.default.fileExists(atPath: mac.folder.file("state.json").path))
        hub.log = []
        #expect(await !mac.sync())
        #expect(hub.log.isEmpty)
        #expect(try await mac.uuids().count == 2)
    }

    @Test func turningOffInTheMiddleOfARunStopsIt() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        try await mac.study()
        try await mac.study(daysAgo: 30)
        await mac.connect()
        let engine = mac.engine
        let done = DispatchSemaphore(value: 0)
        hub.beforePut = { [hub] in
            hub.beforePut = nil
            Task {
                await engine.disconnect()
                done.signal()
            }
            _ = done.wait(timeout: .now() + 5)
        }
        #expect(await !mac.sync())
        #expect(hub.files.count == 1)
        #expect(await engine.status.phase == .off)
        #expect(!FileManager.default.fileExists(atPath: mac.folder.file("state.json").path))
    }

    @Test func aMissingKeyAsksForANewOne() async throws {
        let mac = try SyncDevice("MAC-1", client: hub.client)
        await mac.connect()
        #expect(await mac.sync())
        let later = try SyncDevice("MAC-1", client: hub.client, database: mac.database, folder: mac.folder)
        #expect(await later.engine.start())
        #expect(await later.engine.status.error == .token)
        #expect(await later.engine.status.needsOwner)
        await later.connect()
        #expect(await later.sync())
    }
}
