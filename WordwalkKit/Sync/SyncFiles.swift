import Foundation
import GRDB

/// How events lie in the owner's private repository (D-051): `devices/<device>/<Monday of the week, UTC>.json`.
/// The same rules are in `web/src/sync/files.ts`; `web/tests/fixtures/sync.json` proves it.
public enum SyncFiles {
    public static let version = 1
    private static let dayMs: Int64 = 86_400_000

    /// The Monday of the week (UTC) as days since 1970-01-01.
    static func monday(ofDay day: Int) -> Int {
        // 1970-01-01 was a Thursday.
        day - (((day + 3) % 7) + 7) % 7
    }

    static func day(ts: Int64) -> Int { Int(ts / dayMs) }

    /// The week of a moment as the date of its Monday, for example "2026-12-21".
    public static func week(ts: Int64) -> String { StudyDay.isoDate(dayNumber: monday(ofDay: day(ts: ts))) }

    /// Device ids are UUIDs; anything else (an old import) gets a safe name.
    public static func folder(of device: String) -> String {
        if (1...64).contains(device.utf8.count), device.utf8.allSatisfy(isSafe) { return device }
        // FNV-1a, 64 bits.
        let hash = device.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        let hex = String(hash, radix: 16)
        return "x-" + String(repeating: "0", count: 16 - hex.count) + hex
    }

    public static func path(of event: Event) -> String { path(device: event.device, week: week(ts: event.ts)) }
    static func path(device: String, week: String) -> String { "devices/\(folder(of: device))/\(week).json" }

    /// Only files of this shape are read: anything else in the repository is not ours.
    public static func isEventFile(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "devices", (1...70).contains(parts[1].utf8.count),
            parts[1].utf8.allSatisfy(isSafe)
        else { return false }
        return String(parts[2]).wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}\.json/#) != nil
    }

    private static func isSafe(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "-"), UInt8(ascii: "_"):
            true
        default: false
        }
    }

    // MARK: One file

    /// The text of one file. The events belong to one device and one week and are in the order of time.
    public static func encode(_ events: [Event]) throws -> Data {
        guard let first = events.first else { return Data() }
        let rows = try events.map { event in
            JSONValue.array([
                .string(event.uuid), .int(event.ts), .int(Int64(event.tz)), .string(event.type),
                try JSONValue.parse(event.payload),
            ])
        }
        let file = JSONValue.object([
            "v": .int(Int64(version)), "device": .string(first.device), "week": .string(week(ts: first.ts)),
            "events": .array(rows),
        ])
        return Data(try file.jsonText().utf8)
    }

    public enum Decoded: Sendable, Equatable {
        case events([Event])
        /// Written by a newer version of the app.
        case newer
        case broken
    }

    /// Broken events are left out, like the phone does it: one of them must not stop the others.
    public static func decode(_ data: Data) -> Decoded {
        guard case .object(let file)? = try? JSONCoding.decoder.decode(JSONValue.self, from: data),
            let version = file["v"]?.doubleValue
        else { return .broken }
        guard version <= Double(Self.version) else { return .newer }
        guard let device = file["device"]?.stringValue, case .array(let rows)? = file["events"] else { return .broken }
        return .events(rows.compactMap { event(from: $0, device: device) })
    }

    private static func event(from row: JSONValue, device: String) -> Event? {
        guard case .array(let row) = row, row.count >= 5, let uuid = row[0].stringValue, case .int(let ts) = row[1],
            ts <= 8_000_000_000_000_000, let tz = row[2].intValue, let type = row[3].stringValue
        else { return nil }
        return try? AppDatabase.validate(
            ExportedEvent(uuid: uuid, ts: ts, tz: tz, type: type, device: device, payload: row[4]))
    }
}

// MARK: - What this Mac knows

/// One file of the repository as this Mac could write it.
struct LocalSyncFile: Sendable, Equatable {
    var device: String
    /// Days since 1970-01-01.
    var monday: Int
    var count: Int
}

extension AppDatabase {
    /// How many events of every file are here.
    func syncFiles() async throws -> [String: LocalSyncFile] {
        let rows = try await writer.read { db in
            try Row.fetchAll(
                db, sql: "SELECT device, ts / 86400000 AS day, COUNT(*) AS count FROM events GROUP BY device, day"
            ).map { row -> (device: String, day: Int, count: Int) in (row["device"], row["day"], row["count"]) }
        }
        var files: [String: LocalSyncFile] = [:]
        for row in rows {
            let monday = SyncFiles.monday(ofDay: row.day)
            let path = SyncFiles.path(device: row.device, week: StudyDay.isoDate(dayNumber: monday))
            files[path, default: LocalSyncFile(device: row.device, monday: monday, count: 0)].count += row.count
        }
        return files
    }

    func events(in file: LocalSyncFile) async throws -> [Event] {
        let start = Int64(file.monday) * 86_400_000
        return try await writer.read { db in
            try Event
                .filter(Column("device") == file.device)
                .filter(Event.Columns.ts >= start && Event.Columns.ts < start + 7 * 86_400_000)
                .order(Event.Columns.ts, Event.Columns.uuid)
                .fetchAll(db)
        }
    }
}
